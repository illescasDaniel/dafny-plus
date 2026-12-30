module TypeScriptTests {
  import opened Std.Wrappers
  import S = Plus.Schema
  import Plus.Text
  import Plus.TypeScript

  method {:test} NamesTypes() {
    expect TypeScript.TypeOf(S.Strings().shape) == "string";
    expect TypeScript.TypeOf(S.Nats().shape) == "number";
    expect TypeScript.TypeOf(S.ListOf(S.OptionOf(S.Strings())).shape) == "(string | null)[]";
    expect TypeScript.TypeOf(S.ListOf(S.ListOf(S.Nats())).shape) == "number[][]";
    expect TypeScript.TypeOf(S.ChoiceShape(["red", "say \"no\""])) == "\"red\" | \"say \\\"no\\\"\"";
    expect TypeScript.TypeOf(S.ListShape(S.ChoiceShape(["a", "b"]), None)) == "(\"a\" | \"b\")[]";
    expect TypeScript.TypeOf(S.ChoiceShape([])) == "never";
  }

  method {:test} CleansNames() {
    expect TypeScript.NameOf("Note") == "Note";
    expect TypeScript.NameOf("Page of notes") == "Page_of_notes";
    expect TypeScript.NameOf("2D") == "T2D";
    expect TypeScript.NameOf("") == "T";
  }

  const Place := S.ObjectShape("Place", [S.Property("lat", S.IntShape(None, None), true, "")])

  // An object within others is written once, and texts of the program stay inside of their comment.
  method {:test} DeclaresObjects() {
    var trip := S.ObjectShape("Trip", [S.Property("from", Place, true, "Where */ it\nbegins"), S.Property("to-day", S.OptionShape(Place), false, "")]);
    var text := TypeScript.Declarations([S.ListShape(trip, None), Place]);
    expect text == "export type Trip = {\n  /** Where * / it begins */\n  from: Place;\n  \"to-day\"?: Place | null;\n};\n\nexport type Place = {\n  lat: number;\n};\n\n", text;
  }

  method {:test} DeclaresUnions() {
    var event := S.UnionShape("Event", "type", [S.CaseShape("ready", "", []), S.CaseShape("moved", "", [S.Property("to", Place, true, "")])]);
    var text := TypeScript.Declarations([event]);
    expect Text.StartsWith(text, "export type Event = {\n  type: \"ready\";\n} | {\n  type: \"moved\";\n  to: Place;\n};\n\nexport type Place"), text;
  }
}
