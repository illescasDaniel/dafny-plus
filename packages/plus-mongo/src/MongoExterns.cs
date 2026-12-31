// Externs of Plus.Mongo (Mongo.dfy), over MongoDB.Driver.
// nuget: MongoDB.Driver 3.5.0
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Bson = global::MongoDB.Bson;
  using Error = Plus.Mongo.Error;
  using IError = Plus.Mongo._IError;
  using IJson = Plus.Json._IJson;
  using JsonValue = Plus.Json.Json;

  public static class MongoExterns {
    static MongoExterns() {
      // The driver would look for these by reflection, which a native program does not have. With these two, nothing of it is needed: all documents go through JsonDocuments.
      Bson.BsonDefaults.DynamicArraySerializer =
        new Bson.Serialization.Serializers.EnumerableInterfaceImplementerSerializer<System.Collections.Generic.List<object>, object>(Bson.Serialization.Serializers.ObjectSerializer.Instance);
      Bson.BsonDefaults.DynamicDocumentSerializer = Bson.Serialization.Serializers.BsonDocumentSerializer.Instance;
    }

    public static Std.Wrappers._IResult<Plus.Mongo.Database, IError> Open(DString address) {
      global::MongoDB.Driver.MongoClient client = null;
      try {
        var text = Interop.ToNet(address);
        var url = new global::MongoDB.Driver.MongoUrl(text);
        if (string.IsNullOrEmpty(url.DatabaseName)) { return Bad("the address needs the name of the database at its end, as in mongodb://localhost/shop"); }
        var settings = global::MongoDB.Driver.MongoClientSettings.FromUrl(url);
        if (!text.Contains("serverSelectionTimeoutMS", System.StringComparison.OrdinalIgnoreCase)) { settings.ServerSelectionTimeout = System.TimeSpan.FromSeconds(10); }
        // The driver keeps the connections of all clients with the same settings for ever, also after Dispose. With something of its own in them, this one has its own, which can be closed.
        var own = new object();
        settings.ClusterConfigurator = _ => System.GC.KeepAlive(own);
        client = new global::MongoDB.Driver.MongoClient(settings);
        var link = new MongoLink(client, client.GetDatabase(url.DatabaseName));
        link.Command(null, new Bson.BsonDocument("ping", 1));   // can it be reached?
        return Std.Wrappers.Result<Plus.Mongo.Database, IError>.create_Success(new Plus.Mongo.Database { link = link });
      } catch (System.Exception e) {
        // Not the message of errors in the address: it may have the password.
        if (client == null) { return Bad("the address of the database is not valid"); }
        MongoLink.End(client);
        return Std.Wrappers.Result<Plus.Mongo.Database, IError>.create_Failure(MongoLink.Fail(e));
      }
    }

    private static Std.Wrappers._IResult<Plus.Mongo.Database, IError> Bad(string why) {
      return Std.Wrappers.Result<Plus.Mongo.Database, IError>.create_Failure(Error.create_NoConnection(Interop.ToDafny(why)));
    }

    public static DString NewId() { return Interop.ToDafny(Bson.ObjectId.GenerateNewId().ToString()); }
  }

  // Values of Plus.Json to and from BSON, without anything in between.
  internal sealed class JsonDocuments : Bson.Serialization.Serializers.SerializerBase<IJson> {
    internal static readonly JsonDocuments Instance = new JsonDocuments();

    internal sealed class Unfit : System.Exception { internal Unfit(string why) : base(why) { } }

    public override void Serialize(Bson.Serialization.BsonSerializationContext context, Bson.Serialization.BsonSerializationArgs args, IJson value) { Write(context.Writer, value); }
    public override IJson Deserialize(Bson.Serialization.BsonDeserializationContext context, Bson.Serialization.BsonDeserializationArgs args) { return Read(context.Reader); }

    internal static Bson.BsonDocument ToBson(IJson json) {
      if (!json.is_Object || Special(json) != null) { throw new Unfit("a document has to be an object"); }
      var document = new Bson.BsonDocument();
      using var writer = new Bson.IO.BsonDocumentWriter(document);
      try { Write(writer, json); }
      catch (System.InvalidOperationException e) when (e.Message.StartsWith("Duplicate element name")) { throw new Unfit("the same field twice: " + e.Message); }
      return document;
    }

    internal static IJson OfBson(Bson.BsonDocument document) {
      using var reader = new Bson.IO.BsonDocumentReader(document);
      return Read(reader);
    }

    // ---- writing

    private static void Write(Bson.IO.IBsonWriter to, IJson json) {   // the writer refuses more than 100 levels, as MongoDB does
      if (json.is_Object) {
        var special = Special(json);
        if (special != null) { WriteSpecial(to, special, json.dtor_fields.Select(0).dtor__1); return; }
        to.WriteStartDocument();
        foreach (var field in Interop.Read(json.dtor_fields)) {
          to.WriteName(NameOf(field.dtor__0));
          Write(to, field.dtor__1);
        }
        to.WriteEndDocument();
      } else if (json.is_Array) {
        to.WriteStartArray();
        foreach (var item in Interop.Read(json.dtor_items)) { Write(to, item); }
        to.WriteEndArray();
      } else if (json.is_String) { to.WriteString(Interop.ToNet(json.dtor_text)); }
      else if (json.is_Number) { WriteNumber(to, json.dtor_mantissa, json.dtor_exponent); }
      else if (json.is_Bool) { to.WriteBoolean(json.dtor_value); }
      else { to.WriteNull(); }
    }

    private static string NameOf(DString name) {
      var text = Interop.ToNet(name);
      if (text.Contains('\0')) { throw new Unfit("the name of a field with a character U+0000"); }
      return text;
    }

    private static void WriteNumber(Bson.IO.IBsonWriter to, System.Numerics.BigInteger mantissa, System.Numerics.BigInteger exponent) {
      if (mantissa.IsZero) { to.WriteInt32(0); return; }
      while (exponent.Sign < 0 && mantissa % 10 == 0) { mantissa /= 10; exponent += 1; }   // 12.0 is 12
      if (exponent.Sign >= 0 && exponent <= 18) { mantissa *= System.Numerics.BigInteger.Pow(10, (int)exponent); exponent = 0; }
      if (exponent.IsZero && mantissa >= int.MinValue && mantissa <= int.MaxValue) { to.WriteInt32((int)mantissa); return; }
      if (exponent.IsZero && mantissa >= long.MinValue && mantissa <= long.MaxValue) { to.WriteInt64((long)mantissa); return; }
      while (System.Numerics.BigInteger.Abs(mantissa) >= Most && mantissa % 10 == 0) { mantissa /= 10; exponent += 1; }
      if (System.Numerics.BigInteger.Abs(mantissa) >= Most || exponent < -6176 || exponent > 6111) { throw new Unfit("a number with more than 34 digits"); }
      to.WriteDecimal128(Bson.Decimal128.Parse(mantissa.ToString(System.Globalization.CultureInfo.InvariantCulture) + "E" + exponent.ToString(System.Globalization.CultureInfo.InvariantCulture)));
    }
    private static readonly System.Numerics.BigInteger Most = System.Numerics.BigInteger.Pow(10, 34);

    // The kinds of values that JSON does not have are objects with one name. Those that are only data are written. The others would be a pattern in a list of values,
    // or larger than every value, and with S.Anything() it may be a user who has sent them: these are refused.
    private static string Special(IJson json) {
      if (json.dtor_fields.Count != 1) { return null; }
      var name = json.dtor_fields.Select(0).dtor__0;
      if (name.Count < 4 || name.Select(0).Value != '$') { return null; }
      var text = Interop.ToNet(name);
      switch (text) {
        case "$oid": case "$date": case "$binary": case "$regularExpression": case "$numberDouble": case "$numberDecimal": case "$timestamp": case "$minKey": case "$maxKey": case "$code": return text;
        default: return null;
      }
    }

    private static void WriteSpecial(Bson.IO.IBsonWriter to, string name, IJson value) {
      try {
        switch (name) {
          case "$oid": to.WriteObjectId(Bson.ObjectId.Parse(Interop.ToNet(value.dtor_text))); return;
          case "$date":
            if (!value.dtor_exponent.IsZero) { break; }
            to.WriteDateTime((long)value.dtor_mantissa); return;
          case "$binary":
            to.WriteBinaryData(new Bson.BsonBinaryData(System.Convert.FromBase64String(Part(value, "base64")), (Bson.BsonBinarySubType)System.Convert.ToByte(Part(value, "subType"), 16))); return;
          case "$numberDecimal": to.WriteDecimal128(Bson.Decimal128.Parse(Interop.ToNet(value.dtor_text))); return;
          case "$regularExpression": case "$timestamp": case "$minKey": case "$maxKey": case "$code": throw new Unfit("a value of " + name + ", which can only be read");
          case "$numberDouble": to.WriteDouble(double.Parse(Interop.ToNet(value.dtor_text), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture)); return;
        }
      } catch (System.Exception e) when (e is System.FormatException || e is System.InvalidCastException || e is System.OverflowException || e is System.ArgumentException) { }
      throw new Unfit("a value of " + name + " that is none");
    }

    private static string Part(IJson json, string name) {
      foreach (var field in Interop.Read(json.dtor_fields)) { if (Interop.ToNet(field.dtor__0) == name) { return Interop.ToNet(field.dtor__1.dtor_text); } }
      throw new System.FormatException();
    }

    // ---- reading

    private static IJson Read(Bson.IO.IBsonReader from) {
      switch (from.GetCurrentBsonType()) {
        case Bson.BsonType.Document: {
          var fields = new System.Collections.Generic.List<_System._ITuple2<DString, IJson>>();
          from.ReadStartDocument();
          while (from.ReadBsonType() != Bson.BsonType.EndOfDocument) {
            var name = Name(Bson.IO.IBsonReaderExtensions.ReadName(from));
            fields.Add(_System.Tuple2<DString, IJson>.create(name, Read(from)));
          }
          from.ReadEndDocument();
          return JsonValue.create_Object(Interop.Own(fields.ToArray()));
        }
        case Bson.BsonType.Array: {
          var items = new System.Collections.Generic.List<IJson>();
          from.ReadStartArray();
          while (from.ReadBsonType() != Bson.BsonType.EndOfDocument) { items.Add(Read(from)); }
          from.ReadEndArray();
          return JsonValue.create_Array(Interop.Own(items.ToArray()));
        }
        case Bson.BsonType.String: return Text(from.ReadString());
        case Bson.BsonType.Boolean: return JsonValue.create_Bool(from.ReadBoolean());
        case Bson.BsonType.Null: from.ReadNull(); return JsonValue.create_Null();
        case Bson.BsonType.Undefined: from.ReadUndefined(); return JsonValue.create_Null();
        case Bson.BsonType.Int32: return Whole(from.ReadInt32());
        case Bson.BsonType.Int64: return Whole(from.ReadInt64());
        case Bson.BsonType.Double: {
          double d = from.ReadDouble();
          var text = d.ToString("R", System.Globalization.CultureInfo.InvariantCulture);
          return double.IsFinite(d) ? NumberOf(text) : One("$numberDouble", Text(text));
        }
        case Bson.BsonType.Decimal128: {
          var d = from.ReadDecimal128();
          var text = d.ToString();
          return Bson.Decimal128.IsNaN(d) || Bson.Decimal128.IsInfinity(d) ? One("$numberDecimal", Text(text)) : NumberOf(text);
        }
        case Bson.BsonType.ObjectId: return One("$oid", Text(from.ReadObjectId().ToString()));
        case Bson.BsonType.DateTime: return One("$date", Whole(from.ReadDateTime()));
        case Bson.BsonType.Binary: {
          var data = from.ReadBinaryData();
          return One("$binary", Two("base64", System.Convert.ToBase64String(data.Bytes), "subType", ((byte)data.SubType).ToString("x2", System.Globalization.CultureInfo.InvariantCulture)));
        }
        case Bson.BsonType.RegularExpression: { var r = from.ReadRegularExpression(); return One("$regularExpression", Two("pattern", r.Pattern, "options", r.Options)); }
        case Bson.BsonType.Timestamp: return One("$timestamp", Whole(from.ReadTimestamp()));
        case Bson.BsonType.MinKey: from.ReadMinKey(); return One("$minKey", Whole(1));
        case Bson.BsonType.MaxKey: from.ReadMaxKey(); return One("$maxKey", Whole(1));
        case Bson.BsonType.Symbol: return Text(from.ReadSymbol());
        case Bson.BsonType.JavaScript: return One("$code", Text(from.ReadJavaScript()));
        default: throw new Unfit("a value of a kind that is not known here: " + from.GetCurrentBsonType());
      }
    }

    private static IJson Whole(long n) { return JsonValue.create_Number(n, System.Numerics.BigInteger.Zero); }
    private static IJson Text(string s) { return JsonValue.create_String(Interop.ToDafny(s)); }
    private static IJson One(string name, IJson value) { return JsonValue.create_Object(Interop.Own(new[] { _System.Tuple2<DString, IJson>.create(Name(name), value) })); }
    private static IJson Two(string a, string x, string b, string y) {
      return JsonValue.create_Object(Interop.Own(new[] { _System.Tuple2<DString, IJson>.create(Name(a), Text(x)), _System.Tuple2<DString, IJson>.create(Name(b), Text(y)) }));
    }

    // "-1.25E-7" exactly.
    private static IJson NumberOf(string text) {
      int e = text.IndexOf('E');
      int exponent = e < 0 ? 0 : int.Parse(System.MemoryExtensions.AsSpan(text, e + 1), System.Globalization.NumberStyles.AllowLeadingSign, System.Globalization.CultureInfo.InvariantCulture);
      var digits = e < 0 ? text : text.Substring(0, e);
      int point = digits.IndexOf('.');
      if (point >= 0) { exponent -= digits.Length - point - 1; digits = digits.Remove(point, 1); }
      return JsonValue.create_Number(System.Numerics.BigInteger.Parse(digits, System.Globalization.CultureInfo.InvariantCulture), exponent);
    }

    // The same few names come again and again.
    private static readonly System.Collections.Concurrent.ConcurrentDictionary<string, DString> Names = new System.Collections.Concurrent.ConcurrentDictionary<string, DString>();
    private static DString Name(string name) {
      if (Names.TryGetValue(name, out var known)) { return known; }
      var made = Interop.ToDafny(name);
      if (Names.Count < 1000 && name.Length <= 100) { Names[name] = made; }
      return made;
    }
  }

  // The client and its database, and what goes wrong with them.
  internal sealed class MongoLink {
    internal readonly global::MongoDB.Driver.MongoClient client;
    private readonly global::MongoDB.Driver.IMongoDatabase database;

    // Ends its connections, and what looks after them.
    internal static void End(global::MongoDB.Driver.MongoClient client) {
      try { global::MongoDB.Driver.ClusterRegistry.Instance.UnregisterAndDisposeCluster(client.Cluster); } catch (System.Exception) { }
      client.Dispose();
    }

    internal MongoLink(global::MongoDB.Driver.MongoClient client, global::MongoDB.Driver.IMongoDatabase database) { this.client = client; this.database = database; }

    private global::MongoDB.Driver.IMongoCollection<IJson> In(DString name) { return new Typed(database).Collection(Interop.ToNet(name)); }

    // GetCollection asks the registry for the serializer of the type: this one has it.
    private readonly struct Typed {
      private readonly global::MongoDB.Driver.IMongoDatabase database;
      internal Typed(global::MongoDB.Driver.IMongoDatabase database) { this.database = database; }
      static Typed() { Bson.Serialization.BsonSerializer.TryRegisterSerializer<IJson>(JsonDocuments.Instance); }
      internal global::MongoDB.Driver.IMongoCollection<IJson> Collection(string name) { return database.GetCollection<IJson>(name); }
    }

    private static global::MongoDB.Driver.FilterDefinition<IJson> Filter(IJson json) { return new global::MongoDB.Driver.BsonDocumentFilterDefinition<IJson>(JsonDocuments.ToBson(json)); }
    private static global::MongoDB.Driver.UpdateDefinition<IJson> Changes(IJson json) { return new global::MongoDB.Driver.BsonDocumentUpdateDefinition<IJson>(JsonDocuments.ToBson(json)); }
    private static global::MongoDB.Driver.SortDefinition<IJson> Order(IJson json) {
      return json.dtor_fields.Count == 0 ? null : new global::MongoDB.Driver.BsonDocumentSortDefinition<IJson>(JsonDocuments.ToBson(json));
    }

    internal bool Insert(global::MongoDB.Driver.IClientSessionHandle session, DString collection, Dafny.ISequence<IJson> documents) {
      var all = Interop.Read(documents);
      if (all.Length == 0) { return true; }
      var to = In(collection);
      if (all.Length == 1) { if (session == null) { to.InsertOne(all[0]); } else { to.InsertOne(session, all[0]); } }
      else if (session == null) { to.InsertMany(all); } else { to.InsertMany(session, all); }
      return true;
    }

    internal global::MongoDB.Driver.IAsyncCursor<IJson> Find(global::MongoDB.Driver.IClientSessionHandle session, DString collection, IJson condition, IJson order, System.Numerics.BigInteger skip,
      Std.Wrappers._IOption<System.Numerics.BigInteger> limit)
    {
      if (limit.is_Some && limit.dtor_value.IsZero) { return null; }   // for MongoDB, 0 is no limit
      var options = new global::MongoDB.Driver.FindOptions<IJson, IJson> { Sort = Order(order), Skip = skip.IsZero ? null : skip <= int.MaxValue ? (int)skip : throw new JsonDocuments.Unfit("more than 2147483647 to skip"), Limit = limit.is_Some ? Int(limit.dtor_value) : null };
      return session == null ? In(collection).FindSync(Filter(condition), options) : In(collection).FindSync(session, Filter(condition), options);
    }

    private static int Int(System.Numerics.BigInteger n) { return n > int.MaxValue ? int.MaxValue : (int)n; }

    internal global::MongoDB.Driver.IAsyncCursor<IJson> Aggregate(global::MongoDB.Driver.IClientSessionHandle session, DString collection, Dafny.ISequence<IJson> stages) {
      var all = System.Array.ConvertAll(Interop.Read(stages), JsonDocuments.ToBson);
      global::MongoDB.Driver.PipelineDefinition<IJson, IJson> pipeline = new global::MongoDB.Driver.BsonDocumentStagePipelineDefinition<IJson, IJson>(all, JsonDocuments.Instance);
      return session == null ? In(collection).Aggregate(pipeline) : In(collection).Aggregate(session, pipeline);
    }

    internal System.Numerics.BigInteger Count(global::MongoDB.Driver.IClientSessionHandle session, DString collection, IJson condition) {
      return session == null ? In(collection).CountDocuments(Filter(condition)) : In(collection).CountDocuments(session, Filter(condition));
    }

    internal System.Numerics.BigInteger Change(global::MongoDB.Driver.IClientSessionHandle session, DString collection, IJson condition, IJson changes, bool many, bool orInsert) {
      var to = In(collection);
      var options = new global::MongoDB.Driver.UpdateOptions { IsUpsert = orInsert };
      var done = many
        ? (session == null ? to.UpdateMany(Filter(condition), Changes(changes), options) : to.UpdateMany(session, Filter(condition), Changes(changes), options))
        : (session == null ? to.UpdateOne(Filter(condition), Changes(changes), options) : to.UpdateOne(session, Filter(condition), Changes(changes), options));
      return done.IsAcknowledged ? done.MatchedCount : 0;
    }

    internal Std.Wrappers._IOption<IJson> ChangeFirst(global::MongoDB.Driver.IClientSessionHandle session, DString collection, IJson condition, IJson order, IJson changes, bool orInsert) {
      var options = new global::MongoDB.Driver.FindOneAndUpdateOptions<IJson, IJson> { Sort = Order(order), IsUpsert = orInsert, ReturnDocument = global::MongoDB.Driver.ReturnDocument.After };
      var found = session == null ? In(collection).FindOneAndUpdate(Filter(condition), Changes(changes), options) : In(collection).FindOneAndUpdate(session, Filter(condition), Changes(changes), options);
      return found == null ? Std.Wrappers.Option<IJson>.create_None() : Std.Wrappers.Option<IJson>.create_Some(found);
    }

    internal System.Numerics.BigInteger Replace(global::MongoDB.Driver.IClientSessionHandle session, DString collection, IJson condition, IJson document, bool orInsert) {
      var options = new global::MongoDB.Driver.ReplaceOptions { IsUpsert = orInsert };
      var done = session == null ? In(collection).ReplaceOne(Filter(condition), document, options) : In(collection).ReplaceOne(session, Filter(condition), document, options);
      return done.IsAcknowledged ? done.MatchedCount : 0;
    }

    internal System.Numerics.BigInteger Delete(global::MongoDB.Driver.IClientSessionHandle session, DString collection, IJson condition) {
      var done = session == null ? In(collection).DeleteMany(Filter(condition)) : In(collection).DeleteMany(session, Filter(condition));
      return done.IsAcknowledged ? done.DeletedCount : 0;
    }

    internal IJson Command(global::MongoDB.Driver.IClientSessionHandle session, Bson.BsonDocument command) {
      var asked = new global::MongoDB.Driver.BsonDocumentCommand<IJson>(command, JsonDocuments.Instance);
      return session == null ? database.RunCommand(asked) : database.RunCommand(session, asked);
    }

    // ---- errors

    internal static IError Fail(System.Exception e) {
      var message = Interop.ToDafny(e.Message);
      switch (e) {
        case JsonDocuments.Unfit: return Error.create_OutOfRange(message);
        case System.ObjectDisposedException: return Error.create_Closed();
        case global::MongoDB.Driver.MongoAuthenticationException: return Error.create_NotAllowed(message);
        case global::MongoDB.Driver.MongoWriteException w:
          return w.WriteError != null ? Code(w.WriteError.Code, w.WriteError.Category, w.WriteError.Message) : Error.create_NoConnection(message);
        case global::MongoDB.Driver.MongoBulkWriteException b:
          return b.WriteErrors.Count > 0 ? Code(b.WriteErrors[0].Code, b.WriteErrors[0].Category, b.WriteErrors[0].Message) : Error.create_NoConnection(message);
        case global::MongoDB.Driver.MongoException m when m.HasErrorLabel("TransientTransactionError"): return Error.create_Conflict(message);
        case global::MongoDB.Driver.MongoCommandException c: return Code(c.Code, global::MongoDB.Driver.ServerErrorCategory.Uncategorized, c.ErrorMessage ?? c.Message);
        case global::MongoDB.Driver.MongoConnectionException: return Error.create_NoConnection(message);
        case System.TimeoutException:
          // It says at length what it knows of each server; the reason is somewhere in it.
          return e.Message.Contains("selecting a server")
            ? (e.Message.Contains("MongoAuthenticationException") ? Error.create_NotAllowed(Interop.ToDafny("the name or the password is wrong")) : Error.create_NoConnection(Interop.ToDafny(Short(e.Message))))
            : Error.create_Timeout(message);
        case System.NotSupportedException: return Error.create_WrongCommand(message);
        case Bson.BsonSerializationException: case System.FormatException: return Error.create_NotAccepted(message);
        case System.ArgumentException: return Error.create_WrongCommand(message);
        default: return Error.create_Other(message);
      }
    }

    private static string Short(string text) {
      int i = text.LastIndexOf("---> ");
      if (i >= 0) { text = text.Substring(i + 5); }
      int end = text.IndexOf('\n');
      text = end > 0 ? text.Substring(0, end) : text;
      return "no server that can do this answers: " + (text.Length > 300 ? text.Substring(0, 300) : text);
    }

    private static IError Code(int code, global::MongoDB.Driver.ServerErrorCategory category, string why) {
      var message = Interop.ToDafny(why);
      switch (code) {
        case 11000: case 11001: case 12582: return Error.create_Duplicate(message);
        case 112: case 251: case 246: return Error.create_Conflict(message);
        case 13: case 18: case 8000: return Error.create_NotAllowed(message);
        case 50: case 262: case 24: return Error.create_Timeout(message);
        case 121: case 10334: case 17419: case 17280: case 2: case 14: case 9: case 28: case 52: case 56: case 57: case 58: case 15: case 40: case 66: case 72: case 16837:
          return code == 121 || code == 10334 || code == 17419 || code == 17280 ? Error.create_NotAccepted(message) : Error.create_WrongCommand(message);
        case 59: case 20: case 263: case 26: case 27: case 40324: case 85: case 86: case 67: return Error.create_WrongCommand(message);
        case 6: case 7: case 89: case 91: case 189: case 9001: case 10107: case 11600: case 11602: case 13435: case 13436: return Error.create_NoConnection(message);
        default:
          return category == global::MongoDB.Driver.ServerErrorCategory.DuplicateKey ? Error.create_Duplicate(message)
            : category == global::MongoDB.Driver.ServerErrorCategory.ExecutionTimeout ? Error.create_Timeout(message) : Error.create_Other(message);
      }
    }
  }
}

