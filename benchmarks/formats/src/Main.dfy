// formats JOB FILE [PATTERN]: does the job with the text of the file seven times, and prints the fastest in microseconds and what came out.
// The programs in peers/ do the same with the libraries of other languages.
module BenchFormats {
  import opened Std.Wrappers
  import Plus.Clock
  import Plus.Dom
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Markdown
  import Plus.Regex
  import Plus.SafeHtml
  import Plus.Toml
  import Plus.Xml
  import Plus.Yaml

  type Work = () -> Result<int, string>

  function Read<T>(r: Result<T, string>): Result<int, string> { match r case Success(_) => Success(1) case Failure(message) => Failure(message) }

  function WorkOf(job: string, text: string, pattern: string): Result<Work, string> {
    match job
    case "toml" => Success(() => Read(Toml.Parse(text)))
    case "yaml" => Success(() => Read(Yaml.Parse(text)))
    case "xml" => Success(() => Read(Xml.Parse(text)))
    case "write-xml" => var x :- Xml.Parse(text); Success(() => match Xml.Write(x) case Success(written) => Success(|written|) case Failure(message) => Failure(message))
    case "markdown" => Success(() => Success(|Markdown.ToHtml(text)|))
    case "regex" => var re :- Regex.Parse(pattern); Success(() => Success(|re.All(text)|))
    case "html" => Success(() => var _ := Dom.Parse(text); Success(1))
    case "html-find" => var selector :- Dom.Select(Selector); var page := Dom.Parse(text); Success(() => Success(|Dom.FindAll(page, selector)|))
    case "html-clean" => Success(() => Success(|SafeHtml.Clean(text)|))
    case _ => Failure("no such job")
  }

  const Selector := "article.new table.prices tr > td:last-child, nav a[href^=\"/\"]"

  method Run(arguments: seq<string>) returns (r: Result<(), string>) decreases * {
    if |arguments| < 2 { return Failure("formats JOB FILE [PATTERN]"); }
    var file := Files.ReadText(arguments[1]);
    if file.Failure? { return Failure("the file cannot be read"); }
    var text := file.value;
    var work :- WorkOf(arguments[0], text, if |arguments| > 2 then arguments[2] else "");
    var fastest: nat := 0;
    var got := 0;
    for i := 0 to 7 {
      var start := Clock.Monotonic();
      var done := work();
      var end := Clock.Monotonic();
      got :- done;
      var took := Clock.NanosecondsBetween(start, end);
      fastest := if i == 0 || took < fastest then took else fastest;
    }
    print Format.Nat(fastest / 1000), " ", Format.Int(got), "\n";
    return Success(());
  }

  method Main(args: seq<string>) decreases * {
    var r := Run(if args == [] then [] else args[1..]);
    if r.Failure? { print r.error, "\n"; Env.Exit(1); }
  }
}
