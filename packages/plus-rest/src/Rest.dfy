// Plus.Rest: REST APIs. An API is a table of endpoints; each says how a request becomes a value of your
// own `Action` datatype, so your code gets checked, typed values and never the raw request:
//
//   datatype Action = ListNotes(limit: nat) | CreateNote(note: NewNote) | ReadNote(id: nat)
//
//   Get("/notes", QueryOr("limit", IntsBetween(1, 100), 20).To(limit => ListNotes(limit)))
//   Post("/notes", Body(NewNoteSchema()).To(note => CreateNote(note)))
//   Get("/notes/{id}", Path("id", Nats()).To(id => ReadNote(id)))
//
// Everything in this module is pure. What to do with an action is a method, with effects, that runs in
// parallel for different requests: see Plus.RestServer. Requests that do not fit are answered with 400, 401, 403,
// 404, 405, 415 or 422 and a list of everything that is wrong (RFC 9457 problem details).
module Plus.Rest {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message = Http.Message
  import Cookies = Http.Cookies
  import Forms = Http.Forms
  import Origins = Http.Origins
  import RateLimit = Http.RateLimit
  import Router = Http.Router
  import Json
  import S = Schema
  import Format
  import Plain
  import Text
  import Url

  // ---------------------------------------------------------------- parameters

  // Parameters have the schemas of Plus.Schema, as bodies do: Query("limit", IntsBetween(1, 100)). A parameter is text, so
  // what is in it depends on the shape of the schema: a number, "true" or "false", or the text itself. See Plus.Plain.

  // ---------------------------------------------------------------- inputs

  datatype Place = InPath | InQuery | InHeader | InCookie | InForm

  // `isMany`: it can be there several times, and `shape` is a list of all.
  // `absent` is what counts when it is not there, as JSON.
  datatype Parameter = Parameter(
    place: Place, name: string, required: bool, shape: S.Shape, description: string, isMany: bool := false, absent: Option<Json.Json> := None)

  datatype Problem =
    | WrongParameter(place: Place, name: string, fault: S.Fault)
    // The body is JSON, but not what was asked for.
    | WrongBody(problem: S.Problem)
    // The body is not JSON.
    | NotJson(reason: BodyError)
    // The body says that it is something else.
    | WrongContentType(wanted: string)
    // The body is not a well made form.
    | NotForm(formError: Forms.Error)
    // Nobody is logged in.
    | NoUser

  // A request with its path parameters, its query and its form taken apart.
  datatype Call = Call(
    request: Request,
    path: Router.Parameters,
    query: seq<(string, string)>,
    form: Result<seq<Forms.Part>, Problem> := Failure(WrongContentType(FormTypes)),
    user: Option<string> := None)   // who sent it, for Me

  const FormTypes := "multipart/form-data"

  // What an endpoint takes as the body.
  datatype BodyShape =
    | NoBody
    | JsonBody(shape: S.Shape)
    | FormBody(fields: seq<Parameter>)
    | BytesBody(contentType: string)
    // Inputs that want different things. A mistake, see Mistakes.
    | MixedBodies
  {
    function And(other: BodyShape): BodyShape {
      match (this, other)
      case (NoBody, _) => other
      case (_, NoBody) => this
      case (FormBody(a), FormBody(b)) => FormBody(a + b)
      case (_, _) => MixedBodies
    }
  }

  // How a T is read from a request, or everything that is wrong; and what that takes, for documentation.
  datatype Input<!T> = Input(
    parameters: seq<Parameter>,
    body: BodyShape,
    read: Call -> Result<T, seq<Problem>>,
    needsUser: bool := false)   // an endpoint with this input needs a token
  {
    // Several inputs, and the function that gets them: Path("id", Ids()).And(Body(NewNoteSchema())).To(Change). The inputs have
    // to be of the types of its parameters. Problems of all inputs are reported.
    function And<B>(b: Input<B>): Inputs2<T, B> { Inputs2(this, b) }

    function To<R>(make: T -> R): Input<R> { Map(this, make) }
  }

  // What And makes: two to eight inputs that wait for their To. Each has the inputs side by side. As pairs of pairs of pairs, which is shorter
  // here, they are types without an end for the native compiler. It stops at a depth of five, and a program that needs more fails when it runs.

  datatype Inputs2<!A, !B> = Inputs2(a: Input<A>, b: Input<B>)
  {
    function And<C>(c: Input<C>): Inputs3<A, B, C> { Inputs3(a, b, c) }

    function To<R>(make: (A, B) -> R): Input<R> {
      Input(a.parameters + b.parameters,
            a.body.And(b.body),
            (call: Call) =>
              var r1, r2 := a.read(call), b.read(call);
              if r1.Success? && r2.Success?
              then Success(make(r1.value, r2.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2)),
            a.needsUser || b.needsUser)
    }
  }

  datatype Inputs3<!A, !B, !C> = Inputs3(a: Input<A>, b: Input<B>, c: Input<C>)
  {
    function And<D>(d: Input<D>): Inputs4<A, B, C, D> { Inputs4(a, b, c, d) }

    function To<R>(make: (A, B, C) -> R): Input<R> {
      Input(a.parameters + b.parameters + c.parameters,
            a.body.And(b.body).And(c.body),
            (call: Call) =>
              var r1, r2, r3 := a.read(call), b.read(call), c.read(call);
              if r1.Success? && r2.Success? && r3.Success?
              then Success(make(r1.value, r2.value, r3.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2) + ProblemsOf(r3)),
            a.needsUser || b.needsUser || c.needsUser)
    }
  }

  datatype Inputs4<!A, !B, !C, !D> = Inputs4(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>)
  {
    function And<E>(e: Input<E>): Inputs5<A, B, C, D, E> { Inputs5(a, b, c, d, e) }

    function To<R>(make: (A, B, C, D) -> R): Input<R> {
      Input(a.parameters + b.parameters + c.parameters + d.parameters,
            a.body.And(b.body).And(c.body).And(d.body),
            (call: Call) =>
              var r1, r2, r3, r4 := a.read(call), b.read(call), c.read(call), d.read(call);
              if r1.Success? && r2.Success? && r3.Success? && r4.Success?
              then Success(make(r1.value, r2.value, r3.value, r4.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2) + ProblemsOf(r3) + ProblemsOf(r4)),
            a.needsUser || b.needsUser || c.needsUser || d.needsUser)
    }
  }

  datatype Inputs5<!A, !B, !C, !D, !E> = Inputs5(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>)
  {
    function And<F>(f: Input<F>): Inputs6<A, B, C, D, E, F> { Inputs6(a, b, c, d, e, f) }

    function To<R>(make: (A, B, C, D, E) -> R): Input<R> {
      Input(a.parameters + b.parameters + c.parameters + d.parameters + e.parameters,
            a.body.And(b.body).And(c.body).And(d.body).And(e.body),
            (call: Call) =>
              var r1, r2, r3, r4, r5 := a.read(call), b.read(call), c.read(call), d.read(call), e.read(call);
              if r1.Success? && r2.Success? && r3.Success? && r4.Success? && r5.Success?
              then Success(make(r1.value, r2.value, r3.value, r4.value, r5.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2) + ProblemsOf(r3) + ProblemsOf(r4) + ProblemsOf(r5)),
            a.needsUser || b.needsUser || c.needsUser || d.needsUser || e.needsUser)
    }
  }

