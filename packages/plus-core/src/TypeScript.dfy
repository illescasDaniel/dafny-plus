// Plus.TypeScript: the types of Plus.Schema for pages and programs in TypeScript, so that both sides agree on what is sent.
module Plus.TypeScript {
  import Json
  import S = Schema
  import Text

  // What a value of this shape is, such as `string`, `Note[]` or `"red" | "blue"`. Objects and unions go by their names: see Declarations.
  function TypeOf(shape: S.Shape): string {
    match shape
    case AnyShape => "unknown"
    case BoolShape => "boolean"
    case IntShape(_, _) => "number"
    case DecimalShape(_) => "number"
    case StringShape(_, _, _) => "string"
    case ChoiceShape(names) => Choices(names)
    case ListShape(item, _) => Together(TypeOf(item)) + "[]"
    case OptionShape(inner) => TypeOf(inner) + " | null"
    case ObjectShape(name, _) => NameOf(name)
    case UnionShape(name, _, _) => NameOf(name)
  }

  function Choices(names: seq<string>): string {
    if names == [] then "never" else Text.Join(seq(|names|, i requires 0 <= i < |names| => Json.WriteString(names[i])), " | ")
  }

  function Together(type_: string): string { if Text.Contains(type_, " ") then "(" + type_ + ")" else type_ }

  // "Page of notes" is a name in JSON Schema, and none in TypeScript.
  function NameOf(name: string): string {
    var clean := seq(|name|, i requires 0 <= i < |name| => if IsLetter(name[i]) || '0' <= name[i] <= '9' then name[i] else '_');
    if clean == "" || !IsLetter(clean[0]) then "T" + clean else clean
  }

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || c == '_' }

  // One property of an object. What is written is there, or null, or left out; what is read can be left out when it is not required.
  function PropertyOf(property: S.Property): string {
    (if property.description == "" then "" else "  /** " + Quiet(property.description) + " */\n")
    + "  " + (if IsPlain(property.name) then property.name else Json.WriteString(property.name)) + (if property.required then "" else "?") + ": "
    + TypeOf(property.shape) + ";\n"
  }

  predicate IsPlain(name: string) { name != "" && IsLetter(name[0]) && forall c <- name :: IsLetter(c) || '0' <= c <= '9' }

  // Whether TypeScript takes this as the name of a constant or of a function.
  predicate CanBeConstant(name: string) { IsPlain(name) && name !in Reserved }

  // Words that cannot be one.
  const Reserved := ["break", "case", "catch", "class", "const", "continue", "debugger", "default", "delete", "do", "else", "enum", "export", "extends",
                     "false", "finally", "for", "function", "if", "import", "in", "instanceof", "new", "null", "return", "super", "switch", "this", "throw",
                     "true", "try", "typeof", "var", "void", "while", "with", "yield", "let", "static", "implements", "interface", "package", "private",
                     "protected", "public", "await", "async", "eval", "arguments"]

  // Text that cannot end the comment that it is in.
  function Quiet(text: string): string { Text.Replace(Text.Replace(text, "*/", "* /"), "\n", " ") }

  function ObjectOf(properties: seq<S.Property>): string {
    "{\n" + Text.Join(seq(|properties|, i requires 0 <= i < |properties| => PropertyOf(properties[i])), "") + "}"
  }

  // The types of every object and union in these shapes, each once: the first one with a name wins, as in Schema.Definitions.
  function Declarations(shapes: seq<S.Shape>): string {
    var all := AllOf(shapes, []);
    Text.Join(seq(|all|, i requires 0 <= i < |all| => "export type " + all[i].0 + " = " + all[i].1 + ";\n\n"), "")
  }

  type Done = seq<(string, string)>

  predicate IsIn(name: string, done: Done) { exists one <- done :: one.0 == name }

  function AllOf(shapes: seq<S.Shape>, done: Done): Done
    decreases shapes
  {
    if shapes == [] then done else AllOf(shapes[1..], With(shapes[0], done))
  }

  function With(shape: S.Shape, done: Done): Done
    decreases shape, 2, 0
  {
    match shape
    case ListShape(item, _) => With(item, done)
    case OptionShape(inner) => With(inner, done)
    case ObjectShape(name, properties) =>
      if IsIn(NameOf(name), done) then done else WithProperties(shape, properties, done + [(NameOf(name), ObjectOf(properties))])
    case UnionShape(name, tag, cases) =>
      if IsIn(NameOf(name), done) then done
      else
        var each := seq(|cases|, i requires 0 <= i < |cases| =>
          ObjectOf([S.Property(tag, S.ChoiceShape([cases[i].name]), true, cases[i].description)] + cases[i].properties));
        WithCases(shape, cases, done + [(NameOf(name), if each == [] then "never" else Text.Join(each, " | "))])
    case _ => done
  }

  function WithProperties(ghost whole: S.Shape, properties: seq<S.Property>, done: Done): Done
    requires forall property <- properties :: property.shape < whole
    decreases whole, 0, |properties|
  {
    if properties == [] then done else WithProperties(whole, properties[1..], With(properties[0].shape, done))
  }

  function WithCases(ghost whole: S.Shape, cases: seq<S.CaseShape>, done: Done): Done
    requires forall one <- cases :: forall property <- one.properties :: property.shape < whole
    decreases whole, 1, |cases|
  {
    if cases == [] then done else WithCases(whole, cases[1..], WithProperties(whole, cases[0].properties, done))
  }
}
