// Plus.Commands: the arguments of a command-line program as a value of your own datatype. The schema of the datatype is the whole
// description: what can be asked for, what is wrong with an argument, and the text that explains it. Pure and verified.
//
//   datatype {:json} Command =
//     | {:about "add a task"} Add({:between 1, 200} title: string, {:time} due: Option<int>)
//     | {:name "done"} {:about "say that a task is done"} Finish(id: nat)
//
//   tasks add "Buy milk" --due 2026-02-01        Read(CommandSchema(), arguments) == Success(Add("Buy milk", Some(1769904000000)))
//
// Each constructor is a command. A field that has to be there is given by its place, all others by name: --due. A list by place takes
// all that is left, and one by name can be there several times. A bool with {:default false} takes no value: --quiet. The fields of
// a datatype inside of a command count as fields of the command. After "--" everything counts by its place.
// A datatype with one constructor is a program without commands.
module Plus.Commands {
  import opened Std.Wrappers
  import opened Values = Json
  import S = Schema
  import Format
  import Plain
  import Text

  datatype Error =
    // The only argument is `--help`: write the usage.
    | Help
    // There are no arguments, and these are the commands.
    | NoCommand(known: seq<string>)
    | UnknownCommand(name: string, known: seq<string>)
    | UnknownOption(name: string)
    | NoValue(option: string)
    | Repeated(option: string)
    | TooMany(argument: string)
    | Wrong(problems: seq<S.Problem>)

  function Describe(error: Error): string {
    match error
    case Help => "--help asks for the usage"
    case NoCommand(known) => "say what to do: " + Text.Join(known, ", ")
    case UnknownCommand(name, known) => "there is no command " + name + ", only: " + Text.Join(known, ", ")
    case UnknownOption(name) => "there is no option --" + name
    case NoValue(option) => "--" + option + " needs a value"
    case Repeated(option) => "--" + option + " is there twice"
    case TooMany(argument) => "nothing takes the argument " + argument
    case Wrong(problems) => S.DescribeReadError(S.Invalid(problems))
  }

  // ---------------------------------------------------------------- what there is

  // dueBefore as due-before.
  function OptionName(name: string): string {
    if |name| == 0 then ""
    else (if 'A' <= name[0] <= 'Z' then ['-', Text.ToLowerAsciiChar(name[0])] else [name[0]]) + OptionName(name[1..])
  }

  // A field that can be given, and where it is in the value: ["task", "title"].
  datatype Slot = Slot(path: seq<string>, property: S.Property)
  {
    function Name(): string { OptionName(property.name) }
    predicate ByPlace() { property.required }
    predicate IsList() { Inner(property.shape).ListShape? }
    // It is there or not.
    predicate IsFlag() { property.shape.BoolShape? && property.absent == Some(Bool(false)) }
  }

  function Inner(shape: S.Shape): S.Shape { if shape.OptionShape? then shape.inner else shape }

  // Its fields are given one by one.
  predicate IsInside(property: S.Property) { property.required && property.shape.ObjectShape? }

  function Slots(properties: seq<S.Property>, path: seq<string>): seq<Slot>
    decreases properties
  {
    if |properties| == 0 then []
    else
      var p := properties[0];
      (if IsInside(p) then Slots(p.shape.properties, path + [p.name]) else [Slot(path + [p.name], p)]) + Slots(properties[1..], path)
  }

  function Where(slots: seq<Slot>, byPlace: bool): seq<Slot> {
    if |slots| == 0 then [] else (if slots[0].ByPlace() == byPlace then [slots[0]] else []) + Where(slots[1..], byPlace)
  }

  function Named(slots: seq<Slot>, name: string): Option<Slot> {
    if |slots| == 0 then None else if slots[0].Name() == name then Some(slots[0]) else Named(slots[1..], name)
  }

  // ---------------------------------------------------------------- reading

  type Given = seq<(seq<string>, string)>

  function TextsAt(given: Given, path: seq<string>): seq<string> {
    if |given| == 0 then [] else (if given[0].0 == path then [given[0].1] else []) + TextsAt(given[1..], path)
  }