namespace Plus.Mongo {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using IJson = Plus.Json._IJson;
  using Documents_ = Dafny.ISequence<Plus.Json._IJson>;
  using Number = System.Numerics.BigInteger;
  using Nothing = _System._ITuple0;
  using Handle = global::MongoDB.Driver.IClientSessionHandle;

  public partial class Database : Session {
    internal Plus.MongoLink link;   // null for `new Database` in a program, and after Close

    private Std.Wrappers._IResult<R, _IError> Do<R>(System.Func<Plus.MongoLink, R> work) {
      var link = System.Threading.Volatile.Read(ref this.link);
      if (link == null) { return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Closed()); }
      try { return Std.Wrappers.Result<R, _IError>.create_Success(work(link)); }
      catch (System.Exception e) { return Std.Wrappers.Result<R, _IError>.create_Failure(Plus.MongoLink.Fail(e)); }
    }

    public Std.Wrappers._IResult<Nothing, _IError> InsertJson(DString collection, Documents_ documents) { return Do(l => { l.Insert(null, collection, documents); return _System.Tuple0.create(); }); }
    public Std.Wrappers._IResult<Reader, _IError> FindJson(DString collection, IJson condition, IJson order, Number skip, Std.Wrappers._IOption<Number> limit) {
      return Do(l => new Reader(l.Find(null, collection, condition, order, skip, limit), null));
    }
    public Std.Wrappers._IResult<Reader, _IError> Aggregate(DString collection, Documents_ stages) { return Do(l => new Reader(l.Aggregate(null, collection, stages), null)); }
    public Std.Wrappers._IResult<Number, _IError> CountJson(DString collection, IJson condition) { return Do(l => l.Count(null, collection, condition)); }
    public Std.Wrappers._IResult<Number, _IError> ChangeJson(DString collection, IJson condition, IJson changes, bool many, bool orInsert) {
      return Do(l => l.Change(null, collection, condition, changes, many, orInsert));
    }
    public Std.Wrappers._IResult<Std.Wrappers._IOption<IJson>, _IError> ChangeFirstJson(DString collection, IJson condition, IJson order, IJson changes, bool orInsert) {
      return Do(l => l.ChangeFirst(null, collection, condition, order, changes, orInsert));
    }
    public Std.Wrappers._IResult<Number, _IError> ReplaceJson(DString collection, IJson condition, IJson document, bool orInsert) {
      return Do(l => l.Replace(null, collection, condition, document, orInsert));
    }
    public Std.Wrappers._IResult<Number, _IError> DeleteJson(DString collection, IJson condition) { return Do(l => l.Delete(null, collection, condition)); }
    public Std.Wrappers._IResult<IJson, _IError> Command(IJson command) { return Do(l => l.Command(null, Plus.JsonDocuments.ToBson(command))); }

