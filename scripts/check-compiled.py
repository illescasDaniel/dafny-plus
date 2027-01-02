#!/usr/bin/env python3
"""Two things that a proof does not see, as they come in when Dafny makes C# of it:

1. Lost results. Dafny 4.11 turns  if a then [x] + F(..) else match m case ..  into a loop that builds the result up, and forgets what it has in the
   branches of the `match`. Such a function is proved, and returns less than it should. The cure: `match` first and `if` inside, or a function for the branch.
2. Recursion that is no loop: one step of the stack for each character of a long text ends the program. DEEP has those that are fine, with the reason.

  scripts/check-compiled.py          translates all packages (a quarter of a minute) and looks
  scripts/check-compiled.py FILE.cs  looks at this
"""
import glob, os, re, subprocess, sys, tempfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Functions that call themselves and are no loop in C#, and why that is fine. A * calls itself directly, others only through another one.
DEEP = {
    "Things that are in each other, and the reader or a parameter has a limit for how deep": """
        Dom.Show Dom.ShowAll HtmlTree.Changed* HtmlTree.IsInTable* HtmlTree.IsThere* HtmlTree.Onto* HtmlWrite.PutItems HtmlWrite.PutXml Json.FieldAt Json.FieldsFrom Json.ItemsFrom Json.NextField Json.NextItem
        Json.PutArray Json.PutField Json.PutObject Json.PutValue Json.ReadArray Json.ReadField Json.ReadObject Json.ReadValue Json.ValueAt*
        JsonBytes.PutArray JsonBytes.PutField JsonBytes.PutObject JsonBytes.PutValue JsonBytes.ReadArray JsonBytes.ReadField JsonBytes.ReadObject
        JsonBytes.ReadValue MarkdownHtml.BlockOf__ MarkdownHtml.Blocks MarkdownHtml.Items MarkdownHtml.Span MarkdownHtml.Spans MarkdownInline.ReadAll*
        MarkdownText.Headings* RegexParser.Choice* RegexParser.Group RegexParser.Inside RegexParser.Item RegexParser.Kept RegexParser.NodesIn*
        RegexParser.Repeated* RegexParser.Sequence* SafeHtml.Keep SafeHtml.KeepAll Selectors.Fits Selectors.FitsAny
        Selectors.FitsOne Selectors.Scan* Selectors.WantsNames Selectors.WantsNamesOne Selectors.WantsTotal Selectors.WantsTotalOne Toml.Change
        Toml.ChangeIn Toml.JsonOf* Toml.ValueAt* Toml.WriteTable Toml.WriteTablesOf Toml.WriteValue* Xml.ElementAt Xml.Elements Xml.HasLostLine* Xml.ProblemOf*
        Xml.PutXml* Xml.WithLines* Yaml.FlowAt* Yaml.NodeAt* Yaml.WriteField Yaml.WriteItem Yaml.Written
        """,
    "The nodes of a pattern of at most 5000 parts, or its groups": """
        Regex.HasOwnSlots* RegexParser.Gaps* RegexParser.HexIn* RegexRules.Heads* RegexRules.HeadsOf* RegexRules.KeptAll* RegexRules.KeyOf* RegexTable.CostIn* RegexTable.CostOf*
        """,
    "The parts of a character: at most three steps": "UnicodeForms.PutParts*",
    "Once: rows in a <tbody>, which has none in it": "Dom.RowsIn*",
    "The parts of a selector, which has at most 1,000 characters": """
        Selectors.KindAt Selectors.MoreTests* Selectors.OptionsAt* Selectors.TestsAt
        """,
    "Halves, or a number of digits: as deep as a logarithm, or less than 10": """
        Codes.Number* Date.NumberAt* Date.Valid* Format.FixedIn* Format.PutSmall* Parse.Power* Parse.ValueIn* Sort.Sorted*
        """,
    "What a program says itself: tables, conditions, commands, routes, schemas, styles, elements in each other in a page": """
        Commands.FieldsOf* Commands.Placed* Commands.Slots* Css.IsClosed* Css.Others* Css.Write Desktop.Flatten* Html.IsAlike* Html.Write*
        Http.Router.AllowedMethods* Http.Router.Fill* Mcp.Parameters* OpenApi.ShapeText* Opening.Closed* Opening.HasWord* Opening.Passes*
        Paging.After* Paging.JsonValues* Paging.ReadPlace* Rest.CaseNames* Rest.Header* Rest.NamesOf* Rest.PropertyNames* Schema.CaseDefinitions*
        Schema.Definitions* Schema.Document* Schema.PropertyDefinitions* Tables.AllEqual* Tables.Chosen* Tables.Contains Tables.ForLike
        Tables.IsNumber* Tables.ToSql* Tables.Where* TypeScript.TypeOf* TypeScript.With* TypeScript.WithCases* TypeScript.WithProperties* Ui.NodesOf
        Ui.Select Ui.WithAll Documents.Where*
        """,
    "The settings that a program has; other names in its file are refused first. And the fields of a line in the log": """
        Log.Put* Settings.Alone* Settings.Changed Settings.Merged* Settings.Over Settings.OverEach* Settings.SettingsOf* Settings.Skeleton*
        Settings.Stranger Settings.StrangerField Settings.StrangerIn* Settings.StrangerItem* Settings.With*
        """,
    "A step of a plan or of a page, and what comes behind it is a function that is called later; or an object that has another one with the same method": """
        Db.Close* Desktop.Answer Desktop.Beyond Desktop.Close* Desktop.Done* Desktop.Focus* Desktop.ForEachFrom* Desktop.Handle Desktop.Hide*
        Desktop.Map* Desktop.Mark* Desktop.Minimize* Desktop.Notify* Desktop.Perform Desktop.Reshape* Desktop.Resize* Desktop.Run Desktop.RunUntilClosed
        Desktop.SetTitle* Desktop.Stop* Desktop.Tell* Desktop.Then* Desktop.Try* Files.Length* Http.RateLimit.Ask* Http.Sessions.Find* Http.Sessions.Used Mongo.Close*
        Http.Transfer.More Http.Transfer.Read Plans.Done* Plans.FoldFrom* Plans.ForEachFrom* Plans.InsertFrom* Plans.Instead* Plans.Map* Plans.Once
        Plans.Perform Plans.PerformWith Plans.Stop* Plans.Then* StarDict.Close* Tcp.Encrypt* Ui.Change* Ui.Done* Ui.Map* Ui.Set* Ui.Stop* Ui.Then* Ui.Try* Web.Handle* Web.Header*
        """,
    "The offsets of a time zone, each once": """
        Cron.LeastGap*
        """,
    "In a header, which has at most 8 KB": """
        Http.Cookies.AttributeOf* Http.Forms.QuotedValue*
        """,
    "In tests: what is expected, and the page that is looked at": """
        Like.AllLike Like.Difference Like.InFields* Like.InItems* Like.IsFieldLike Like.IsLike Like.Problems Like.ProblemsAt Like.ProblemsFrom*
        Like.ProblemsOfEach* Like.ProblemsOfField Like.Read* Like.Same* PageBrowser.AllSeen* PageBrowser.SeenOf PageScreen.Activate*
        PageScreen.AllChanged PageScreen.Changed PageScreen.Enter PageScreen.Made* PageScreen.Newcomers PageScreen.NewcomersIn* PageScreen.PlaceIn*
        PageScreen.PlaceOf PageScreen.SeenOf* PageScreen.Settle* PageScreen.SomeChanged* PageScreen.Went PageTestRun.Do* PageTestRun.IsAboutTime*
        PageTestRun.Opened Seen.AllLetters Seen.AllPaths Seen.Areas Seen.Called Seen.CountAll* Seen.Describe* Seen.IsIn* Seen.IsOffAt* Seen.LettersOf*
        Seen.PathsIn* TestRun.Do* TestShapes.Make* TestShapes.MakeFields TestShapes.Misfit* TestShapes.MisfitCase* TestShapes.MisfitItem*
        TestShapes.MisfitProperty* TestShapes.Spoil* TestShapes.SpoilFields
        """,
}
METHOD = re.compile(r"^( +)public (?:static |override )*[\w<>\[\], .@]+ ([\w@]+)(?:<[^(]*>)?\(.*\) *\{?$")


