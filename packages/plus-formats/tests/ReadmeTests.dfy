// What README.md shows.
module PlusFormatsReadme {
  import S = Plus.Schema
  import Plus.Markdown
  import Plus.Xml
  import Plus.Yaml
  import opened Std.Wrappers

  datatype Job = Job(name: string, steps: seq<string>)

  function JobSchema(): S.Schema<Job> {
    S.Object2("Job", S.Required("name", S.Strings(), from := (j: Job) => j.name), S.Default("steps", S.ListOf(S.Strings()), [], from := (j: Job) => j.steps), make := (name, steps) => Job(name, steps))
  }

  method Read(settings: string, feed: string) returns (r: Result<string, string>) {
    var job :- Yaml.OfText(JobSchema(), settings);              // "line 3: ...", or "name is missing"

    var rss :- Xml.Parse(feed);
    var titles := rss.Child("channel").GetOr(rss).All("item");

    var page := Markdown.ToHtml("# " + job.name);               // safe for a page, whoever wrote it
    return Success(page);
  }

  method {:test} IsAsShown() {
    var r := Read("name: Build & test\nsteps: [make]", "<rss><channel><item/></channel></rss>");
    expect r == Success("<h1>Build &amp; test</h1>\n"), r.Extract();
    r := Read("steps: []", "");
    expect r == Failure("name is missing");
  }
}