  datatype Inputs6<!A, !B, !C, !D, !E, !F> = Inputs6(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>, f: Input<F>)
  {
    function And<G>(g: Input<G>): Inputs7<A, B, C, D, E, F, G> { Inputs7(a, b, c, d, e, f, g) }

    function To<R>(make: (A, B, C, D, E, F) -> R): Input<R> {
      Input(a.parameters + b.parameters + c.parameters + d.parameters + e.parameters + f.parameters,
            a.body.And(b.body).And(c.body).And(d.body).And(e.body).And(f.body),
            (call: Call) =>
              var r1, r2, r3, r4, r5, r6 := a.read(call), b.read(call), c.read(call), d.read(call), e.read(call), f.read(call);
              if r1.Success? && r2.Success? && r3.Success? && r4.Success? && r5.Success? && r6.Success?
              then Success(make(r1.value, r2.value, r3.value, r4.value, r5.value, r6.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2) + ProblemsOf(r3) + ProblemsOf(r4) + ProblemsOf(r5) + ProblemsOf(r6)),
            a.needsUser || b.needsUser || c.needsUser || d.needsUser || e.needsUser || f.needsUser)
    }
  }

  datatype Inputs7<!A, !B, !C, !D, !E, !F, !G> = Inputs7(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>, f: Input<F>, g: Input<G>)
  {
    function And<H>(h: Input<H>): Inputs8<A, B, C, D, E, F, G, H> { Inputs8(a, b, c, d, e, f, g, h) }

    function To<R>(make: (A, B, C, D, E, F, G) -> R): Input<R> {
      Input(a.parameters + b.parameters + c.parameters + d.parameters + e.parameters + f.parameters + g.parameters,
            a.body.And(b.body).And(c.body).And(d.body).And(e.body).And(f.body).And(g.body),
            (call: Call) =>
              var r1, r2, r3, r4, r5, r6, r7 := a.read(call), b.read(call), c.read(call), d.read(call), e.read(call), f.read(call), g.read(call);
              if r1.Success? && r2.Success? && r3.Success? && r4.Success? && r5.Success? && r6.Success? && r7.Success?
              then Success(make(r1.value, r2.value, r3.value, r4.value, r5.value, r6.value, r7.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2) + ProblemsOf(r3) + ProblemsOf(r4) + ProblemsOf(r5) + ProblemsOf(r6) + ProblemsOf(r7)),
            a.needsUser || b.needsUser || c.needsUser || d.needsUser || e.needsUser || f.needsUser || g.needsUser)
    }
  }

  datatype Inputs8<!A, !B, !C, !D, !E, !F, !G, !H> = Inputs8(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>, f: Input<F>, g: Input<G>, h: Input<H>)
  {
    function To<R>(make: (A, B, C, D, E, F, G, H) -> R): Input<R> {
      Input(a.parameters + b.parameters + c.parameters + d.parameters + e.parameters + f.parameters + g.parameters + h.parameters,
            a.body.And(b.body).And(c.body).And(d.body).And(e.body).And(f.body).And(g.body).And(h.body),
            (call: Call) =>
              var r1, r2, r3, r4, r5, r6, r7, r8 := a.read(call), b.read(call), c.read(call), d.read(call), e.read(call), f.read(call), g.read(call), h.read(call);
              if r1.Success? && r2.Success? && r3.Success? && r4.Success? && r5.Success? && r6.Success? && r7.Success? && r8.Success?
              then Success(make(r1.value, r2.value, r3.value, r4.value, r5.value, r6.value, r7.value, r8.value))
              else Failure(ProblemsOf(r1) + ProblemsOf(r2) + ProblemsOf(r3) + ProblemsOf(r4) + ProblemsOf(r5) + ProblemsOf(r6) + ProblemsOf(r7) + ProblemsOf(r8)),
            a.needsUser || b.needsUser || c.needsUser || d.needsUser || e.needsUser || f.needsUser || g.needsUser || h.needsUser)
    }
  }

  function ReadParameter<T>(place: Place, name: string, text: Option<string>, schema: S.Schema<T>)
    : Result<T, seq<Problem>>
  {
    match text
    case None => Failure([WrongParameter(place, name, S.Absent)])
    case Some(text) =>
      match Plain.Read(schema, text)
      case Success(x) => Success(x)
      case Failure(fault) => Failure([WrongParameter(place, name, fault)])
  }

  // Nothing wrong when the parameter is absent.
  function ReadIfThere<T>(place: Place, name: string, text: Option<string>, schema: S.Schema<T>)
    : Result<Option<T>, seq<Problem>>
  {
    if text.None? then Success(None)
    else
      match ReadParameter(place, name, text, schema)
      case Success(x) => Success(Some(x))
      case Failure(problems) => Failure(problems)
  }

  // `{name}` of the endpoint's path.
  function Path<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<T> {
    Input([Parameter(InPath, name, true, schema.shape, description)], NoBody, (call: Call) =>
      ReadParameter(InPath, name, if name in call.path then Some(call.path[name]) else None, schema))
  }

  // A query parameter that must be there.
  function Query<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<T> {
    Input([Parameter(InQuery, name, true, schema.shape, description)], NoBody, (call: Call) =>
      ReadParameter(InQuery, name, Url.Parameter(call.query, name), schema))
  }

  // None when it is absent.
  function OptionalQuery<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<Option<T>> {
    Input([Parameter(InQuery, name, false, schema.shape, description)], NoBody, (call: Call) =>
      ReadIfThere(InQuery, name, Url.Parameter(call.query, name), schema))
  }

  // `absent` when it is absent.
  function QueryOr<T>(name: string, schema: S.Schema<T>, absent: T, description: string := ""): Input<T> {
    Input([Parameter(InQuery, name, false, schema.shape, description, absent := Some(schema.write(absent)))], NoBody, (call: Call) =>
      match ReadIfThere(InQuery, name, Url.Parameter(call.query, name), schema)
      case Success(x) => Success(x.GetOr(absent))
      case Failure(problems) => Failure(problems))
  }

  // All parameters of the query as one value: the fields of a datatype, each under its name. What the schema says about a field that is
  // left out is so here as well. A list is there once for each item. Plus.Plain.Pairs writes them, for a client.
  function QueryOf<T>(schema: S.Schema<T>): Input<T>
    requires schema.shape.ObjectShape?
  {
    var properties := schema.shape.properties;
    Input(seq(|properties|, i requires 0 <= i < |properties| => QueryParameter(properties[i])), NoBody, (call: Call) =>
      match schema.read(Json.Object(QueryFields(properties, call.query)))
      case Success(x) => Success(x)
      case Failure(problems) => Failure(seq(|problems|, i requires 0 <= i < |problems| => InTheQuery(problems[i]))))
  }

  function QueryParameter(p: S.Property): Parameter {
    var shape := if p.shape.OptionShape? then p.shape.inner else p.shape;
    Parameter(InQuery, p.name, p.required && !shape.ListShape?, shape, p.description, shape.ListShape?, if p.absent == Some(Json.Null) then None else p.absent)
  }

