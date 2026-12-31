# Plus.Regex

Finds, takes apart and replaces text by a pattern. One search looks at each character once, whatever the pattern: its time grows with the
text and not faster, and `(a+)+$` is as good as any other. Pure Dafny, no externs: it works in pages too.

```dafny
import Plus.Regex

var date :- Regex.Parse(@"(?<year>\d{4})-(?<month>\d\d)-(\d\d)");   // Failure("a ( has no ), looking for it at character 9")

match date.Find("from 2026-12-31 on")                 // Option<Match>: the first one
case Some(m) => m.text            // "2026-12-31", and m.start == 5, m.end == 15
                m.Named("year")   // "2026"
                m.Group(3)        // "31"      m.groups[3] is an Option: None when that part was not used
                                  // Named and Group give "" then, and also when there is no such group
case None => ...

date.Matches("2026-12-31")                            // true: all of the text is a date
date.Full("2026-12-31")                               // the same, as a match with its groups
date.IsIn("from 2026-12-31 on")                       // true: there is one somewhere
date.All(text)                                        // seq<Match>, from left to right

number.Replace("a1b22", "#")                          // "a#b#"
name.ReplaceWith("Ada Lovelace", (m: Regex.Match) => m.Group(2) + ", " + m.Group(1))    // "Lovelace, Ada"
comma.Split("a, b ;c")                                // ["a", "b", "c"] for \s*[,;]\s*
Regex.Escape("1+1")                                   // "1\\+1": the pattern of this text
```

`@"..."` is a text in which `\` is only a `\`. All of these are functions, except that `:-` needs a method; in a function it is
`var re :- Regex.Parse(...)` as well, when that returns a `Result`. Parse a pattern once and keep it: reading it costs more than one search.

`All`, `Replace` and `Split` search again behind each match. Where every search has to look at all of the rest, as with `a(.*b)?` in a text of only `a`, that is the square of the text: so it is in Go and .NET too.

## Patterns and texts of strangers

Every pattern ends, and none needs more than a fraction of a second to be read: what is larger is refused, "the pattern is too large". That
is at 5000 parts, where a literal character counts as two (so a literal text can have 2500 characters) and `x{1000}` counts `x` a thousand
times, or earlier when many parts that can be empty follow each other, as in `(a?){200}`. A pattern has at most 5000 characters as well, and
200 groups in each other. How long a search takes depends on the pattern:

| | per character |
|---|---|
| most patterns, up to 1000 different states: a table | 1 to 10 ns |
| `a[ab]{15}c`, with too many states for a table | 2 µs |
| `a.{990}b`, about the worst with few groups | 0.1 ms |
| `(.)(.)(.)...b` with 450 groups: each character moves all of them | 2 ms |

So limit the length of the text as well, when both come from a stranger; and note the square of `All` above.

In `Replace` the new text is taken as it is: `$1` means nothing in it, so text from others is no danger there. For groups there is `ReplaceWith`.

## Patterns

| | |
|---|---|
| `a` `\.` `\n` `\t` `\r` `\f` `\v` `\0` `\x41` `\u00e9` `\u{1F600}` | a character |
| `.` | any but a line end |
| `[a-z_]` `[^"]` | one of these, none of these |
| `\d` `\w` `\s`, `\D` `\W` `\S` | a digit, a character of a word (`A-Z a-z 0-9 _`), white space; all others |
| `ab` `a\|b` `(?:...)` | one after the other, the first or else the second, together |
| `*` `+` `?` `{3}` `{3,}` `{3,5}` | as often as it goes; with `?` behind it, as rarely |
| `(...)` `(?<name>...)` | a group, to read its text |
| `^` `$` `\b` `\B` `\A` `\z` | the beginning and the end of the text, the edge of a word, and no edge |
| `(?i)` `(?m)` `(?s)` at the beginning, `(?i:...)` | capital and small letters are the same (A to Z, and accented ones to `Þ`); `^` and `$` at each line; `.` is a line end too |

A character is a whole one: `.` finds `😀`. Of several matches at one place, the pattern prefers as in Perl, JavaScript, Python and .NET: `a|ab` finds `a`.
What cannot be done in this time is refused with a message: looking ahead and back (`(?=`), and asking for the text of a group again (`\1`).
A pattern can count up to 1000. What is not known, such as `\p{L}`, is a mistake and not taken for something else.

## Proved

| | Statement |
|---|---|
| `Find` | what is found is the first of all `Runs`, the definition of what a pattern means, at the first place where there are any (`FoundIsRight`). It holds for every pattern and text |
| `Matches` | true exactly when some run of the pattern ends at the end of the text |
| `IsIn`, `Full` | agree with `Find` and `Matches` |
| `All` | matches follow each other and never overlap; `m.text` is `text[m.start..m.end]` |
| `SplitIsRight` | the pieces with the matches between them are the text again, and there is one piece more than matches |
| `ReplaceItself` | each match replaced by itself gives the text |
| `Parser.Not` | `[^...]` has exactly the other characters |

`Runs` in [RegexRules.dfy](RegexRules.dfy) is short, and is written as a program that tries one way after the other, as others do. What runs is a table that reads each character once. Not proved: that the *text*
of a pattern is read as elsewhere. For that there are 400 cases in the tests on which JavaScript, Python and Perl agree.

A group in a part that repeats keeps the last text that it had, as in Python: `(?:((x))|a)*` finds `xa` with `x` in its groups, where JavaScript forgets them at each round.

They do not always: when a part that can be empty repeats, as in `(a|b?)*`, each has rules of its own. In 40,000 patterns made at random there was always one of the three that finds the same as here.