  // Which argument belongs to which field. `places` are those that are still to come.
  function {:tailrecursion} Sorted(arguments: seq<string>, i: nat, options: seq<Slot>, places: seq<Slot>, onlyPlaces: bool, done: Given)
    : Result<Given, Error>
    requires i <= |arguments|
    decreases |arguments| - i
  {
    if i == |arguments| then Success(done)
    else
      var argument := arguments[i];
      if argument == "--" && !onlyPlaces then Sorted(arguments, i + 1, options, places, true, done)
      else if "--" <= argument && !onlyPlaces then
        var equals := Text.IndexOf(argument, '=');
        var end := if equals.Some? && 2 <= equals.value <= |argument| then equals.value else |argument|;
        var name := argument[2..end];
        match Named(options, name)
        case None => Failure(UnknownOption(name))
        case Some(slot) =>
          if !slot.IsList() && TextsAt(done, slot.path) != [] then Failure(Repeated(name))
          else if end < |argument| then
            Sorted(arguments, i + 1, options, places, onlyPlaces, done + [(slot.path, argument[end + 1..])])
          else if slot.IsFlag() then Sorted(arguments, i + 1, options, places, onlyPlaces, done + [(slot.path, "true")])
          else if i + 1 == |arguments| then Failure(NoValue(name))
          else Sorted(arguments, i + 2, options, places, onlyPlaces, done + [(slot.path, arguments[i + 1])])
      else if |places| == 0 then Failure(TooMany(argument))
      else
        Sorted(arguments, i + 1, options, if places[0].IsList() then places else places[1..], onlyPlaces, done + [(places[0].path, argument)])
  }

  function JsonOf(shape: S.Shape, text: string): Json {
    if Inner(shape).BoolShape? && text == "yes" then Bool(true)
    else if Inner(shape).BoolShape? && text == "no" then Bool(false)
    else Plain.JsonOf(shape, text)
  }

  // The fields as JSON. What was not given is left out, and the schema says whether it can be.
  function FieldsOf(properties: seq<S.Property>, path: seq<string>, given: Given): seq<(string, Json)>
    decreases properties
  {
    if |properties| == 0 then []
    else
      var p := properties[0];
      var texts := TextsAt(given, path + [p.name]);
      var shape := Inner(p.shape);
      (if IsInside(p) then [(p.name, Json.Object(FieldsOf(p.shape.properties, path + [p.name], given)))]
       else if shape.ListShape? && (texts != [] || p.required) then
         [(p.name, Array(seq(|texts|, i requires 0 <= i < |texts| => JsonOf(shape.item, texts[i]))))]
       else if texts != [] then [(p.name, JsonOf(p.shape, texts[0]))]
       else [])
      + FieldsOf(properties[1..], path, given)
  }

  function Find(properties: seq<S.Property>, name: string): Option<S.Property> {
    if |properties| == 0 then None else if properties[0].name == name then Some(properties[0]) else Find(properties[1..], name)
  }

  // The user knows nothing of the datatypes inside: task.title is title. And dueBefore is due-before.
  function Outside(properties: seq<S.Property>, path: seq<Step>): seq<Step>
    decreases path
  {
    if |path| == 0 || !path[0].Key? then path
    else
      match Find(properties, path[0].name)
      case Some(p) => if IsInside(p) && |path| > 1 then Outside(p.shape.properties, path[1..]) else [Key(OptionName(path[0].name))] + path[1..]
      case None => path
  }

  function ReadFields(properties: seq<S.Property>, arguments: seq<string>): Result<seq<(string, Json)>, Error> {
    var slots := Slots(properties, []);
    match Sorted(arguments, 0, Where(slots, false), Where(slots, true), false, [])
    case Failure(error) => Failure(error)
    case Success(given) => Success(FieldsOf(properties, [], given))
  }

  function Checked<T>(schema: S.Schema<T>, properties: seq<S.Property>, json: Json): Result<T, Error> {
    match schema.read(json)
    case Success(x) => Success(x)
    case Failure(problems) =>
      Failure(Wrong(seq(|problems|, i requires 0 <= i < |problems| => problems[i].(path := Outside(properties, problems[i].path)))))
  }

  function CaseNames(cases: seq<S.CaseShape>): seq<string> { seq(|cases|, i requires 0 <= i < |cases| => cases[i].name) }

  function CaseNamed(cases: seq<S.CaseShape>, name: string): Option<S.CaseShape> {
    if |cases| == 0 then None else if cases[0].name == name then Some(cases[0]) else CaseNamed(cases[1..], name)
  }