  // What is absent stays out, so that the schema says what that means. No item of a list that has to be there is an empty list.
  function QueryFields(properties: seq<S.Property>, query: seq<(string, string)>): seq<(string, Json.Json)> {
    if |properties| == 0 then []
    else
      var p := properties[0];
      var shape := if p.shape.OptionShape? then p.shape.inner else p.shape;
      (if shape.ListShape? then
         var texts := TextsOf(p.name, query);
         if texts == [] && !p.required then []
         else [(p.name, Json.Array(seq(|texts|, i requires 0 <= i < |texts| => Plain.JsonOf(shape.item, texts[i]))))]
       else
         match Url.Parameter(query, p.name)
         case Some(text) => [(p.name, Plain.JsonOf(shape, text))]
         case None => []) + QueryFields(properties[1..], query)
  }

  function {:tailrecursion} TextsOf(name: string, query: seq<(string, string)>, i: nat := 0, done: seq<string> := []): seq<string>
    requires i <= |query|
    decreases |query| - i
  {
    if i == |query| then done
    else TextsOf(name, query, i + 1, if query[i].0 == name then done + [query[i].1] else done)
  }

  function InTheQuery(problem: S.Problem): Problem {
    if |problem.path| > 0 && problem.path[0].Key? then WrongParameter(InQuery, problem.path[0].name, problem.fault)
    else WrongParameter(InQuery, "", problem.fault)
  }

  // Who is logged in, as an input like any other: Me(Ids()), when users are numbers. An endpoint that asks for it needs a
  // token by itself. Who a token belongs to is for the server to say: Plus.Web.App.login, or RestServer.NewWithUsers.
  function Me<T>(schema: S.Schema<T>): Input<T> {
    Input([], NoBody, (call: Call) =>
      match ReadParameter(InHeader, "Authorization", call.user, schema)
      case Success(user) => Success(user)
      case Failure(_) => Failure([NoUser]),
      true)
  }

  // The request as it is, for what the other inputs do not cover.
  function WholeRequest(): Input<Request> { Input([], NoBody, (call: Call) => Success(call.request)) }

  // Every value of a query parameter that can be repeated: "?tag=a&tag=b".
  function QueryList<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<seq<T>> {
    Input([Parameter(InQuery, name, false, S.ListShape(schema.shape, None), description, true)], NoBody, (call: Call) =>
      ReadAll(name, call.query, schema))
  }

  // From the i-th parameter on, after those that are done. The list can be long: a tool of Plus.Mcp is not limited to
  // the length of an address.
  function {:tailrecursion} ReadAll<T>(name: string, query: seq<(string, string)>, schema: S.Schema<T>, i: nat := 0,
                                       done: seq<T> := [], problems: seq<Problem> := []): Result<seq<T>, seq<Problem>>
    requires i <= |query|
    decreases |query| - i
  {
    if i == |query| then if problems == [] then Success(done) else Failure(problems)
    else if query[i].0 != name then ReadAll(name, query, schema, i + 1, done, problems)
    else
      match ReadParameter(InQuery, name, Some(query[i].1), schema)
      case Success(x) => ReadAll(name, query, schema, i + 1, done + [x], problems)
      case Failure(more) => ReadAll(name, query, schema, i + 1, done, problems + more)
  }

  // A request header, whose name is compared without regard to case.
  function Header<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<T> {
    Input([Parameter(InHeader, name, true, schema.shape, description)], NoBody, (call: Call) =>
      ReadParameter(InHeader, name, call.request.Header(name), schema))
  }

  function OptionalHeader<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<Option<T>> {
    Input([Parameter(InHeader, name, false, schema.shape, description)], NoBody, (call: Call) =>
      ReadIfThere(InHeader, name, call.request.Header(name), schema))
  }

  // A cookie. For the one that says who the user is, see Api.tokenCookie.
  function Cookie<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<T> {
    Input([Parameter(InCookie, name, true, schema.shape, description)], NoBody, (call: Call) =>
      ReadParameter(InCookie, name, Cookies.CookieValue(call.request, name), schema))
  }

  function OptionalCookie<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<Option<T>> {
    Input([Parameter(InCookie, name, false, schema.shape, description)], NoBody, (call: Call) =>
      ReadIfThere(InCookie, name, Cookies.CookieValue(call.request, name), schema))
  }

  // ---------------------------------------------------------------- forms

  // The form of a web page as the body, in place of JSON: these read its fields. All of it is in memory: for larger
  // files, take a Server.Streaming with Plus.Http.Transfer.

  function FormInput<T>(field: Parameter, read: seq<Forms.Part> -> Result<T, seq<Problem>>): Input<T> {
    Input([], FormBody([field]), (call: Call) =>
      match call.form
      case Success(parts) => read(parts)
      case Failure(problem) => Failure([problem]))
  }

  // Browsers send all fields, and an empty text when nothing was filled in.
  function FormField<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<T> {
    FormInput(Parameter(InForm, name, true, schema.shape, description), (parts: seq<Forms.Part>) =>
      ReadParameter(InForm, name, Forms.TextOf(parts, name), schema))
  }

  // None when it is absent or empty.
  function OptionalFormField<T>(name: string, schema: S.Schema<T>, description: string := ""): Input<Option<T>> {
    FormInput(Parameter(InForm, name, false, schema.shape, description), (parts: seq<Forms.Part>) =>
      var text := Forms.TextOf(parts, name);
      ReadIfThere(InForm, name, if text == Some("") then None else text, schema))
  }

  const FileShape := S.StringShape(0, None, "binary")

  // A file with its name and type, which are what the client says.
  function FormFile(name: string, description: string := ""): Input<Forms.Part> {
    FormInput(Parameter(InForm, name, true, FileShape, description), (parts: seq<Forms.Part>) =>
      match Forms.FileOf(parts, name)
      case Some(file) => Success(file)
      case None => Failure([WrongParameter(InForm, name, S.Absent)]))
  }

  function OptionalFormFile(name: string, description: string := ""): Input<Option<Forms.Part>> {
    FormInput(Parameter(InForm, name, false, FileShape, description), (parts: seq<Forms.Part>) =>
      Success(Forms.FileOf(parts, name)))
  }

  // All the files with this name: of <input type="file" multiple>.
  function FormFiles(name: string, description: string := ""): Input<seq<Forms.Part>> {
    FormInput(Parameter(InForm, name, false, S.ListShape(FileShape, None), description, true), (parts: seq<Forms.Part>) =>
      Success(Forms.FilesOf(parts, name)))
  }

  // Which form the endpoint gets; a request without one is only asked for one when the endpoint wants it.
  function ReadForm(body: BodyShape, request: Request): Result<seq<Forms.Part>, Problem> {
    if !body.FormBody? then Failure(WrongContentType(FormTypes))
    else
      match Forms.FieldsOf(request)
      case Success(parts) => Success(parts)
      case Failure(NotAForm) => Failure(WrongContentType(FormTypes))
      case Failure(error) => Failure(NotForm(error))
  }

  // ---------------------------------------------------------------- bodies

