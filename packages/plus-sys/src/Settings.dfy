// Plus.Settings: the settings of a program as a value of your own datatype, from a file, the environment and the command line.
//
//   datatype {:json} Settings = Settings({:default 8080} port: nat, database: Database)
//
//   var settings :- Settings.Load(SettingsSchema(), "notes.toml", "NOTES", arguments);
//
//   notes.toml       port = 8081
//   environment      NOTES_PORT=8082              NOTES_DATABASE_URL=...  for the field url inside of database
//   command line     --port 8083                  --database-url=...
//
// The later one wins, setting by setting. What is wrong is said with the place it is from: "NOTES_PORT must be at most 65535".
module Plus.Settings {
  import opened Std.Wrappers
  import opened Values = Json
  import S = Schema
  import Commands
  import Env
  import Files
  import Plain
  import Text
  import Toml

  // Where a value is from.
  datatype Source =
    | File(name: string)
    | Environment(prefix: string)
    | CommandLine

  // Settings from one place, as an object with only what is said there.
  datatype Layer = Layer(source: Source, json: Json)

  // A setting: ["database", "url"], and what it looks like.
  datatype Setting = Setting(path: seq<string>, property: S.Property)

  // ---------------------------------------------------------------- one over the other

  // Objects are put together field by field; of anything else the later one counts.
  function Over(under: Json, over: Json): Json
    decreases over, 1
  { if under.Object? && over.Object? then Object(OverEach(under.fields, over.fields)) else over }

  function OverEach(under: seq<(string, Json)>, over: seq<(string, Json)>): seq<(string, Json)>
    decreases over, 0
  {
    if over == [] then under
    else
      OverEach(With(under, over[0].0, Changed(Get(under, over[0].0), over[0])), over[1..])
  }

  function Changed(before: Option<Json>, field: (string, Json)): Json
    decreases field
  { match before case Some(old_) => Over(old_, field.1) case None => field.1 }

  // The fields with this one changed, or behind the others.
  function With(fields: seq<(string, Json)>, name: string, value: Json): (r: seq<(string, Json)>)
    ensures Get(r, name) == Some(value) && forall other | other != name :: Get(r, other) == Get(fields, other)
  {
    if fields == [] then [(name, value)]
    else if fields[0].0 == name then
      assert ([(name, value)] + fields[1..])[1..] == fields[1..];
      [(name, value)] + fields[1..]
    else
      var rest := With(fields[1..], name, value);
      assert ([fields[0]] + rest)[1..] == rest;
      [fields[0]] + rest
  }

  function At(json: Json, path: seq<string>): Option<Json>
    decreases |path|
  {
    if path == [] then Some(json)
    else if !json.Object? then None
    else match Get(json.fields, path[0]) case Some(value) => At(value, path[1..]) case None => None
  }

  // Says something at the path, or on the way to it something that is no object.
  predicate Speaks(json: Json, path: seq<string>)
    decreases |path|
  {
    if path == [] || !json.Object? then true
    else match Get(json.fields, path[0]) case Some(value) => Speaks(value, path[1..]) case None => false
  }

  // Where the later one says something it is as it says, and elsewhere all is as before.
  lemma LaterWins(under: Json, over: Json, path: seq<string>)
    requires under.Object? && Toml.HasDistinctNames(over)
    ensures !Speaks(over, path) ==> At(Over(under, over), path) == At(under, path)
    ensures Speaks(over, path) && (At(over, path).None? || !At(over, path).value.Object?) ==> At(Over(under, over), path) == At(over, path)
    decreases |path|
  {
    if path != [] && over.Object? {
      var name, rest := path[0], path[1..];
      EachWins(under.fields, over.fields, name);
      match Get(over.fields, name)
      case None =>
      case Some(value) =>
        DistinctIn(over.fields, name);
        match Get(under.fields, name)
        case None => Silent(value, rest);
        case Some(old_) => if old_.Object? { LaterWins(old_, value, rest); } else { Silent(value, rest); }
    }
  }

  lemma Silent(json: Json, path: seq<string>)
    ensures !Speaks(json, path) ==> At(json, path).None?
    decreases |path|
  { if path != [] && json.Object? { match Get(json.fields, path[0]) case Some(value) => Silent(value, path[1..]); case None => } }

  lemma DistinctIn(fields: seq<(string, Json)>, name: string)
    requires Toml.HasDistinctNames(Object(fields)) && Get(fields, name).Some?
    ensures Toml.HasDistinctNames(Get(fields, name).value)
  { var i :| 0 <= i < |fields| && fields[i] == (name, Get(fields, name).value); assert fields[i].1 == Get(fields, name).value; }

