// Plus.PageStage: where the scenarios of Plus.PageTest are played. Plus.PageScreen is one without a browser and Plus.PageBrowser one with it; both do the
// same acts and show the page as the same tree, so that finding things and checking them is the same Dafny for both.
module Plus.PageStage {
  import opened Std.Wrappers
  import opened Seen

  // What the page asked for: a request, or with the verb "" a function of the desktop program around it, or with the verb
  // "script" one in JavaScript. `body` is JSON for these two.
  datatype Asked = Asked(verb: string, url: string, body: string)

  // What there is to see. `problems`: what stopped, and the page did not handle.
  datatype Look = Look(page: Seen, address: string, asked: seq<Asked>, problems: seq<string>)

  // Status 0: there is no connection.
  datatype Reply = Reply(status: nat, body: string)

  datatype Act =
    | ToOpen(path: string)
    // On an element of the last Look.
    | ToClick(at: Path)
    | ToType(at: Path, text: string)
    | ToTick(at: Path, on: bool)
    | ToChoose(at: Path, value: string)
    | ToPress(at: Path, key: string)
    | ToPointAt(at: Path)
    // Somebody was in this field, and goes elsewhere.
    | ToLeave(at: Path)
    | ToGoBack
    | ToGoForward
    | ToReload
    | ToPass(milliseconds: nat)
    | ToHear(event: string)
    // From now on, for a request; the verb "" is any. None: it waits.
    | ToAnswer(verb: string, url: string, reply: Option<Reply>)
    // The same for a function of the desktop program: JSON, or why it refuses.
    | ToAnswerCall(name: string, answer: Option<Result<string, string>>)
    // And for one in JavaScript. None: it has begun and does not end. Of others, those of the page run in a browser, and without one there are none.
    | ToAnswerScript(name: string, said: Option<Result<string, string>>)
    // What the page saved before it was opened.
    | ToSave(name: string, text: string)
    // What the clock says when the page opens, in milliseconds since 1970.
    | ToBe(now: int)
    // The window around the page, in pixels of CSS, and whether the system is dark.
    | ToSize(width: nat, height: nat)
    | ToPrefer(isDark: bool)
    // The time zone that the page opens in.
    | ToBeIn(zone: string)

  trait {:termination false} Stage extends object {
    ghost var Parts: set<object>

    ghost predicate Valid()
      reads this, Parts
      ensures Valid() ==> this in Parts

    // Without one there is no layout and no focus, and what is true does not become so a moment later.
    predicate IsBrowser()

    // With the computed values of these properties of CSS, see Seen.Style. Without a browser there are none.
    method See(styles: seq<string> := []) returns (r: Result<Look, string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *

    // Why it cannot be done, or nothing.
    method Do(act: Act) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *

    method Close()
      requires Valid()
      modifies Parts
      decreases *
  }
}