  // The body as it is, such as a picture. "*/*" and "image/*" take several types; the type is in the request.
  function BodyBytes(contentType: string := "application/octet-stream"): Input<seq<uint8>> {
    Input([], BytesBody(contentType), (call: Call) =>
      if IsOfType(Forms.MediaType(call.request.Header("Content-Type").GetOr("application/octet-stream")), Text.ToLowerAscii(contentType))
      then Success(call.request.body) else Failure([WrongContentType(contentType)]))
  }

  predicate IsOfType(kind: string, wanted: string) {
    kind == wanted || wanted == "*/*"
    || (|wanted| > 2 && wanted[|wanted| - 2..] == "/*" && wanted[..|wanted| - 1] <= kind)
  }

  // "application/json; charset=utf-8" and "application/merge-patch+json" are JSON. A request that does not
  // say what its body is gets the benefit of the doubt. JSON is UTF-8: a body that is something else is refused.
  predicate IsJson(contentType: Option<string>) {
    contentType.None?
    || var parts := Text.Split(contentType.value, ';');
       var kind := Text.Trim(parts[0]);
       && (|| Text.EqualsIgnoreAsciiCase(kind, "application/json")
           || (&& |kind| > 17 && Text.EqualsIgnoreAsciiCase(kind[..12], "application/")
               && Text.EqualsIgnoreAsciiCase(kind[|kind| - 5..], "+json")))
       && forall i | 1 <= i < |parts| :: !IsOtherCharset(Text.Trim(parts[i]))
  }

  // charset=..., other than UTF-8 and its subset ASCII.
  predicate IsOtherCharset(parameter: string) {
    && |parameter| >= 8 && Text.EqualsIgnoreAsciiCase(parameter[..8], "charset=")
    && Text.ToLowerAscii(parameter[8..]) !in ["utf-8", "\"utf-8\"", "utf8", "us-ascii"]
  }

  function ReadBody<T>(request: Request, schema: S.Schema<T>): Result<T, seq<Problem>> {
    if !IsJson(request.Header("Content-Type")) then Failure([WrongContentType("application/json")])
    else
      match request.BodyJson((json: Json.Json) => Success(json))
      case Failure(error) => Failure([Problem.NotJson(error)])
      case Success(json) =>
        match schema.read(json)
        case Success(x) => Success(x)
        case Failure(problems) =>
          Failure(seq(|problems|, i requires 0 <= i < |problems| => WrongBody(problems[i])))
  } by method {
    // The same from the bytes, without making the text or the tree of JSON: see Schema.OfBytes.
    if !IsJson(request.Header("Content-Type")) { return Failure([WrongContentType("application/json")]); }
    match S.OfBytes(schema, request.body) {
      case Success(x) => return Success(x);
      case Failure(NotText(error)) => return Failure([Problem.NotJson(BodyError.NotText(error))]);
      case Failure(NotValue(NotJson(error))) => return Failure([Problem.NotJson(BodyError.NotJson(error))]);
      case Failure(NotValue(Invalid(problems))) =>
        return Failure(seq(|problems|, i requires 0 <= i < |problems| => WrongBody(problems[i])));
    }
  }

  // The body, as JSON.
  function Body<T>(schema: S.Schema<T>): Input<T> {
    Input([], JsonBody(schema.shape), (call: Call) => ReadBody(call.request, schema))
  }

  function ProblemsOf<T>(r: Result<T, seq<Problem>>): seq<Problem> { if r.Failure? then r.error else [] }

  function Map<A, T>(input: Input<A>, make: A -> T): Input<T> {
    Input(input.parameters, input.body, (call: Call) =>
      match input.read(call)
      case Success(a) => Success(make(a))
      case Failure(problems) => Failure(problems),
      input.needsUser)
  }

  // An endpoint that needs nothing from the request.
  function NoInput<T>(value: T): Input<T> {
    Input([], NoBody, _ => Success(value))
  }

  // ---------------------------------------------------------------- endpoints

  // A response that an endpoint can give, for documentation.
  datatype Answer = Answer(status: nat, description: string, body: Option<S.Shape>, contentType: string := "")

  datatype Endpoint<!Action> = Endpoint(
    verb: Method,
    path: string,          // a pattern of Plus.Http.Router: "/notes/{id}"
    input: Input<Action>,
    summary: string,
    group: string,         // endpoints are listed by group in the documentation
    answers: seq<Answer>,
    needsToken: bool,
    tool: string := "",             // the name as a tool of Plus.Mcp; no tool when it is empty
    toolDescription: string := "",
    limit: Option<RateLimit.Limit> := None)
  {
    function Summary(text: string): Endpoint<Action> { this.(summary := text) }

    // Offers the endpoint to language models as well: see Plus.Mcp. The description tells the model when to use it;
    // without one, it is the summary.
    function Tool(name: string, description: string := ""): Endpoint<Action> {
      this.(tool := name, toolDescription := description)
    }

    // Documents a response with a JSON body.
    function Answers<T>(status: nat, schema: S.Schema<T>, description: string := ""): Endpoint<Action> {
      this.(answers := answers + [Answer(status, description, Some(schema.shape))])
    }

    // Documents a response with a body that is not JSON: AnswersWith(200, "text/csv").
    function AnswersWith(status: nat, contentType: string, description: string := ""): Endpoint<Action> {
      this.(answers := answers + [Answer(status, description, None, contentType)])
    }

    // Documents a response without a body, or an error.
    function AnswersOnly(status: nat, description: string := ""): Endpoint<Action> {
      this.(answers := answers + [Answer(status, description, None)])
    }

    // Requests without a bearer token are answered with 401. Whether a token is a good one is for the
    // service to decide: see RestServer.UserService, which does so before anything else of the request is read.
    function NeedsToken(): Endpoint<Action> { this.(needsToken := true) }

    // So many requests for every client, and 429 for the rest: Limited(RateLimit.PerMinute(5)). Every endpoint counts for itself,
    // however its path is spelled, and calls of its tool count too. Who a client is, Api.client says.
    function Limited(limit: RateLimit.Limit): Endpoint<Action> { this.(limit := Some(limit)).AnswersOnly(429) }

    function Name(): string { MethodName(verb) + " " + path }
  }

  function At<Action>(verb: Method, path: string, input: Input<Action>): Endpoint<Action> {
    Endpoint(verb, path, input, "", "", [], input.needsUser)
  }

  // Endpoints that belong together: a name for the documentation and the start of their paths.
  function Group<Action>(name: string, prefix: string, endpoints: seq<Endpoint<Action>>): seq<Endpoint<Action>> {
    seq(|endpoints|, i requires 0 <= i < |endpoints| =>
      endpoints[i].(path := prefix + endpoints[i].path, group := name))
  }

  // `tokenCookie`: the token of a user can also come in this cookie, for web pages; see Plus.Http.Sessions. Browsers send
  // cookies with what pages of other sites do too, so with a token from the cookie, whatever is not a GET has to come
  // from a page of this server or of one of `origins`: else it is answered with 403.
  // `client`: who counts as one for Endpoint.Limited. Behind a proxy of your own: request => RateLimit.ClientBehind(1, request).
  datatype Api<!Action> = Api(
    title: string, version: string, endpoints: seq<Endpoint<Action>>,
    tokenCookie: Option<string> := None, origins: seq<string> := [], client: Request -> string := RateLimit.ClientOf)

  // ---------------------------------------------------------------- from a request to an action

