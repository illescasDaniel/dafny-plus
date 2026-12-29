// Plus.Commands: the arguments of a command-line program as a value of your own datatype. The schema of the datatype is the whole
// description: what can be asked for, what is wrong with an argument, and the text that explains it. Pure and verified.
//
//   datatype {:json} Command =
//     | {:about "add a task"}
//       Add(
//         {:between 1, 200}
//         title: string,
//
//         {:time}
//         due: Option<int>)
//     | {:name "done"}
//       {:about "say that a task is done"}
//       Finish(id: nat)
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
    // `--help` or `-h`, for all or for one command: write the usage.
    | Help(command: Option<string>)
    // There are no arguments, and these are the commands.
    | NoCommand(known: seq<string>)
    | UnknownCommand(name: string, known: seq<string>)
    | UnknownOption(name: string)
    | NoValue(option: string)
    | Repeated(option: string)
    | TooMany(argument: string)
    | Wrong(problems: seq<S.Problem>)
    // The datatype cannot be a command line: whatever the arguments are, this is the answer.
    | Unusable(reason: string)

  function Describe(error: Error): string {
    match error
    case Help(_) => "--help asks for the usage"
    case NoCommand(known) => "say what to do: " + Text.Join(known, ", ")
    case UnknownCommand(name, known) => "there is no command " + Shown(name) + ", only: " + Text.Join(known, ", ")
    case UnknownOption(name) => "there is no option --" + Shown(name)
    case NoValue(option) => "--" + option + " needs a value"
    case Repeated(option) => "--" + option + " is there twice"
    case TooMany(argument) => "nothing takes the argument " + Shown(argument)
    case Wrong(problems) => S.DescribeReadError(S.Invalid(problems))
    case Unusable(reason) => "a mistake in the datatype of the arguments: " + reason
  }

  // An argument can have anything in it, and be of any length.
  function Shown(argument: string): string {
    if |argument| > 100 then Text.Printable(argument[..100]) + "..." else Text.Printable(argument)
  }

  // ---------------------------------------------------------------- what there is

  // dueBefore as due-before, and userID as user-id: from this letter on.
  function OptionName(name: string, i: nat := 0): string
    decreases |name| - i
  {
    if i >= |name| then ""
    else
      var starts := i > 0 && IsCapital(name[i]) && name[i - 1] != '-'
                    && (!IsCapital(name[i - 1]) || (i + 1 < |name| && 'a' <= name[i + 1] <= 'z'));
      (if starts then "-" else "") + [Text.ToLowerAsciiChar(name[i])] + OptionName(name, i + 1)
  }

  predicate IsCapital(c: char) { 'A' <= c <= 'Z' }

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

  // What makes a field of the datatype impossible to give: the programmer has to change that, and not the user.
  function Mistake(properties: seq<S.Property>): Option<string> {
    var slots := Slots(properties, []);
    match FirstTwice(Where(slots, false))
    case Some(name) => Some("two fields are the option --" + name)
    case None => SecondList(Where(slots, true), None)
  }

  function FirstTwice(options: seq<Slot>): Option<string> {
    if |options| == 0 then None
    else if Named(options[1..], options[0].Name()).Some? then Some(options[0].Name())
    else FirstTwice(options[1..])
  }

  // A list by place takes all that the others leave, so there can be one.
  function SecondList(places: seq<Slot>, first: Option<string>): Option<string> {
    if |places| == 0 then None
    else if !places[0].IsList() then SecondList(places[1..], first)
    else if first.None? then SecondList(places[1..], Some(places[0].Name()))
    else Some("nobody can say where the list " + first.value + " ends and the list " + places[0].Name() + " starts")
  }

  function MistakeIn(cases: seq<S.CaseShape>): Option<string> {
    if |cases| == 0 then None
    else
      match Mistake(cases[0].properties)
      case Some(reason) => Some(cases[0].name + ": " + reason)
      case None => MistakeIn(cases[1..])
  }

  // ---------------------------------------------------------------- reading

  type Given = seq<(seq<string>, string)>

  // With an index: there can be very many files.
  function {:tailrecursion} TextsAt(given: Given, path: seq<string>, i: nat := 0, done: seq<string> := []): seq<string>
    requires i <= |given|
    decreases |given| - i
  {
    if i == |given| then done
    else TextsAt(given, path, i + 1, if given[i].0 == path then done + [given[i].1] else done)
  }

  // An argument that starts one of these options: --due or --due=2026-02-01.
  predicate IsOption(argument: string, options: seq<Slot>) { "--" <= argument && Named(options, NameIn(argument)).Some? }

  function NameIn(argument: string): string
    requires "--" <= argument
  {
    argument[2..NameEnd(argument)]
  }

  function NameEnd(argument: string): (end: nat)
    requires "--" <= argument
    ensures 2 <= end <= |argument|
  {
    var equals := Text.IndexOf(argument, '=');
    if equals.Some? && 2 <= equals.value <= |argument| then equals.value else |argument|
  }

  // Somebody who asks for help gets it, whatever else is wrong. After "--" everything is data.
  predicate AsksForHelp(arguments: seq<string>, i: nat := 0)
    requires i <= |arguments|
    decreases |arguments| - i
  {
    i < |arguments| && arguments[i] != "--" && (arguments[i] in ["--help", "-h"] || AsksForHelp(arguments, i + 1))
  } by method {
    for k := i to |arguments|
      invariant AsksForHelp(arguments, i) == AsksForHelp(arguments, k)
    {
      if arguments[k] == "--" { return false; }
      if arguments[k] == "--help" || arguments[k] == "-h" { return true; }
    }
    return false;
  }

  // The options with their values, and what is left for the fields by place.
  function {:tailrecursion} Sorted(arguments: seq<string>, i: nat, options: seq<Slot>, onlyPlaces: bool, done: Given, others: seq<string>)
    : Result<(Given, seq<string>), Error>
    requires i <= |arguments|
    decreases |arguments| - i
  {
    if i == |arguments| then Success((done, others))
    else
      var argument := arguments[i];
      if argument == "--" && !onlyPlaces then Sorted(arguments, i + 1, options, true, done, others)
      else if onlyPlaces || !("--" <= argument) then Sorted(arguments, i + 1, options, onlyPlaces, done, others + [argument])
      else
        var name, end := NameIn(argument), NameEnd(argument);
        match Named(options, name)
        case None => Failure(UnknownOption(name))
        case Some(slot) =>
          if !slot.IsList() && TextsAt(done, slot.path) != [] then Failure(Repeated(name))
          else if end < |argument| then Sorted(arguments, i + 1, options, onlyPlaces, done + [(slot.path, argument[end + 1..])], others)
          else if slot.IsFlag() then Sorted(arguments, i + 1, options, onlyPlaces, done + [(slot.path, "true")], others)
          else if i + 1 == |arguments| || IsOption(arguments[i + 1], options) then Failure(NoValue(name))
          else Sorted(arguments, i + 2, options, onlyPlaces, done + [(slot.path, arguments[i + 1])], others)
  }

  // Which of them belongs to which field. A list leaves one for each field after it: copy FILES ... FOLDER.
  function Placed(places: seq<Slot>, texts: seq<string>): Result<Given, Error> {
    if |places| == 0 then (if texts == [] then Success([]) else Failure(TooMany(texts[0])))
    else
      var after := |places| - 1;
      var count := if !places[0].IsList() then (if texts == [] then 0 else 1) else if |texts| > after then |texts| - after else 0;
      var rest :- Placed(places[1..], texts[count..]);
      Success(seq(count, i requires 0 <= i < count => (places[0].path, texts[i])) + rest)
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
    if Named(Where(slots, false), "help").None? && AsksForHelp(arguments) then Failure(Help(None)) else
    var (given, others) :- Sorted(arguments, 0, Where(slots, false), false, [], []);
    var placed :- Placed(Where(slots, true), others);
    Success(FieldsOf(properties, [], given + placed))
  }

  function Checked<T>(schema: S.Schema<T>, properties: seq<S.Property>, json: Json): Result<T, Error> {
    match schema.read(json)
    case Success(x) => Success(x)
    case Failure(problems) =>
      Failure(Wrong(seq(|problems|, i requires 0 <= i < |problems| => problems[i].(path := Outside(properties, problems[i].path)))))
  }

  // AddTask is the command add-task, and its name in JSON is understood as well.
  function CaseNames(cases: seq<S.CaseShape>): seq<string> {
    seq(|cases|, i requires 0 <= i < |cases| => OptionName(cases[i].name))
  }

  function CaseNamed(cases: seq<S.CaseShape>, name: string): Option<S.CaseShape> {
    if |cases| == 0 then None
    else if name == OptionName(cases[0].name) || name == cases[0].name then Some(cases[0])
    else CaseNamed(cases[1..], name)
  }

  // `help`, `help add`, `-h` or `--help` in the place of a command.
  function HelpOr(arguments: seq<string>, cases: seq<S.CaseShape>): Error
    requires |arguments| > 0
  {
    if arguments[0] in ["help", "--help", "-h"] then
      Help(if |arguments| == 2 && CaseNamed(cases, arguments[1]).Some? then Some(arguments[1]) else None)
    else UnknownCommand(arguments[0], CaseNames(cases))
  }

  // For the schema of a datatype, with one constructor or several.
  function Read<T>(schema: S.Schema<T>, arguments: seq<string>): Result<T, Error>
    requires schema.shape.ObjectShape? || schema.shape.UnionShape?
  {
    var mistake := match schema.shape case ObjectShape(_, properties) => Mistake(properties) case UnionShape(_, _, cases) => MistakeIn(cases);
    if mistake.Some? then Failure(Unusable(mistake.value))
    else
    match schema.shape
    case ObjectShape(_, properties) =>
      (match ReadFields(properties, arguments)
       case Failure(error) => Failure(error)
       case Success(fields) => Checked(schema, properties, Json.Object(fields)))
    case UnionShape(_, tag, cases) =>
      if |arguments| == 0 then Failure(NoCommand(CaseNames(cases)))
      else
        match CaseNamed(cases, arguments[0])
        case None => Failure(HelpOr(arguments, cases))
        case Some(one) =>
          match ReadFields(one.properties, arguments[1..])
          case Failure(error) => Failure(if error.Help? then Help(Some(arguments[0])) else error)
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

  // The fields behind `line`, and below it from this column on.
  const Width := 100

  function SlotTexts(slots: seq<Slot>, line: string, done: string := ""): string
    decreases |slots|
  {
    if |slots| == 0 then done + line
    else
      var text := SlotText(slots[0]);
      if |line| + 1 + |text| <= Width then SlotTexts(slots[1..], line + " " + text, done)
      else SlotTexts(slots[1..], "        " + text, done + line + "\n")
  }

  // Where the explanations start.
  const Column := 36

  // `text`, and what it means behind it, or below it when it is long.
  function Explained(text: string, about: string): string {
    if about == "" then text + "\n"
    else if |text| + 2 <= Column && '\n' !in text then Text.PadEnd(text, Column) + about + "\n"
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
    Explained(SlotTexts(Where(slots, true) + Where(slots, false), start), about) + SlotLines(slots)
  }

  function CasesText(cases: seq<S.CaseShape>): string {
    if |cases| == 0 then ""
    else FieldsText("  " + OptionName(cases[0].name), cases[0].description, cases[0].properties) + CasesText(cases[1..])
  }

  // With `command`, as Help has it, only about that one.
  function Usage<T>(program: string, schema: S.Schema<T>, command: Option<string> := None): string
    requires schema.shape.ObjectShape? || schema.shape.UnionShape?
  {
    match schema.shape
    case ObjectShape(_, properties) => FieldsText("usage: " + program, "", properties)
    case UnionShape(_, _, cases) =>
      match (if command.Some? then CaseNamed(cases, command.value) else None)
      case Some(one) => FieldsText("usage: " + program + " " + OptionName(one.name), one.description, one.properties)
      case None => "usage: " + program + " COMMAND ...\n" + CasesText(cases)
  }

  // ---------------------------------------------------------------- lemmas

  // What the program gets follows the rules of its datatype.
  lemma ReadHolds<T(!new)>(schema: S.Schema<T>, arguments: seq<string>)
    requires (schema.shape.ObjectShape? || schema.shape.UnionShape?) && S.Correct(schema)
    ensures Read(schema, arguments).Success? ==> schema.holds(Read(schema, arguments).value)
  {}
}
