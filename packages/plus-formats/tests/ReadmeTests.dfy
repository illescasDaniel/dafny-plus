// What README.md shows.
module PlusFormatsReadme {
  import S = Plus.Schema
  import Plus.Dom
  import Plus.Markdown
  import Plus.SafeHtml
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

  method ReadPage(html: string, comment: string) returns (r: Result<(seq<seq<string>>, string), string>) {
    var page := Dom.Parse(html);                                // as a browser reads it, however wrong it is
    var table :- Dom.First(page, "#prices table");              // a CSS selector
    var rows := Dom.Rows(table);                                // [["Tea", "2.50"], ["Coffee", "3.00"]]

    var safe := SafeHtml.Clean(comment);                        // no script, no style, no form: only what you allow
    return Success((rows, safe));
  }

  method {:test} IsAsShown() {
    var r := Read("name: Build & test\nsteps: [make]", "<rss><channel><item/></channel></rss>");
    expect r == Success("<h1>Build &amp; test</h1>\n");
    r := Read("steps: []", "");
    expect r == Failure("name is missing");
    var both := ReadPage("<div id=prices><table><tr><td>Tea<td>2.50<tr><td>Coffee<td>3.00</table>", "<b onclick=x()>Hi<script>x()</script>");
    expect both == Success(([["Tea", "2.50"], ["Coffee", "3.00"]], "<b>Hi</b>"));
  }
}