  datatype Decision<Action> =
    // The request is fine: this is what it asks for.
    | Do(action: Action)
    // It is not, or it needs no action.
    | Respond(response: Response)

  // The endpoints as routes; which one a request belongs to is decided by Plus.Http.Router.
  function Routes<Action>(endpoints: seq<Endpoint<Action>>): (routes: seq<Router.Route<()>>)
    ensures |routes| == |endpoints|
  {
    seq(|endpoints|, i requires 0 <= i < |endpoints| =>
      Router.Route(endpoints[i].verb, Router.P(endpoints[i].path), (s: (), _, _) => (s, NotFoundResponse())))
  }

  // Which endpoint a request is for, or the answer when there is none.
  datatype Arrival =
    | Enter(index: nat, parameters: Router.Parameters)
    | Refuse(response: Response)

  function Arrive<Action>(endpoints: seq<Endpoint<Action>>, routes: seq<Router.Route<()>>, request: Request)
    : (arrival: Arrival)
    requires |routes| == |endpoints|
    ensures arrival.Enter? ==> arrival.index < |endpoints|
    ensures arrival.Refuse? ==> arrival.response.status in {400, 404, 405}
  {
    match Router.Resolve(routes, request)
    case NotFound => Refuse(ProblemResponse(404, "There is nothing at this path."))
    case MethodNotAllowed(allowed) =>
      Refuse(ProblemResponse(405, "This path does not take " + MethodName(request.verb) + ".")
             .WithHeader("Allow", Text.Join(MethodNames(allowed), ", ")))
    case BadPath => Refuse(ProblemResponse(400, "The path is not well formed."))
    case Found(index, parameters) => Enter(index, parameters)
  }

  // What a request asks of its endpoint. This reads the whole body: first find out who sends it.
  function ReadAction<Action>(endpoint: Endpoint<Action>, request: Request, parameters: Router.Parameters,
                              user: Option<string> := None): (decision: Decision<Action>)
    ensures decision.Respond? ==> decision.response.status in {400, 401, 415, 422}
  {
    match request.Parameters()
    case Failure(_) => Respond(ProblemResponse(400, "The query is not well formed."))
    case Success(query) =>
      var form := ReadForm(endpoint.input.body, request);
      // Every field of the form would say the same.
      if endpoint.input.body.FormBody? && form.Failure? then Respond(RefusalResponse([form.error]))
      else
        match endpoint.input.read(Call(request, parameters, query, form, user))
        case Success(action) => Do(action)
        case Failure(problems) => Respond(RefusalResponse(problems))
  }

  function ElsewhereResponse(): (r: Response)
    ensures r.status == 403
  {
    ProblemResponse(403, "This request comes from a page of another site.")
  }

  // For a page of another site, a browser asks this server first whether it may send a request (see Middleware.Cors),
  // with one exception: a POST with the type of a form, or without any. Such a request is refused, also when the endpoint
  // needs no token: the server may only be meant for people on this machine or in this network.
  predicate IsUnasked(request: Request, origins: seq<string>) {
    && request.verb == POST && BearerToken(request).None?
    && Forms.MediaType(request.Header("Content-Type").GetOr("")) in
         ["", "text/plain", "application/x-www-form-urlencoded", "multipart/form-data"]
    && Origins.IsFromElsewhere(request, origins)
  }

  const NoToken := "This needs a bearer token."

  // The token of the header or else of the cookie, or why there is none that counts.
  function TokenOf(request: Request, cookie: Option<string>, origins: seq<string>): (r: Result<string, Response>)
    ensures r.Failure? ==> r.error.status in {401, 403}
  {
    match BearerToken(request)
    case Some(token) => Success(token)
    case None =>
      match (if cookie.None? then None else Cookies.CookieValue(request, cookie.value))
      case None => Failure(UnauthorizedResponse(NoToken))
      case Some(token) =>
        if !Origins.IsReading(request.verb) && Origins.IsFromElsewhere(request, origins)
        then Failure(ElsewhereResponse())
        else if token == "" then Failure(UnauthorizedResponse(NoToken))
        else Success(token)
  }

  // Both, for a request whose token, if it needs one, is taken to be good. Pure and total: every request gets an
  // action or a response.
  function Decide<Action>(endpoints: seq<Endpoint<Action>>, routes: seq<Router.Route<()>>, request: Request,
                           cookie: Option<string> := None, origins: seq<string> := [])
    : (decision: Decision<Action>)
    requires |routes| == |endpoints|
    ensures decision.Respond? ==> decision.response.status in {400, 401, 403, 404, 405, 415, 422}
  {
    match Arrive(endpoints, routes, request)
    case Refuse(response) => Respond(response)
    case Enter(index, parameters) =>
      var token := TokenOf(request, cookie, origins);
      if IsUnasked(request, origins) then Respond(ElsewhereResponse())
      else if endpoints[index].needsToken && token.Failure? then Respond(token.error)
      else ReadAction(endpoints[index], request, parameters)
  }

  // The token of "Authorization: Bearer TOKEN".
  function BearerToken(request: Request): Option<string> {
    match request.Header("Authorization")
    case None => None
    case Some(value) =>
      if |value| > 7 && Text.EqualsIgnoreAsciiCase(value[..7], "Bearer ") && Text.Trim(value[7..]) != ""
      then Some(Text.Trim(value[7..])) else None
  }

  // ---------------------------------------------------------------- responses

  function PlaceName(place: Place): string {
    match place
    case InPath => "path"
    case InQuery => "query"
    case InHeader => "header"
    case InCookie => "cookie"
    case InForm => "form"
  }

  // A problem as {"in": "query", "name": "limit", "message": "must be at most 100"}; for the body, "pointer"
  // says where (RFC 6901).
  function ProblemJson(problem: Problem): Json.Json {
    match problem
    case WrongParameter(place, name, fault) =>
      // Without a name: a rule about several parameters.
      Json.Object([("in", Json.String(PlaceName(place)))] + (if name == "" then [] else [("name", Json.String(name))])
                  + [("message", Json.String(S.DescribeFault(fault)))])
    case WrongBody(problem) =>
      Json.Object([("in", Json.String("body")), ("pointer", Json.String(S.Pointer(problem.path))),
                   ("message", Json.String(S.DescribeFault(problem.fault)))])
    case NotJson(reason) =>
      Json.Object([("in", Json.String("body")), ("message", Json.String(DescribeBodyError(reason)))])
    case NotForm(error) =>
      Json.Object([("in", Json.String("body")), ("message", Json.String(match error
        case TooManyFields => "must have at most " + Format.Nat(Forms.MostFields) + " fields"
        case _ => "is not a well made form"))])
    case NoUser => Json.Object([("in", Json.String("header")), ("message", Json.String("must say who you are"))])
    case WrongContentType(wanted) =>
      Json.Object([("in", Json.String("header")), ("name", Json.String("Content-Type")),
                   ("message", Json.String("must be " + wanted))])
  }