  lemma EachWins(under: seq<(string, Json)>, over: seq<(string, Json)>, name: string)
    requires Toml.AreDistinct(over)
    ensures Get(OverEach(under, over), name) ==
            match Get(over, name) case None => Get(under, name) case Some(value) => Some(Changed(Get(under, name), (name, value)))
    decreases |over|
  {
    if over != [] {
      var (first, value) := over[0];
      assert Toml.AreDistinct(over[1..]) by { forall i, j | 0 <= i < j < |over[1..]| ensures over[1..][i].0 != over[1..][j].0 { assert over[i + 1].0 != over[j + 1].0; } }
      EachWins(With(under, first, Changed(Get(under, first), over[0])), over[1..], name);
      if first == name {
        assert Get(over[1..], name).None? by { if Get(over[1..], name).Some? { var i :| 0 <= i < |over[1..]| && over[1..][i].0 == name; assert over[i + 1].0 == over[0].0; } }
      }
    }
  }

  // ---------------------------------------------------------------- what there is to set

  function SettingsOf(properties: seq<S.Property>, path: seq<string> := []): seq<Setting>
    decreases properties
  {
    if properties == [] then []
    else
      var p := properties[0];
      var inner := Commands.Inner(p.shape);
      (if inner.ObjectShape? then SettingsOf(inner.properties, path + [p.name]) else [Setting(path + [p.name], p)]) + SettingsOf(properties[1..], path)
  }

  // dueBefore inside of task is --task-due-before, and TASK_DUE_BEFORE behind the prefix.
  function OptionOf(path: seq<string>): string { Text.Join(seq(|path|, i requires 0 <= i < |path| => Commands.OptionName(path[i])), "-") }

  function VariableOf(prefix: string, path: seq<string>): string {
    prefix + "_" + Text.ToUpperAscii(Text.Replace(OptionOf(path), "-", "_"))
  }

  // A list is divided at its commas, unless it is written as JSON.
  function ValueOf(shape: S.Shape, text: string): Json {
    var inner := Commands.Inner(shape);
    if inner.ListShape? && !("[" <= Text.TrimStart(text)) then
      (if text == "" then Array([]) else var parts := Text.Split(text, ','); Array(seq(|parts|, i requires 0 <= i < |parts| => OneOf(inner.item, Text.Trim(parts[i])))))
    else OneOf(shape, text)
  }

  function OneOf(shape: S.Shape, text: string): Json {
    var inner := Commands.Inner(shape);
    var small := Text.ToLowerAscii(text);
    if inner.BoolShape? && small in ["true", "yes", "on", "1"] then Bool(true)
    else if inner.BoolShape? && small in ["false", "no", "off", "0"] then Bool(false)
    else Commands.JsonOf(shape, text)
  }

  // An object with only this in it.
  function Alone(path: seq<string>, value: Json): Json
    decreases |path|
  { if path == [] then value else Object([(path[0], Alone(path[1..], value))]) }

  function OfVariables(settings: seq<Setting>, prefix: string, variables: map<string, string>, done: Json := Object([])): Json
    decreases |settings|
  {
    if settings == [] then done
    else
      var name := VariableOf(prefix, settings[0].path);
      var shape := settings[0].property.shape;
      // PORT= is how some systems say that nothing is set. Of a text or a list it is the empty one.
      var isSet := name in variables && (variables[name] != "" || Commands.Inner(shape).ListShape? || Commands.Inner(shape).StringShape?);
      OfVariables(settings[1..], prefix, variables, if isSet then Over(done, Alone(settings[0].path, ValueOf(settings[0].property.shape, variables[name]))) else done)
  }

  function Named(settings: seq<Setting>, option: string): Option<Setting>
    decreases |settings|
  { if settings == [] then None else if OptionOf(settings[0].path) == option then Some(settings[0]) else Named(settings[1..], option) }

  // With this value; more of a list come behind those that are there already: --admin ana --admin bo
  function Given(done: Json, setting: Setting, text: string): Json {
    var value := ValueOf(setting.property.shape, text);
    var more := match At(done, setting.path) case Some(Array(before)) => if value.Array? then Array(before + value.items) else value case _ => value;
    Over(done, Alone(setting.path, more))
  }