  // For the schema of a datatype, with one constructor or several.
  function Read<T>(schema: S.Schema<T>, arguments: seq<string>): Result<T, Error>
    requires schema.shape.ObjectShape? || schema.shape.UnionShape?
  {
    if arguments == ["--help"] then Failure(Help) else
    match schema.shape
    case ObjectShape(_, properties) =>
      (match ReadFields(properties, arguments)
       case Failure(error) => Failure(error)
       case Success(fields) => Checked(schema, properties, Json.Object(fields)))
    case UnionShape(_, tag, cases) =>
      if |arguments| == 0 then Failure(NoCommand(CaseNames(cases)))
      else
        match CaseNamed(cases, arguments[0])
        case None => Failure(UnknownCommand(arguments[0], CaseNames(cases)))
        case Some(one) =>
          match ReadFields(one.properties, arguments[1..])
          case Failure(error) => Failure(error)
          case Success(fields) => Checked(schema, one.properties, Json.Object([(tag, String(one.name))] + fields))
  }

  // ---------------------------------------------------------------- the text that explains it

  // What to put there: TEXT, NUMBER, TIME, low|normal|high.
  function ValueText(shape: S.Shape): string {
    match shape
    case BoolShape => "true|false"
    case IntShape(_, _) => "NUMBER"
    case DecimalShape(_) => "NUMBER"
    case StringShape(_, _, format) => if format == "date-time" then "TIME" else "TEXT"
    case ChoiceShape(names) => Text.Join(names, "|")
    case OptionShape(inner) => ValueText(inner)
    case ListShape(item, _) => ValueText(item)
    case _ => "JSON"
  }

  function SlotText(slot: Slot): string {
    if slot.ByPlace() then
      (if Inner(slot.property.shape).ChoiceShape? then ValueText(slot.property.shape) else Text.ToUpperAscii(slot.Name()))
      + if slot.IsList() then " ..." else ""
    else if slot.IsFlag() then "[--" + slot.Name() + "]"
    else "[--" + slot.Name() + " " + ValueText(slot.property.shape) + "]" + if slot.IsList() then " ..." else ""
  }

  function SlotTexts(slots: seq<Slot>): string {
    if |slots| == 0 then "" else " " + SlotText(slots[0]) + SlotTexts(slots[1..])
  }

  // Where the explanations start.
  const Column := 36

  // `text`, and what it means behind it, or below it when it is long.
  function Explained(text: string, about: string): string {
    if about == "" then text + "\n"
    else if |text| + 2 <= Column then Text.PadEnd(text, Column) + about + "\n"
    else text + "\n" + Text.Repeat(' ', Column) + about + "\n"
  }

  function SlotLines(slots: seq<Slot>): string {
    if |slots| == 0 then ""
    else
      (if slots[0].property.description == "" then ""
       else Explained("      " + (if slots[0].ByPlace() then Text.ToUpperAscii(slots[0].Name()) else "--" + slots[0].Name()), slots[0].property.description))
      + SlotLines(slots[1..])
  }

  function FieldsText(start: string, about: string, properties: seq<S.Property>): string {
    var slots := Slots(properties, []);
    Explained(start + SlotTexts(Where(slots, true)) + SlotTexts(Where(slots, false)), about) + SlotLines(slots)
  }

  function CasesText(cases: seq<S.CaseShape>): string {
    if |cases| == 0 then ""
    else FieldsText("  " + cases[0].name, cases[0].description, cases[0].properties) + CasesText(cases[1..])
  }

  function Usage<T>(program: string, schema: S.Schema<T>): string
    requires schema.shape.ObjectShape? || schema.shape.UnionShape?
  {
    match schema.shape
    case ObjectShape(_, properties) => FieldsText("usage: " + program, "", properties)
    case UnionShape(_, _, cases) => "usage: " + program + " COMMAND ...\n" + CasesText(cases)
  }

  // ---------------------------------------------------------------- lemmas

  // What the program gets follows the rules of its datatype.
  lemma ReadHolds<T(!new)>(schema: S.Schema<T>, arguments: seq<string>)
    requires (schema.shape.ObjectShape? || schema.shape.UnionShape?) && S.Correct(schema)
    ensures Read(schema, arguments).Success? ==> schema.holds(Read(schema, arguments).value)
  {}
}