def translated():
    env = f'source "${{DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}}/env.sh" && '
    files = sorted(glob.glob(root + "/packages/*/src/*.dfy"))
    with tempfile.TemporaryDirectory() as folder:
        run = subprocess.run(["bash", "-c", env + 'dafny translate cs --no-verify --standard-libraries --allow-warnings --allow-external-contracts --include-runtime=false -o "$0" "$@"', folder + "/all", *files],
                             capture_output=True, text=True)
        if run.returncode: sys.exit(run.stdout + run.stderr)
        with open(folder + "/all.cs", encoding="utf-8") as file: return file.read()


def functions(text):
    """(module, name, lines) of each function."""
    lines, module, i = text.split("\n"), "", 0
    while i < len(lines):
        if lines[i].startswith("namespace "): module = lines[i].split()[1]
        found = METHOD.match(lines[i])
        if found:
            end, j = found.group(1) + "}", i + 1
            while j < len(lines) and not lines[j].startswith(end): j += 1
            yield module, found.group(2), lines[i + 1:j]
            i = j
        i += 1


LITERAL = re.compile(r"'(?:\\.|[^'\\])[^']*'|\"(?:\\.|[^\"\\])*\"")


def loses(lines):
    """Whether it returns something without what the loop has built up, outside of lambdas."""
    if not any(re.match(r"\s*_\d+___accumulator = ", l) for l in lines): return False
    depth, lambdas = 0, []   # how deep the braces are, and where lambdas have begun
    for l in lines:
        l = LITERAL.sub("0", l)
        if not lambdas and re.match(r"return\b", l.strip()) and "___accumulator" not in l: return True
        for found in re.finditer(r"=> *\{|[{}]", l):
            if found.group() == "}":
                depth -= 1
                if lambdas and lambdas[-1] == depth: lambdas.pop()
            else:
                if found.group() != "{": lambdas.append(depth)
                depth += 1
    return False


