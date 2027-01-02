#!/usr/bin/env python3
"""Makes packages/plus-unicode/src/UnicodeTables.dfy and UnicodeFacts.dfy from the files of the Unicode Character Database.

  scripts/make-unicode.py [FOLDER]     the files of the database are in FOLDER, or are fetched into it (default: ~/.cache/dafny-plus/ucd-VERSION)
  scripts/make-unicode.py --check      says whether the two files are as they would be made

Every table is a tree of `if`s and no sequence: Dafny's C# and JavaScript make a constant sequence again at each use, and turn `match` into a list of
comparisons. A tree needs no memory, is the same in all backends, and the solver can walk through it, so UnicodeFacts.dfy proves what the tables have to keep.
"""
import os, pathlib, re, sys, urllib.request

VERSION = "17.0.0"   # the one of golang.org/x/text and Go 1.27, with which the package is compared: see tools/unicode-live
FILES = ["UnicodeData.txt", "CaseFolding.txt", "DerivedNormalizationProps.txt", "PropList.txt", "NormalizationTest.txt"]
MOST = 0x110000
LEAVES = 48          # of one function: larger ones are slow to prove
COMPATIBLE = [0xF900, 0xFB1D, 0x2F800]   # where the ideographs begin, and end, that only stand for others

root = pathlib.Path(__file__).resolve().parent.parent
package = root / "packages/plus-unicode"


def read(folder, name):
    path = folder / name
    if not path.exists():
        folder.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(f"https://www.unicode.org/Public/{VERSION}/ucd/{name}") as answer: path.write_bytes(answer.read())
    for line in path.read_text(encoding="utf-8").splitlines():
        fields = [f.strip() for f in line.split("#")[0].split(";")]
        if fields[0]: yield fields


def span(text):
    first, _, last = text.partition("..")
    return range(int(first, 16), int(last or first, 16) + 1)


def h(n): return f"0x{n:X}" if n > 9 else str(n)


# ---------------------------------------------------------------- trees

def runs(values, leaf=h):
    """[(first, end, expression)] for a list with a value for each character: neighbours with one value together."""
    out, start = [], 0
    for c in range(1, MOST + 1):
        if c == MOST or values[c] != values[start]:
            out.append((start, c, leaf(values[start])))
            start = c
    return out


def halves(values):
    """The same for a list of booleans, where every second one may be true."""
    out, c = [], 0
    while c < MOST:
        same = c + 1
        while same < MOST and values[same] == values[c]: same += 1
        every = c + 1
        while every < MOST and values[every] != values[every - 1]: every += 1
        if every - c > 3 and every > same:
            end = every if values[every - 1] else every - 1
            start = c if values[c] else c + 1
            if start > c: out.append((c, start, "false"))
            out.append((start, end, f"c % 2 == {start % 2}"))
            c = end
        else:
            out.append((c, same, "true" if values[c] else "false"))
            c = same
    joined = []
    for lo, hi, e in out:
        if joined and joined[-1][2] == e: joined[-1] = (joined[-1][0], hi, e)
        else: joined.append((lo, hi, e))
    return joined


def moves(mapping, special=()):
    """Trees for a function from characters to characters: what stays, what moves by the same distance, and pairs next to each other. 0 for `special`."""
    def to(c): return None if c in special else mapping.get(c, c)
    def longest(c, ok):
        end = c
        while end < MOST and to(end) is not None and ok(end): end += 1
        return end
    out, c = [], 0
    while c < MOST:
        if to(c) is None:
            end, e = c + 1, "0"
            while end < MOST and to(end) is None: end += 1
        else:
            d = to(c) - c
            end, e = longest(c, lambda x: to(x) == x + d), "c" if d == 0 else f"c + {h(d)}" if d > 0 else f"c - {h(-d)}"
            if d in (0, 1):
                even = c % 2 if d == 1 else 1 - c % 2   # which of each two goes up by one
                other = longest(c, lambda x: to(x) == (x + 1 if x % 2 == even else x))
                if other > end + 1 or (d == 1 and other > end):
                    end, e = other, f"if c % 2 == {even} then c + 1 else c"
                    while to(end - 1) == end - 1 and to(end - 2) == end - 2: end -= 1
        if out and out[-1][2] == e: out[-1] = (out[-1][0], end, e)
        else: out.append((c, end, e))
        c = end
    return out