  function ReasonPhraseOf(status: nat): string {
    match status
    case 200 => "OK"
    case 201 => "Created"
    case 202 => "Accepted"
    case 204 => "No Content"
    case 303 => "See Other"
    case 304 => "Not Modified"
    case 400 => "Bad Request"
    case 401 => "Unauthorized"
    case 403 => "Forbidden"
    case 404 => "Not Found"
    case 405 => "Method Not Allowed"
    case 409 => "Conflict"
    case 412 => "Precondition Failed"
    case 415 => "Unsupported Media Type"
    case 422 => "Unprocessable Content"
    case 429 => "Too Many Requests"
    case 500 => "Internal Server Error"
    case 503 => "Service Unavailable"
    case _ => "Status " + Format.Nat(status)
  }

  function ProblemWith(status: nat, detail: string, more: seq<(string, Json.Json)>): (r: Response)
    ensures r.status == status
  {
    var json := Json.Object([("title", Json.String(ReasonPhraseOf(status))), ("status", Json.OfInt(status)),
                             ("detail", Json.String(detail))] + more);
    JsonResponse(status, json).WithHeader("Content-Type", "application/problem+json")
  }

  // An error, as problem details (RFC 9457): ProblemResponse(409, "The name is taken.").
  function ProblemResponse(status: nat, detail: string): (r: Response)
    ensures r.status == status
  {
    ProblemWith(status, detail, [])
  }

  function UnauthorizedResponse(detail: string): (r: Response)
    ensures r.status == 401
  {
    ProblemResponse(401, detail).WithHeader("WWW-Authenticate", "Bearer")
  }

  // A request can have as many problems as its body has bytes. The answer has only the first of them.
  const MostProblems := 100

  // The status for these problems, from the i-th on: 401 when nobody is logged in, 415 or 400 when the body cannot be read
  // at all, else 422.
  function {:tailrecursion} StatusOf(problems: seq<Problem>, i: nat, status: nat): (r: nat)
    requires i <= |problems| && status in {400, 422}
    ensures r in {400, 401, 415, 422}
    decreases |problems| - i
  {
    if i == |problems| then status
    else if problems[i].NoUser? then 401
    else if problems[i].WrongContentType? then 415
    else StatusOf(problems, i + 1, if problems[i].NotJson? || problems[i].NotForm? then 400 else status)
  }

  // What is wrong with a request: all of it, up to MostProblems.
  function RefusalResponse(problems: seq<Problem>): (r: Response)
    ensures r.status in {400, 401, 415, 422}
  {
    var shown := if |problems| <= MostProblems then problems else problems[..MostProblems];
    var more := if |problems| <= MostProblems then ""
                else " These are the first " + Format.Nat(MostProblems) + " of " + Format.Nat(|problems|) + " problems.";
    ProblemWith(StatusOf(problems, 0, 422), "The request does not have what this endpoint takes." + more,
                [("errors", Json.Array(seq(|shown|, i requires 0 <= i < |shown| => ProblemJson(shown[i]))))])
  }

  // A value as JSON: Reply(200, NoteSchema(), note).
  function Reply<T>(status: nat, schema: S.Schema<T>, value: T): (r: Response)
    ensures r.status == status
  {
    JsonResponse(status, schema.write(value))
  }

  // 201, with the path where the new thing is. What cannot stand in a URL is escaped.
  function Created<T>(location: string, schema: S.Schema<T>, value: T): (r: Response)
    ensures r.status == 201
  {
    Reply(201, schema, value).WithHeader("Location", Url.EscapeForeign(location))
  }

  function NoContent(): (r: Response)
    ensures r.status == 204
  {
    EmptyResponse(204)
  }

  // ---------------------------------------------------------------- mistakes in a table of endpoints

  datatype Mistake =
    // The input reads a path parameter that the path does not have. It would always be refused.
    | NotInPath(endpoint: string, name: string)
    // The path has a parameter that the input does not read.
    | NotRead(endpoint: string, name: string)
    // Two of its inputs read the parameter with this name, for example Query next to QueryOf.
    | ReadTwice(endpoint: string, name: string)
    // An earlier endpoint takes all the requests of this one.
    | Unreachable(endpoint: string, earlier: string)
    // The path does not start with '/'.
    | NotAPath(endpoint: string)
    // The inputs read the body in different ways, for example as JSON and as a form.
    | TwoBodies(endpoint: string)
    // Two different objects have this name, so the documentation would be wrong about one of them.
    | SameName(object_: string)
    // OpenAPI allows letters, digits, '.', '-' and '_' in the name of an object, and nothing else.
    | WrongName(object_: string)
    // Two paths differ only in the names of their parameters. For OpenAPI they are one path, which has one set of names.
    | OtherNames(endpoint: string, earlier: string)
    // The schema of this parameter is for a list or an object, which is never what a text says. For several values: QueryList.
    | NotAsText(endpoint: string, name: string)
    // The input asks for the user (Me), and the server does not know users by name: see RestServer.NewWithUsers.
    | NoNames(endpoint: string)

  function PathNames(pattern: Router.Pattern): seq<string> {
    if |pattern| == 0 then []
    else (if pattern[0].Parameter? then [pattern[0].name] else []) + PathNames(pattern[1..])
  }

  function NamesIn(place: Place, parameters: seq<Parameter>): seq<string> {
    if |parameters| == 0 then []
    else (if parameters[0].place == place then [parameters[0].name] else []) + NamesIn(place, parameters[1..])
  }

  // Names in `these` and not in `those`.
  function Without(these: seq<string>, those: seq<string>): seq<string> {
    if |these| == 0 then []
    else (if these[0] in those then [] else [these[0]]) + Without(these[1..], those)
  }

  // Those that are there more than once.
  function Repeated(names: seq<string>): seq<string> {
    if |names| == 0 then [] else (if names[0] in names[1..] then [names[0]] else []) + Repeated(names[1..])
  }

  function Twice(endpoint: string, input: seq<Parameter>, body: BodyShape): seq<Mistake> {
    var names := Repeated(NamesIn(InPath, input)) + Repeated(NamesIn(InQuery, input)) + Repeated(NamesIn(InHeader, input)) + Repeated(NamesIn(InCookie, input))
                 + match body case FormBody(fields) => Repeated(NamesIn(InForm, fields)) case _ => [];
    seq(|names|, i requires 0 <= i < |names| => ReadTwice(endpoint, names[i]))
  }

  function NotTexts(endpoint: string, parameters: seq<Parameter>): seq<Mistake> {
    if |parameters| == 0 then []
    else
      var shape := if parameters[0].isMany && parameters[0].shape.ListShape? then parameters[0].shape.item else parameters[0].shape;
      (if Plain.IsSimple(shape) then [] else [NotAsText(endpoint, parameters[0].name)]) + NotTexts(endpoint, parameters[1..])
  }

  // Whether every path that matches `narrow` also matches `wide`. Can be false where it is so only
  // because a name is repeated.
  predicate Covers(wide: Router.Pattern, narrow: Router.Pattern) {
    |wide| == |narrow| && forall i | 0 <= i < |wide| ::
      if wide[i].Parameter? then forall j | 0 <= j < i :: wide[j] != wide[i] else wide[i] == narrow[i]
  }

