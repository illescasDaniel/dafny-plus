// What the program computes. Pure, so it can be proved, and tested without files or a terminal.
module Total {
  import opened Std.Wrappers
  import Plus.Parse
  import Plus.Text

  // After some lines: how many there were, and the sum of their numbers.
  datatype State = State(lines: nat, sum: int)

  const Start := State(0, 0)

  // One more line. An empty one counts as nothing; Failure says what is wrong with any other that is no number.
  function Step(state: State, line: string): (r: Result<State, string>)
    ensures r.Success? ==> r.value.lines == state.lines + 1
  {
    var text := Text.Trim(line);
    if text == "" then Success(State(state.lines + 1, state.sum))
    else
      match Parse.Int(text)
      case Success(n) => Success(State(state.lines + 1, state.sum + n))
      case Failure(_) => Failure("not a number: " + Text.Printable(text))
  }

  // Two lines give the same sum in any order.
  lemma OrderDoesNotMatter(state: State, a: string, b: string)
    requires Step(state, a).Success? && Step(state, b).Success?
    ensures Step(state, a).value.sum + Step(state, b).value.sum - state.sum == Step(Step(state, a).value, b).value.sum
    ensures Step(Step(state, a).value, b) == Step(Step(state, b).value, a)
  {
    hide *;   // how texts are trimmed and numbers are read does not matter here, and Dafny should not try
    reveal Step;
  }
}