def tree(parts, x="c"):
    if len(parts) == 1: return parts[0][2] if not parts[0][2].startswith("if") else f"({parts[0][2]})"
    # Where nothing is on both sides of one thing, ask for that alone.
    if len(parts) == 3 and parts[1][1] == parts[1][0] + 1 and parts[0][2] == parts[2][2]:
        if parts[1][2] in ("true", "false"): return f"{x} {'==' if parts[1][2] == 'true' else '!='} {h(parts[1][0])}"
        return f"if {x} == {h(parts[1][0])} then {parts[1][2]} else {parts[0][2]}"
    if len(parts) == 2 and {parts[0][2], parts[1][2]} == {"true", "false"}: return f"{x} {'<' if parts[0][2] == 'true' else '>='} {h(parts[1][0])}"
    middle = (len(parts) + 1) // 2
    return f"if {x} < {h(parts[middle][0])} then {tree(parts[:middle], x)} else {tree(parts[middle:], x)}"


def wrapped(text, indent="    ", width=158):
    text = re.sub(r" (<|>=|==|!=|%|\+|-) ", "\u00a0\\1\u00a0", text)   # Dafny warns when a line ends in the middle of one of these
    lines, line = [], indent
    for word in text.split(" "):
        if len(line) + len(word) + 1 > width and line.strip():
            lines.append(line.rstrip())
            line = indent
        line += word + " "
    return "\n".join(lines + [line.rstrip()]).replace("\u00a0", " ")


class Tables:
    def __init__(self): self.out, self.chunks = [], {}

    def function(self, comment, name, parts, kind, x="c", ensures="", needs=False, attributes="opaque ", most=LEAVES, cuts=()):
        """A function `name(x)`, in pieces with at most `most` leaves, and one that begins at each of `cuts`."""
        self.chunks[name] = []
        def piece(parts, whole):
            cut = next((i for i, part in enumerate(parts) if i and part[0] in cuts), None)
            if cut: return piece(parts[:cut], False) + piece(parts[cut:], False)
            if len(parts) <= most and not whole:
                lo, hi = parts[0][0], parts[-1][1]
                own = f"{name}From{lo:04X}"
                self.chunks[name].append((own, lo, hi, parts))
                requires = f"\n    requires {h(lo)} <= {x} < {h(hi)}{' && !(0xD800 <= ' + x + ' < 0xE000)' if lo < 0xE000 and hi > 0xD800 else ''}" if needs else ""
                result = f"(r: {kind})" if ensures else kind
                more = f"\n    ensures {ensures}" if ensures else ""
                self.out.append(f"  {attributes}function {own}({x}: uint32): {result}{requires}{more}\n  {{\n{wrapped(tree(parts, x))}\n  }}\n")
                return [(lo, hi, f"{own}({x})")]
            if len(parts) <= most: return parts
            middle = len(parts) // 2
            return piece(parts[:middle], False) + piece(parts[middle:], False)
        pieces = piece(parts, True)
        if len(pieces) == len(parts): self.chunks[name].append((name, parts[0][0], parts[-1][1], parts))
        result = f"(r: {kind})" if ensures else kind
        requires = f"\n    requires {x} < 0xD800 || 0xE000 <= {x} < 0x110000" if needs else ""
        more = f"\n    ensures {ensures}" if ensures else ""
        self.out.append(f"  // {comment}\n  {attributes}function {name}({x}: uint32): {result}{requires}{more}\n  {{\n{wrapped(tree(pieces, x))}\n  }}\n")