  function EndpointMistakes<Action>(endpoints: seq<Endpoint<Action>>, i: nat): seq<Mistake>
    requires i < |endpoints|
  {
    var endpoint := endpoints[i];
    var pattern := Router.P(endpoint.path);
    var inPath, read := PathNames(pattern), NamesIn(InPath, endpoint.input.parameters);
    var notInPath, notRead := Without(read, inPath), Without(inPath, read);
    seq(|notInPath|, k requires 0 <= k < |notInPath| => NotInPath(endpoint.Name(), notInPath[k]))
    + seq(|notRead|, k requires 0 <= k < |notRead| => NotRead(endpoint.Name(), notRead[k]))
    + (if endpoint.path == "" || endpoint.path[0] != '/' then [NotAPath(endpoint.Name())] else [])
    + NotTexts(endpoint.Name(), endpoint.input.parameters)
    + Twice(endpoint.Name(), endpoint.input.parameters, endpoint.input.body)
    + (if endpoint.input.body.MixedBodies? then [TwoBodies(endpoint.Name())] else [])
    + Earlier(endpoints, i, 0)
    + Alike(endpoints, i, 0)
  }

  // The same places for parameters, and the same texts between them.
  predicate SamePlaces(a: Router.Pattern, b: Router.Pattern) {
    |a| == |b| && forall i | 0 <= i < |a| :: a[i] == b[i] || (a[i].Parameter? && b[i].Parameter?)
  }

  function Alike<Action>(endpoints: seq<Endpoint<Action>>, i: nat, j: nat): seq<Mistake>
    requires j <= i < |endpoints|
    decreases i - j
  {
    if j == i then []
    else
      var here, there := Router.P(endpoints[i].path), Router.P(endpoints[j].path);
      if here != there && SamePlaces(here, there) then [OtherNames(endpoints[i].Name(), endpoints[j].Name())]
      else Alike(endpoints, i, j + 1)
  }

  function Earlier<Action>(endpoints: seq<Endpoint<Action>>, i: nat, j: nat): seq<Mistake>
    requires j <= i < |endpoints|
    decreases i - j
  {
    if j == i then []
    else if endpoints[j].verb == endpoints[i].verb && Covers(Router.P(endpoints[j].path), Router.P(endpoints[i].path))
    then [Unreachable(endpoints[i].Name(), endpoints[j].Name())]
    else Earlier(endpoints, i, j + 1)
  }

  // What is certainly wrong with an API. RestServer.New refuses it.
  function Mistakes<Action>(api: Api<Action>): seq<Mistake> {
    MistakesFrom(api.endpoints, 0) + EndpointNames(api.endpoints, 0, Objects(map[], [])).mistakes
  }

  function UsesOfMe<Action>(endpoints: seq<Endpoint<Action>>, i: nat): seq<Mistake>
    requires i <= |endpoints|
    decreases |endpoints| - i
  {
    if i == |endpoints| then []
    else (if endpoints[i].input.needsUser then [NoNames(endpoints[i].Name())] else []) + UsesOfMe(endpoints, i + 1)
  }

  function MistakesFrom<Action>(endpoints: seq<Endpoint<Action>>, i: nat): seq<Mistake>
    requires i <= |endpoints|
    decreases |endpoints| - i
  {
    if i == |endpoints| then [] else EndpointMistakes(endpoints, i) + MistakesFrom(endpoints, i + 1)
  }

  // The named objects seen so far, and the names that two of them share.
  datatype Objects = Objects(known: map<string, S.Shape>, mistakes: seq<Mistake>)

  predicate IsObjectName(name: string) {
    name != "" && forall c <- name :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in ".-_"
  }

  // With one more object.
  function Met(shape: S.Shape, name: string, done: Objects): Objects {
    Objects(done.known[name := shape], done.mistakes + if IsObjectName(name) then [] else [WrongName(name)])
  }

  function NamesOf(shape: S.Shape, done: Objects): Objects
    decreases shape, 1
  {
    match shape
    case ListShape(item, _) => NamesOf(item, done)
    case OptionShape(inner) => NamesOf(inner, done)
    case ObjectShape(name, properties) =>
      if name !in done.known then PropertyNames(shape, 0, Met(shape, name, done))
      else if done.known[name] == shape || SameName(name) in done.mistakes then done
      else done.(mistakes := done.mistakes + [SameName(name)])
    case UnionShape(name, _, _) =>
      if name !in done.known then CaseNames(shape, 0, 0, Met(shape, name, done))
      else if done.known[name] == shape || SameName(name) in done.mistakes then done
      else done.(mistakes := done.mistakes + [SameName(name)])
    case _ => done
  }

  // From the j-th property of the i-th case on.
  function CaseNames(shape: S.Shape, i: nat, j: nat, done: Objects): Objects
    requires shape.UnionShape? && i <= |shape.cases| && (i < |shape.cases| ==> j <= |shape.cases[i].properties|)
    decreases shape, 0, |shape.cases| - i, if i < |shape.cases| then |shape.cases[i].properties| - j else 0
  {
    if i == |shape.cases| then done
    else if j == |shape.cases[i].properties| then CaseNames(shape, i + 1, 0, done)
    else CaseNames(shape, i, j + 1, NamesOf(shape.cases[i].properties[j].shape, done))
  }

  function PropertyNames(shape: S.Shape, i: nat, done: Objects): Objects
    requires shape.ObjectShape? && i <= |shape.properties|
    decreases shape, 0, |shape.properties| - i
  {
    if i == |shape.properties| then done
    else PropertyNames(shape, i + 1, NamesOf(shape.properties[i].shape, done))
  }

  function AnswerNames(answers: seq<Answer>, i: nat, done: Objects): Objects
    requires i <= |answers|
    decreases |answers| - i
  {
    if i == |answers| then done
    else
      AnswerNames(answers, i + 1, match answers[i].body case None => done case Some(shape) => NamesOf(shape, done))
  }

  function EndpointNames<Action>(endpoints: seq<Endpoint<Action>>, i: nat, done: Objects): Objects
    requires i <= |endpoints|
    decreases |endpoints| - i
  {
    if i == |endpoints| then done
    else
      var withBody := match endpoints[i].input.body case JsonBody(shape) => NamesOf(shape, done) case _ => done;
      EndpointNames(endpoints, i + 1, AnswerNames(endpoints[i].answers, 0, withBody))
  }

  function DescribeMistake(mistake: Mistake): string {
    match mistake
    case NotInPath(endpoint, name) => endpoint + ": reads {" + name + "}, which its path does not have"
    case NotRead(endpoint, name) => endpoint + ": does not read {" + name + "} of its path"
    case ReadTwice(endpoint, name) => endpoint + ": two of its inputs read the parameter " + name
    case Unreachable(endpoint, earlier) => endpoint + ": never used, since " + earlier + " comes first"
    case NotAPath(endpoint) => endpoint + ": the path must start with '/'"
    case TwoBodies(endpoint) => endpoint + ": its inputs do not agree on what the body is"
    case NotAsText(endpoint, name) => endpoint + ": the parameter " + name + " cannot be a list or an object; for several values, use QueryList"
    case NoNames(endpoint) => endpoint + ": asks who the user is, and the server has no names of users"
    case SameName(name) => "two different objects are called " + name
    case WrongName(name) => "the object name \"" + name + "\" can have only letters, digits, '.', '-' and '_'"
    case OtherNames(endpoint, earlier) => endpoint + ": its path has other parameter names than that of " + earlier
  }