  // --port 8083, --port=8083, --verbose
  function OfArguments(settings: seq<Setting>, arguments: seq<string>, i: nat := 0, done: Json := Object([])): Result<Json, string>
    requires i <= |arguments|
    decreases |arguments| - i
  {
    if i == |arguments| then Success(done)
    else if !("--" <= arguments[i]) then Failure("nothing takes the argument " + Commands.Shown(arguments[i]))
    else
      var name, end := Commands.NameIn(arguments[i]), Commands.NameEnd(arguments[i]);
      match Named(settings, name)
      case None => Failure("there is no option --" + Commands.Shown(name))
      case Some(setting) =>
        var shape := setting.property.shape;
        var isFlag := Commands.Inner(shape).BoolShape? && !(i + 1 < |arguments| && Text.ToLowerAscii(arguments[i + 1]) in ["true", "false", "yes", "no", "on", "off", "1", "0"]);
        if end < |arguments[i]| then OfArguments(settings, arguments, i + 1, Given(done, setting, arguments[i][end + 1..]))
        else if isFlag then OfArguments(settings, arguments, i + 1, Over(done, Alone(setting.path, Bool(true))))
        else if i + 1 == |arguments| then Failure("--" + name + " needs a value")
        else OfArguments(settings, arguments, i + 2, Given(done, setting, arguments[i + 1]))
  }

  // ---------------------------------------------------------------- what is wrong

  // The first name in a file that means nothing: a slip of the pen would otherwise go unseen.
  function Stranger(shape: S.Shape, json: Json, path: string := ""): Option<string>
    decreases json, 1
  {
    var inner := Commands.Inner(shape);
    if json.Object? && inner.ObjectShape? then StrangerIn(inner.properties, json.fields, path)
    else if json.Array? && inner.ListShape? then StrangerItem(inner.item, json.items, path)
    else None
  }

  function StrangerItem(shape: S.Shape, items: seq<Json>, path: string, i: nat := 0): Option<string>
    requires i <= |items|
    decreases items, |items| - i
  {
    if i == |items| then None
    else
      var found := Stranger(shape, items[i], path);
      if found.Some? then found else StrangerItem(shape, items, path, i + 1)
  }

  function StrangerIn(properties: seq<S.Property>, fields: seq<(string, Json)>, path: string): Option<string>
    decreases fields, 0
  {
    if fields == [] then None
    else
      match StrangerField(properties, fields[0], path) case Some(found) => Some(found) case None => StrangerIn(properties, fields[1..], path)
  }

  function StrangerField(properties: seq<S.Property>, field: (string, Json), path: string): Option<string>
    decreases field, 0
  { match Commands.Find(properties, field.0) case None => Some(path + field.0) case Some(p) => Stranger(p.shape, field.1, path + field.0 + ".") }

  function Names(path: seq<Step>): seq<string>
    decreases |path|
  { if path == [] || path[0].Index? then [] else [path[0].name] + Names(path[1..]) }

  // The last one that says something there, as its value counts.
  function SourceOf(layers: seq<Layer>, path: seq<string>): Option<Source>
    decreases |layers|
  { if layers == [] then None else if At(layers[|layers| - 1].json, path).Some? then Some(layers[|layers| - 1].source) else SourceOf(layers[..|layers| - 1], path) }

  // The name of a setting as its source has it.
  function NameIn(source: Source, path: seq<string>): string {
    match source
    case File(name) => name + ": " + Text.Join(path, ".")
    case Environment(prefix) => VariableOf(prefix, path)
    case CommandLine => "--" + OptionOf(path)
  }

  function Ways(layers: seq<Layer>, path: seq<string>): seq<string>
    decreases |layers|
  {
    if layers == [] then []
    else [match layers[0].source case File(name) => Text.Join(path, ".") + " in " + name case source => NameIn(source, path)] + Ways(layers[1..], path)
  }

  function Describe(layers: seq<Layer>, problem: S.Problem): string {
    var path := Names(problem.path);
    if problem.fault.Absent? then Text.Join(path, ".") + " is missing: set " + Text.Join(Ways(layers, path), " or ")
    else (match SourceOf(layers, path) case Some(source) => NameIn(source, path) case None => Text.Join(path, ".")) + " " + S.DescribeFault(problem.fault)
  }

  // ---------------------------------------------------------------- all together

