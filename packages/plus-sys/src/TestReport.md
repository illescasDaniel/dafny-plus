# Plus.TestReport

What tests print that are [scenarios](../../plus-test/src/Test.md), and what `dafny-plus derive` writes into their methods. You need it only for a program that tries such things in a way of its own.

```text
  ok      the text of a note   ("", 422)
  FAILED  the text of a note   ("milk", 200)
            when  POST /notes {"text":"milk"}
                  -> 201 {"id":1,"text":"milk"}
          ! the status is 201
```

| | |
|---|---|
| `Wrong(log, problems)` | what happened, line by line, and what is wrong |
| `Tell(name, done, isAll)` | prints a result: `Success(notes)` or `Failure(wrong)`. With `isAll` also when nothing is wrong |
| `TellOne(title, done, values)` | the same for one method of `dafny test`, which prints its name first |
| `Case(i, values)`, `OfText`, `OfInt`, `OfBool` | the values of one case: `3: "milk", 201` |
| `Clean(line)` | the text without control characters. All of these use it, so an answer from somewhere else cannot write a line that looks like another result |
| `Shortly(text)` | at most 500 characters |

No axiom: it writes with [Console](Console.md).
