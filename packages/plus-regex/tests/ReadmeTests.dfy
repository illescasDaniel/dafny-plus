// What README.md shows.
module PlusRegexReadme {
  import Plus.Regex
  import opened Std.Wrappers

  method Hosts(text: string) returns (hosts: Result<seq<string>, string>) {
    var address :- Regex.Parse(@"(?<user>[\w.]+)@(?<host>[\w.]+)");
    var all := address.All(text);
    return Success(seq(|all|, i requires 0 <= i < |all| => all[i].Named("host")));
  }

  method Hide(text: string) returns (hidden: Result<string, string>) {
    var address :- Regex.Parse(@"(?<user>[\w.]+)@(?<host>[\w.]+)");
    return Success(address.ReplaceWith(text, (m: Regex.Match) => "***@" + m.Named("host")));
  }

  method {:test} AreAsShown() {
    var hosts := Hosts("ana@example.com, bo@dafny.org");
    expect hosts == Success(["example.com", "dafny.org"]);
    var hidden := Hide("write to ana@example.com");
    expect hidden == Success("write to ***@example.com");
  }
}