  // The objects that have to be there, with nothing in them: so it is "database.url is missing", and an object whose fields all have a default needs no mention.
  function Skeleton(properties: seq<S.Property>): seq<(string, Json)>
    decreases properties
  {
    if properties == [] then []
    else (if properties[0].required && properties[0].shape.ObjectShape? then [(properties[0].name, Object(Skeleton(properties[0].shape.properties)))] else []) + Skeleton(properties[1..])
  }

  function Merged(base: Json, layers: seq<Layer>): Json
    decreases |layers|
  { if layers == [] then base else Over(Merged(base, layers[..|layers| - 1]), layers[|layers| - 1].json) }

  function Read<T>(schema: S.Schema<T>, layers: seq<Layer>): Result<T, string> {
    var base := Object(if schema.shape.ObjectShape? then Skeleton(schema.shape.properties) else []);
    match schema.read(Merged(base, layers))
    case Success(x) => Success(x)
    case Failure(problems) => Failure(Text.Join(seq(|problems|, i requires 0 <= i < |problems| => Describe(layers, problems[i])), "\n"))
  }

  // What the program gets follows the rules of its datatype, wherever it is from.
  lemma ReadHolds<T(!new)>(schema: S.Schema<T>, layers: seq<Layer>)
    requires S.Correct(schema)
    ensures Read(schema, layers).Success? ==> schema.holds(Read(schema, layers).value)
  {}

  function OfFile(shape: S.Shape, name: string, text: string): Result<Layer, string> {
    var json :- if ".json" <= Text.ToLowerAscii(LastOf(name, 5)) then Values.Parse(text).MapFailure(error => name + ", " + Values.Describe(error)) else Toml.Parse(text).MapFailure(message => name + ", " + message);
    if !json.Object? then Failure(name + ": this is no object")
    else match Stranger(shape, json) case Some(found) => Failure(name + ": there is no setting " + Commands.Shown(found)) case None => Success(Layer(File(name), json))
  }

  function LastOf(text: string, n: nat): string { if |text| <= n then text else text[|text| - n..] }

  // `file` in TOML, or in JSON when its name ends with .json. When it is not there, the others say it all. "": no file.
  // Each variable begins with `prefix` and a _; without a prefix the environment is not asked, as USER and PATH there are not meant for this.
  // Several lines in Failure say what is wrong with several settings.
  method Load<T>(schema: S.Schema<T>, file: string := "", prefix: string := "", arguments: seq<string> := []) returns (r: Result<T, string>)
    requires schema.shape.ObjectShape?
  {
    var settings := SettingsOf(schema.shape.properties);
    var layers: seq<Layer> := [];
    if file != "" {
      var text := Files.ReadText(file);
      match text
      case Success(t) => var layer :- OfFile(schema.shape, file, t); layers := [layer];
      case Failure(NotFound(_)) => layers := [Layer(File(file), Object([]))];
      case Failure(error) => return Failure(file + (if error.InvalidText? then " is no text in UTF-8" else if error.PermissionDenied? then " is there, and may not be read" else " cannot be read"));
    }
    var given :- OfArguments(settings, arguments);
    match Stranger(schema.shape, given) { case Some(found) => return Failure("on the command line: there is no setting " + Commands.Shown(found)); case None => }
    if prefix != "" {
      var variables := Env.All();
      var said := OfVariables(settings, prefix, variables);
      match Stranger(schema.shape, said) { case Some(found) => return Failure("in the environment: there is no setting " + Commands.Shown(found)); case None => }
      layers := layers + [Layer(Environment(prefix), said)];
    }
    return Read(schema, layers + [Layer(CommandLine, given)]);
  }

  // ---------------------------------------------------------------- the text that explains them

  // One line for each setting, for --help and for a README.
  function Usage<T>(schema: S.Schema<T>, prefix: string := ""): string
    requires schema.shape.ObjectShape?
  {
    var settings := SettingsOf(schema.shape.properties);
    Text.Join(seq(|settings|, i requires 0 <= i < |settings| => LineOf(settings[i], prefix)), "")
  }

  function LineOf(setting: Setting, prefix: string): string {
    var p := setting.property;
    var name := "  --" + OptionOf(setting.path) + (if Commands.Inner(p.shape).BoolShape? then "" else " " + Commands.ValueText(p.shape));
    var about := Text.Join((if p.description == "" then [] else [p.description]) + (if p.required then ["needed"] else match p.absent case Some(json) => if json == Bool(false) || json == Array([]) then [] else ["else " + Plain.TextOf(json)] case None => []) + (if prefix == "" then [] else [VariableOf(prefix, setting.path)]), "; ");
    Commands.Explained(name, about)
  }
}