    public Std.Wrappers._IResult<Transaction, _IError> Begin() {
      return Do(l => {
        var session = l.client.StartSession();
        try {
          session.StartTransaction(new global::MongoDB.Driver.TransactionOptions(global::MongoDB.Driver.ReadConcern.Snapshot, global::MongoDB.Driver.ReadPreference.Primary, global::MongoDB.Driver.WriteConcern.WMajority));
        } catch (System.Exception) { session.Dispose(); throw; }
        return new Transaction(l, session);
      });
    }

    public void Close() {
      var link = System.Threading.Interlocked.Exchange(ref this.link, null);
      if (link != null) { Plus.MongoLink.End(link.client); }
    }
  }

  public partial class Transaction : Session {
    private readonly Plus.MongoLink link;
    private Handle session;      // null when it is finished
    private _IError reason;      // what went wrong, if anything did: nothing can be kept

    public Transaction() { }     // for `new Transaction` in a program: it is finished
    internal Transaction(Plus.MongoLink link, Handle session) { this.link = link; this.session = session; }

    internal Std.Wrappers._IResult<R, _IError> Do<R>(System.Func<Plus.MongoLink, Handle, R> work) {
      lock (this) {
        if (session == null) { return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Closed()); }
        if (reason != null) { return Std.Wrappers.Result<R, _IError>.create_Failure(reason); }
        try { return Std.Wrappers.Result<R, _IError>.create_Success(work(link, session)); }
        catch (System.Exception e) {
          reason = Plus.MongoLink.Fail(e);
          return Std.Wrappers.Result<R, _IError>.create_Failure(reason);
        }
      }
    }

    public Std.Wrappers._IResult<Nothing, _IError> InsertJson(DString collection, Documents_ documents) { return Do((l, s) => { l.Insert(s, collection, documents); return _System.Tuple0.create(); }); }
    public Std.Wrappers._IResult<Reader, _IError> FindJson(DString collection, IJson condition, IJson order, Number skip, Std.Wrappers._IOption<Number> limit) {
      return Do((l, s) => new Reader(l.Find(s, collection, condition, order, skip, limit), this));
    }
    public Std.Wrappers._IResult<Reader, _IError> Aggregate(DString collection, Documents_ stages) { return Do((l, s) => new Reader(l.Aggregate(s, collection, stages), this)); }
    public Std.Wrappers._IResult<Number, _IError> CountJson(DString collection, IJson condition) { return Do((l, s) => l.Count(s, collection, condition)); }
    public Std.Wrappers._IResult<Number, _IError> ChangeJson(DString collection, IJson condition, IJson changes, bool many, bool orInsert) {
      return Do((l, s) => l.Change(s, collection, condition, changes, many, orInsert));
    }
    public Std.Wrappers._IResult<Std.Wrappers._IOption<IJson>, _IError> ChangeFirstJson(DString collection, IJson condition, IJson order, IJson changes, bool orInsert) {
      return Do((l, s) => l.ChangeFirst(s, collection, condition, order, changes, orInsert));
    }
    public Std.Wrappers._IResult<Number, _IError> ReplaceJson(DString collection, IJson condition, IJson document, bool orInsert) {
      return Do((l, s) => l.Replace(s, collection, condition, document, orInsert));
    }
    public Std.Wrappers._IResult<Number, _IError> DeleteJson(DString collection, IJson condition) { return Do((l, s) => l.Delete(s, collection, condition)); }
    public Std.Wrappers._IResult<IJson, _IError> Command(IJson command) { return Do((l, s) => l.Command(s, Plus.JsonDocuments.ToBson(command))); }

    public Std.Wrappers._IResult<Nothing, _IError> Finish(bool keep) {
      lock (this) {
        if (session == null) { return Std.Wrappers.Result<Nothing, _IError>.create_Failure(Error.create_Closed()); }
        var ending = session;
        session = null;
        try {
          if (keep && reason == null) { ending.CommitTransaction(); }
          else {
            // The server forgets it by itself when this does not reach it.
            try { ending.AbortTransaction(); } catch (System.Exception) { }
          }
          return keep && reason != null ? Std.Wrappers.Result<Nothing, _IError>.create_Failure(reason)
            : Std.Wrappers.Result<Nothing, _IError>.create_Success(_System.Tuple0.create());
        } catch (System.Exception e) {
          // Kept or not? Nobody knows, so it is no Conflict, after which it would be done again.
          bool isUnknown = e is global::MongoDB.Driver.MongoException m && m.HasErrorLabel("UnknownTransactionCommitResult");
          return Std.Wrappers.Result<Nothing, _IError>.create_Failure(isUnknown ? Error.create_NoConnection(Plus.Interop.ToDafny(e.Message)) : Plus.MongoLink.Fail(e));
        } finally { ending.Dispose(); }
      }
    }
  }

  public partial class Reader {
    private readonly Transaction transaction;   // null: on its own
    private readonly object gate;
    private global::MongoDB.Driver.IAsyncCursor<IJson> cursor;   // null: at the end, closed or failed
    private System.Collections.Generic.IEnumerator<IJson> batch;
    private _IError reason;                                    // why there are no more; null at the end

    public Reader() { gate = this; reason = Error.create_Closed(); }
    internal Reader(global::MongoDB.Driver.IAsyncCursor<IJson> cursor, Transaction transaction) { this.cursor = cursor; this.transaction = transaction; gate = transaction != null ? transaction : this; }

    public Std.Wrappers._IResult<Documents_, _IError> Take(Number most) {
      lock (gate) {
        if (reason != null) { return Std.Wrappers.Result<Documents_, _IError>.create_Failure(reason); }
        var r = transaction != null ? transaction.Do((l, s) => Some(most)) : Alone(most);
        if (r.is_Failure) { reason = r.dtor_error; Release(); }
        return r;
      }
    }

    private Std.Wrappers._IResult<Documents_, _IError> Alone(Number most) {
      try { return Std.Wrappers.Result<Documents_, _IError>.create_Success(Some(most)); }
      catch (System.Exception e) { return Std.Wrappers.Result<Documents_, _IError>.create_Failure(Plus.MongoLink.Fail(e)); }
    }

    private Documents_ Some(Number most) {
      var some = new System.Collections.Generic.List<IJson>();
      while (cursor != null && some.Count < most) {
        if (batch != null && batch.MoveNext()) { some.Add(batch.Current); }
        else if (cursor.MoveNext()) { batch = cursor.Current.GetEnumerator(); }
        else { Release(); }
      }
      return Plus.Interop.Own(some.ToArray());
    }

    public void Close() { lock (gate) { reason ??= Error.create_Closed(); Release(); } }

    private void Release() {
      try { cursor?.Dispose(); } catch (System.Exception) { }
      cursor = null;
      batch = null;
    }
  }
}