def main():
    folders = [a for a in sys.argv[1:] if not a.startswith("-")]
    folder = pathlib.Path(folders[0] if folders else os.path.expanduser(f"~/.cache/dafny-plus/ucd-{VERSION}"))

    category, marks, parts, lower = ["Cn"] * MOST, [0] * MOST, {}, {}
    first = None
    for f in read(folder, "UnicodeData.txt"):
        c = int(f[0], 16)
        if f[1].endswith(", First>"): first = c; continue
        for x in range(first if f[1].endswith(", Last>") else c, c + 1):
            category[x], marks[x] = f[2], int(f[3])
        if f[5] and not f[5].startswith("<"): parts[c] = [int(x, 16) for x in f[5].split()]
        if f[13]: lower[c] = int(f[13], 16)
    simple, full = {}, {}
    for f in read(folder, "CaseFolding.txt"):
        to = [int(x, 16) for x in f[2].split()]
        if f[1] in "CS": simple[int(f[0], 16)] = to[0]
        if f[1] in "CF": full[int(f[0], 16)] = to
    excluded, odd = set(), set()
    for f in read(folder, "DerivedNormalizationProps.txt"):
        if f[1] == "Full_Composition_Exclusion": excluded |= set(span(f[0]))
        if f[1] == "NFC_QC": odd |= set(span(f[0]))
    spaces = {c for f in read(folder, "PropList.txt") if f[1] == "White_Space" for c in span(f[0])}
    surrogates = range(0xD800, 0xE000)
    for c in surrogates: category[c] = "Cn"

    t = Tables()
    say = t.out.append
    def of(test): return halves([test(c) for c in range(MOST)])
    for name, comment, test in [
        ("IsMark", "Category Mn.", lambda c: category[c] == "Mn"),
        ("IsPunctuation", "Categories Pc, Pd, Ps, Pe, Pi, Pf, Po.", lambda c: category[c][0] == "P"),
        ("IsLetter", "Categories Lu, Ll, Lt, Lm, Lo.", lambda c: category[c][0] == "L"),
        ("IsUpper", "Category Lu.", lambda c: category[c] == "Lu"),
        ("IsLower", "Category Ll.", lambda c: category[c] == "Ll"),
        ("IsDigit", "Category Nd.", lambda c: category[c] == "Nd"),
        ("IsSpace", "The property White_Space.", lambda c: c in spaces)]:
        t.function(comment, name, of(test), "bool", attributes="")

    scalar = "r < 0xD800 || 0xE000 <= r < 0x110000"
    t.function("The character in small letters (Simple_Lowercase_Mapping).", "Lower", moves(lower), "uint32", ensures=scalar, needs=True, attributes="")
    t.function("Without the difference of capital and small letters, as one character (CaseFolding.txt, C and S).", "FoldSimple", moves(simple), "uint32",
               ensures=scalar, needs=True, attributes="")
    longer = {c: to for c, to in full.items() if len(to) > 1}
    t.function("The same with C and F. 0: it becomes several characters, those of FoldLong.", "FoldFull", moves({c: to[0] for c, to in full.items()}, longer), "uint32",
               ensures=scalar, needs=True, attributes="")
    texts = [""] * MOST
    for c, to in longer.items(): texts[c] = "".join(f"\\U{{{x:X}}}" for x in to)
    t.function("What one character becomes, when that is several. Otherwise empty.", "FoldLong", runs(texts, lambda s: f'"{s}"'), "string", attributes="")

    kinds = [marks[c] or (256 if c in odd else 0) for c in range(MOST)]
    t.function("0: starts anew, and stays as it is in NFC, whatever is before it. 1 to 254: the combining class of a mark. 256: all others.", "Kind", runs(kinds), "uint16")
    for place, name, comment in [(0, "First", "The canonical decomposition, one step of it: the first character, or the only one. 0: there is none. Without Hangul."),
                                 (1, "Second", "The second character of it. 0: there is none.")]:
        t.function(comment, name, runs([(parts.get(c, []) + [0, 0])[place] for c in range(MOST)]), "uint32", most=32, cuts=COMPATIBLE)

    pairs = {}
    for c, to in parts.items():
        if c not in excluded: pairs.setdefault(to[1], {})[to[0]] = c
    seconds = [0] * MOST
    for b in sorted(pairs):
        firsts = [0] * MOST
        for a, c in pairs[b].items(): firsts[a] = c
        t.function(f"What becomes one character with {b:04X} behind it.", f"With{b:04X}", runs(firsts), "uint32", x="a")
        seconds[b] = f"With{b:04X}(a)"
    t.function("The character that the two become in NFC. 0: none. Without Hangul.", "CompositeOf", runs(seconds, lambda s: s if s else "0"), "uint32", x="b")
    t.out[-1] = t.out[-1].replace("CompositeOf(b: uint32)", "CompositeOf(a: uint32, b: uint32)")
    if len(t.chunks["CompositeOf"]) > 1:
        # The pieces need the first character too.
        t.out = [re.sub(r"(CompositeOfFrom[0-9A-F]+)\(b", r"\1(a, b", s).replace("(a, b: uint32)", "(a: uint32, b: uint32)") for s in t.out]

    head = f"""// Made by scripts/make-unicode.py. Do not change it by hand.
// From the Unicode Character Database, version {VERSION}. Copyright 1991-2027 Unicode, Inc., under the Unicode License V3: https://www.unicode.org/license.txt
"""
    tables = head + """// Trees of `if`s, which need no memory: scripts/make-unicode.py says why.
module Plus.UnicodeTables {
  import opened Std.BoundedInts

""" + "\n".join(t.out).rstrip() + "\n}\n"

    def reveal(names, indent="    "): return wrapped(f"reveal {', '.join(sorted(names))};", indent)
    def piece_of(name, c): return next(own for own, lo, hi, _ in t.chunks[name] if lo <= c < hi)
    def used(name, cs): return {f"{name}()"} | {piece_of(name, c) + "()" for c in cs}
    facts = [head + """// What the tables have to keep, so that the theorems of Plus.UnicodeForms hold: one lemma for each piece of a table.
module Plus.UnicodeFacts {
  import opened Std.BoundedInts
  import opened UnicodeTables
  import opened UnicodeRules

  predicate IsIdeograph(c: uint32) { 0x3400 <= c < 0xA000 || 0x2_0000 <= c < 0x2_F800 }

  ghost predicate IsForIdeograph(c: uint32) { FirstOf(c) != 0 ==> SecondOf(c) == 0 && IsIdeograph(FirstOf(c)) && !IsSteady(c) }

  lemma IdeographHasNoParts(c: uint32)
    requires IsIdeograph(c)
    ensures FirstOf(c) == 0
  {
    REVEAL
  }
"""]
    facts[0] = facts[0].replace("    REVEAL", wrapped(f"reveal {', '.join(sorted(used('First', [0x3400, 0x9FFF, 0x20000, 0x2F7FF])))};"))
    def lemma(name, parameters, requires, ensures, body): return f"  lemma {name}({parameters})\n    requires {requires}\n    ensures {ensures}\n  {{\n{body}\n  }}\n"
    def choice(calls, x, indent="    "):
        """calls: (from here on, statement)"""
        if len(calls) == 1: return indent + calls[0][1]
        middle = len(calls) // 2
        return f"{indent}if {x} < {h(calls[middle][0])} {{\n{choice(calls[:middle], x, indent + '  ')}\n{indent}}} else {{\n{choice(calls[middle:], x, indent + '  ')}\n{indent}}}"
    facts.append("  lemma LatinIsPlain(c: uint32)\n    ensures c < 0x300 ==> Kind(c) == 0\n    ensures c < 0xC0 ==> First(c) == 0\n"
                 f"  {{\n{reveal(used('Kind', range(0x300)) | used('First', range(0xC0)))}\n  }}\n")
    facts.append("  // The letters of Hangul and its syllables.\n  lemma HangulIsPlain(c: uint32)\n    ensures 0x1100 <= c < 0x1200 ==> FirstOf(c) == 0 && Class(c) == 0\n    ensures IsSyllable(c) ==> Kind(c) == 0\n"
                 f"  {{\n{reveal(used('Kind', [*range(0x1100, 0x1200), *range(0xAC00, 0xD7A4)]) | used('First', range(0x1100, 0x1200)))}\n  }}\n")
    calls = []
    for own, lo, hi, leaves in t.chunks["First"]:
        has = [c for c in range(lo, hi) if c in parts]
        between = f"{h(lo)} <= c < {h(hi)}" + (" && !IsSyllable(c)" if lo <= 0xAC00 < hi else "")
        first, second = used("First", [lo]), used("Second", has or [lo])
        calls.append((lo, f"{own}Holds(c);"))
        if not has:
            facts.append(lemma(own + "Holds", "c: uint32", between, "Holds(c)", reveal(first)))
            continue
        # One lemma for each thing: together they take the solver too long.
        names, own_ = [], own[len("FirstFrom"):]
        def part(what, predicate, body):
            names.append(f"{what}{own_}(c);")
            facts.append(lemma(f"{what}{own_}", "c: uint32", between, f"{predicate}(c)", body))
        if all(0x3400 <= parts[c][0] < 0xA000 or 0x20000 <= parts[c][0] < 0x2F800 for c in has):
            part("Ideographs", "IsForIdeograph", reveal(first | second | used("Kind", has)))
            facts.append(lemma(own + "Holds", "c: uint32", between, "Holds(c)", f"    {names[0]}\n    if FirstOf(c) != 0 {{ IdeographHasNoParts(FirstOf(c)); }}"))
            continue
        steady = [c for c in has if kinds[c] == 0]
        up = any(parts[c][0] > c and parts[c][0] in parts for c in has)
        part("Leads", "LeadsOn" if up else "LeadsDown", reveal(first | second | used("First", [p for c in has for p in parts[c]] + [parts[parts[c][0]][0] for c in has if up and parts[c][0] in parts])))
        together = first | second | used("Kind", has + [parts[c][0] for c in steady])
        for c in steady:
            a, b = parts[c]
            together |= {"CompositeOf()", piece_of("CompositeOf", b) + "()", f"With{b:04X}()", piece_of(f"With{b:04X}", a) + "()"}
        part("Together", "ComesTogether", reveal(together))
        twice = [parts[c][0] for c in steady if parts[c][0] in parts]
        part("InOrder", "IsInOrder", reveal(first | second | used("First", [parts[c][0] for c in steady]) | used("Second", twice)
                                            | used("Kind", has + [parts[c][1] for c in steady] + [parts[a][1] for a in twice])))
        facts.append(lemma(own + "Holds", "c: uint32", between, "Holds(c)", "    " + " ".join(names)))
    facts.append(lemma("SyllableHolds", "c: uint32", "IsSyllable(c)", "Holds(c)", reveal(used("Kind", [0xAC00, 0x1100, 0x1161, 0x11A8]) | used("First", [0x1100, 0x1161, 0x11A8]) | {"SyllableFirst()", "SyllableSecond()"})))
    facts.append(lemma("AllHold", "c: uint32", "c < 0x110000", "Holds(c)", "    if IsSyllable(c) { SyllableHolds(c); return; }\n" + choice(calls, "c")))
    for b in sorted(pairs):
        calls = []
        for own, lo, hi, leaves in t.chunks[f"With{b:04X}"]:
            cs = [c for a, c in pairs[b].items() if lo <= a < hi]
            names = used("First", cs) | used("Second", cs) | used("Kind", [b]) | {own + "()", f"With{b:04X}()"}
            calls.append((lo, f"{own}Joins(a);"))
            facts.append(lemma(own + "Joins", "a: uint32", f"{h(lo)} <= a < {h(hi)}", f"Joins(a, {h(b)}, With{b:04X}(a))", reveal(names)))
        if len(calls) > 1: facts.append(lemma(f"With{b:04X}Joins", "a: uint32", "a < 0x110000", f"Joins(a, {h(b)}, With{b:04X}(a))", choice(calls, "a")))
    calls = []
    for own, lo, hi, leaves in t.chunks["CompositeOf"]:
        calls.append((lo, f"{own}Joins(a, b);"))
        cases = "\n".join(f"    if b == {h(b)} {{ With{b:04X}Joins(a); }}" for b in sorted(pairs) if lo <= b < hi)
        facts.append(lemma(own + "Joins", "a: uint32, b: uint32", f"{h(lo)} <= b < {h(hi)} && a < 0x110000", "Joins(a, b, CompositeOf(a, b))", f"    reveal CompositeOf(), {own}();\n{cases}"))
    facts.append(lemma("SyllableJoins", "a: uint32, b: uint32", "0x1161 <= b < 0x11C3", "Joins(a, b, Composite(a, b))", reveal(used("Kind", [0x1161, 0x11A8]) | {"SyllableFirst()", "SyllableSecond()"})))
    facts.append(lemma("AllJoin", "a: uint32, b: uint32", "a < 0x110000 && b < 0x110000", "Joins(a, b, Composite(a, b))",
                       "    if 0x1161 <= b < 0x11C3 { SyllableJoins(a, b); return; }\n    if b < 0x300 { return; }\n" + choice(calls, "b")))
    made = {"src/UnicodeTables.dfy": tables, "src/UnicodeFacts.dfy": "\n".join(facts).rstrip() + "\n}\n", "tests/UnicodeSamples.dfy": head + samples(folder)}
    wrong = [name for name, text in made.items() if not (package / name).exists() or (package / name).read_text(encoding="utf-8") != text]
    if "--check" in sys.argv: sys.exit(f"not as scripts/make-unicode.py makes them: {', '.join(wrong)}" if wrong else 0)
    for name in wrong: (package / name).write_text(made[name], encoding="utf-8")
    print("written: " + ", ".join(wrong) if wrong else "nothing has changed")


def samples(folder):
    """Some lines of the official test of the normal forms: all of the first part, and of each other one a few hundred, evenly spread."""
    texts, part = {}, None
    for fields in read(folder, "NormalizationTest.txt"):
        if fields[0].startswith("@"): part = fields[0].split()[0][1:]
        else: texts.setdefault(part, []).append(";".join(" ".join(x.lstrip("0") for x in f.split()) for f in fields[:5]))
    out = []
    for name, lines in texts.items():
        some = lines[::max(1, len(lines) // 200)]
        rows, row = [], ""
        for line in some:
            if len(row) + len(line) > 145: rows.append(row); row = ""
            row += line + "|"
        rows.append(row[:-1])
        out.append(f"  // {len(some)} of {len(lines)} lines.\n  function {name}(): string {{\n" + " +\n".join(f'    "{r}"' for r in rows) + "\n  }\n")
    return """// Lines of NormalizationTest.txt: a text, its NFC and NFD, and those of its compatible form, which is a text like any other here.
// scripts/unicode-live.sh goes through all of it.
module UnicodeSamples {
""" + "\n".join(out) + "}\n"


main()