def recursive(text):
    """Functions that call themselves, alone or in a circle, and that something else calls; what became a loop does not call itself any more.
    A name with a * calls itself directly."""
    bodies, calls = {}, {}
    for module, name, lines in functions(text):
        if module.startswith("Plus"): bodies[module, name] = bodies.get((module, name), "") + "\n".join(lines)
    for (module, name), body in bodies.items():
        others = set(re.findall(r"([\w.]+)\.__default\.(\w+)(?:<[^>(]*>)?\(", body))
        others |= {(module, n) for n in re.findall(r"(?:\)|_this|this)\.(?!Extract\(\))(\w+)(?:<[^>(]*>)?\(", body)}   # Extract() is :- of a Result
        calls[module, name] = sorted(others & bodies.keys())
    order, low, stack, found = {}, {}, [], []

    def visit(at):
        order[at] = low[at] = len(order)
        stack.append(at)
        for other in calls[at]:
            if other not in order: visit(other)
            if other in stack: low[at] = min(low[at], low[other])
        if low[at] == order[at]:
            circle = stack[stack.index(at):]
            del stack[-len(circle):]
            if len(circle) > 1 or at in calls[at]: found.append(circle)

    for at in calls:
        if at not in order: visit(at)
    called = [c for c in found if any(set(calls[f]) & set(c) for f in calls if f not in c)]
    return sorted(".".join(f).removeprefix("Plus.") + ("*" if f in calls[f] else "") for c in called for f in c)


def main():
    text = open(sys.argv[1], encoding="utf-8").read() if len(sys.argv) > 1 else translated()
    lost = sorted({f"{module}.{name}" for module, name, lines in functions(text) if module.startswith("Plus") and loses(lines)})
    for name in lost: print(f"{name}: the compiled function forgets a part of its result")
    known = {name for names in DEEP.values() for name in names.split()}
    deep = recursive(text)
    for name in deep:
        if name not in known: print(f"{name}: calls itself, and is no loop in C#. Make it one, or say in DEEP why it is fine")
    gone = sorted(known - set(deep)) if len(sys.argv) == 1 else []
    for name in gone: print(f"{name}: is in DEEP, and does not call itself any more")
    if lost or gone or set(deep) - known: sys.exit("See scripts/check-compiled.py")
    print(f"No function forgets a part of its result, and the {len(deep)} that call themselves are known.")


if __name__ == "__main__": main()