  // ---------------------------------------------------------------- lemmas

  // An action comes from an endpoint of the table that has the method and the path of the request (a HEAD
  // request can go to a GET endpoint), and it is what its input read. So a rule of an input or of a schema
  // holds for every action that arrives.
  lemma DoIsRead<Action>(endpoints: seq<Endpoint<Action>>, request: Request, cookie: Option<string>, origins: seq<string>)
    requires Decide(endpoints, Routes(endpoints), request, cookie, origins).Do?
    ensures exists i, call: Call ::
              && 0 <= i < |endpoints| && call.request == request
              && (endpoints[i].verb == request.verb || (endpoints[i].verb == GET && request.verb == HEAD))
              && endpoints[i].input.read(call) == Success(Decide(endpoints, Routes(endpoints), request, cookie, origins).action)
              && (endpoints[i].needsToken ==> TokenOf(request, cookie, origins).Success?)
  {
    var routes := Routes(endpoints);
    var found := Router.Resolve(routes, request);
    Router.ResolveFound(routes, request);
    var body := endpoints[found.index].input.body;
    var call := Call(request, found.parameters, request.Parameters().value, ReadForm(body, request));
    assert endpoints[found.index].input.read(call) == Success(Decide(endpoints, routes, request, cookie, origins).action);
  }

  // A body that was read follows the rules of its schema.
  lemma BodyHolds<T(!new)>(schema: S.Schema<T>, call: Call)
    requires S.Correct(schema)
    ensures Body(schema).read(call).Success? ==> schema.holds(Body(schema).read(call).value)
  {}

  // What a QueryOr reads follows any rule that its schema checks and the value for "absent" follows.
  lemma QueryOrHolds<T(!new)>(
    name: string, schema: S.Schema<T>, absent: T, description: string, call: Call, rule: T -> bool)
    requires rule(absent) && forall json: Json.Json :: schema.read(json).Success? ==> rule(schema.read(json).value)
    ensures var r := QueryOr(name, schema, absent, description).read(call); r.Success? ==> rule(r.value)
  {}

  // What reaches the function of a To is what each input reads. MapReads is for one input, and the others for two and more with And. With them, rules of the parts become rules of the action.
  lemma MapReads<A, T>(a: Input<A>, make: A -> T, call: Call)
    ensures var r := a.To(make).read(call); r.Success? ==> a.read(call).Success? && r.value == make(a.read(call).value)
  {}

  lemma TwoRead<A, B, T>(a: Input<A>, b: Input<B>, make: (A, B) -> T, call: Call)
    ensures var r := a.And(b).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value)
  {}

  lemma ThreeRead<A, B, C, T>(a: Input<A>, b: Input<B>, c: Input<C>, make: (A, B, C) -> T, call: Call)
    ensures var r := a.And(b).And(c).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success? && c.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value, c.read(call).value)
  {}

  lemma FourRead<A, B, C, D, T>(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, make: (A, B, C, D) -> T, call: Call)
    ensures var r := a.And(b).And(c).And(d).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success? && c.read(call).Success? && d.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value, c.read(call).value, d.read(call).value)
  {}

  lemma FiveRead<A, B, C, D, E, T>(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>,
      make: (A, B, C, D, E) -> T, call: Call)
    ensures var r := a.And(b).And(c).And(d).And(e).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success? && c.read(call).Success? && d.read(call).Success? && e.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value, c.read(call).value, d.read(call).value, e.read(call).value)
  {}

  lemma SixRead<A, B, C, D, E, F, T>(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>, f: Input<F>,
      make: (A, B, C, D, E, F) -> T, call: Call)
    ensures var r := a.And(b).And(c).And(d).And(e).And(f).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success? && c.read(call).Success? && d.read(call).Success? && e.read(call).Success? && f.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value, c.read(call).value, d.read(call).value, e.read(call).value, f.read(call).value)
  {}

  lemma SevenRead<A, B, C, D, E, F, G, T>(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>, f: Input<F>, g: Input<G>,
      make: (A, B, C, D, E, F, G) -> T, call: Call)
    ensures var r := a.And(b).And(c).And(d).And(e).And(f).And(g).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success? && c.read(call).Success? && d.read(call).Success? && e.read(call).Success? && f.read(call).Success? && g.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value, c.read(call).value, d.read(call).value, e.read(call).value, f.read(call).value, g.read(call).value)
  {}

  lemma EightRead<A, B, C, D, E, F, G, H, T>(a: Input<A>, b: Input<B>, c: Input<C>, d: Input<D>, e: Input<E>, f: Input<F>, g: Input<G>, h: Input<H>,
      make: (A, B, C, D, E, F, G, H) -> T, call: Call)
    ensures var r := a.And(b).And(c).And(d).And(e).And(f).And(g).And(h).To(make).read(call);
      r.Success? ==>
        a.read(call).Success? && b.read(call).Success? && c.read(call).Success? && d.read(call).Success? && e.read(call).Success? && f.read(call).Success? && g.read(call).Success? && h.read(call).Success?
        && r.value == make(a.read(call).value, b.read(call).value, c.read(call).value, d.read(call).value, e.read(call).value, f.read(call).value, g.read(call).value, h.read(call).value)
  {}

  // A request that does not become an action is answered with one of these.
  lemma RefusalStatuses<Action>(endpoints: seq<Endpoint<Action>>, request: Request, cookie: Option<string>, origins: seq<string>)
    requires Decide(endpoints, Routes(endpoints), request, cookie, origins).Respond?
    ensures Decide(endpoints, Routes(endpoints), request, cookie, origins).response.status in {400, 401, 403, 404, 405, 415, 422}
  {}

  // Unreachable is not a guess: whatever matches the later pattern matches the earlier one.
  lemma CoversMatches(wide: Router.Pattern, narrow: Router.Pattern, segments: seq<string>)
    requires Covers(wide, narrow) && Router.Match(narrow, segments).Some?
    ensures Router.Match(wide, segments).Some?
  {
    MatchesByPlace(narrow, segments);
    MatchCovering(wide, segments);
  }

  lemma MatchesByPlace(pattern: Router.Pattern, segments: seq<string>)
    requires Router.Match(pattern, segments).Some?
    ensures forall i | 0 <= i < |pattern| && pattern[i].Literal? :: pattern[i].text == segments[i]
  {
    if |pattern| > 0 {
      MatchesByPlace(pattern[1..], segments[1..]);
      forall i | 0 <= i < |pattern| && pattern[i].Literal? ensures pattern[i].text == segments[i] {
        if i > 0 { assert pattern[1..][i - 1] == pattern[i]; }
      }
    }
  }

  lemma MatchCovering(pattern: Router.Pattern, segments: seq<string>)
    requires |pattern| == |segments|
    requires forall i | 0 <= i < |pattern| && pattern[i].Literal? :: pattern[i].text == segments[i]
    requires forall i, j | 0 <= j < i < |pattern| && pattern[i].Parameter? :: pattern[j] != pattern[i]
    ensures Router.Match(pattern, segments).Some?
    ensures forall name <- Router.Match(pattern, segments).value :: Router.Parameter(name) in pattern
  {
    if |pattern| > 0 {
      MatchCovering(pattern[1..], segments[1..]);
    }
  }
}
