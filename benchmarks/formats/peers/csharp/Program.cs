// The jobs of ../../src/Main.dfy that .NET can do by itself, compiled as our program is. "regex-linear" is the way that no pattern can make slow.
using System.Diagnostics;
using System.Text.RegularExpressions;
using System.Xml.Linq;

var text = File.ReadAllText(args[1]);
Func<int> work;
switch (args[0])
{
    case "xml": work = () => XDocument.Parse(text, LoadOptions.PreserveWhitespace).Root!.HasElements ? 1 : 0; break;
    case "write-xml": { var tree = XDocument.Parse(text, LoadOptions.PreserveWhitespace); work = () => tree.ToString(SaveOptions.DisableFormatting).Length; break; }
    case "regex":
    case "regex-linear": { var re = new Regex(args[2], RegexOptions.CultureInvariant | (args[0] == "regex" ? RegexOptions.None : RegexOptions.NonBacktracking)); work = () => re.Matches(text).Cast<Match>().Count(m => m.Success); break; }
    default: Console.WriteLine("no such job"); return 1;
}
var fastest = TimeSpan.MaxValue;
var got = 0;
for (var i = 0; i < 7; i++)
{
    var clock = Stopwatch.StartNew();
    got = work();
    if (clock.Elapsed < fastest) fastest = clock.Elapsed;
}
Console.WriteLine($"{(long)fastest.TotalMicroseconds} {got}");
return 0;
