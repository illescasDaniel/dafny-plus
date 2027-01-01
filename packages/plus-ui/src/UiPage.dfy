// Plus.UiPage: shows a view, and does what the user does to it. Proved: after each change the page shows the view of its state.
module Plus.UiPage {
  import opened Std.Wrappers
  import opened Ui
  import H = Html
  import T = Text
  import Changes = UiChanges

  // What shows a page: a browser, or Plus.PageScreen instead of one, for tests.
  trait {:termination false} Browser extends object {
    ghost var dom: Changes.Dom

    // Does what the patch says. The page hears of no event meanwhile, such as that of a field that is taken away.
    method Change(patch: Changes.Patch<Do>)
      modifies this
      ensures dom == Changes.Apply(patch, old(dom))

    // Finds out what the task asks for, and goes on with it then: page.Answered(task, reply).
    method Ask(page: Page, task: Do)
      requires task.state.Asking?
      modifies this
      ensures dom == old(dom)

    // From now on these, and no others: what is there to repeat and to hear.
    method Follow(page: Page, wants: seq<Want>)
      modifies this
      ensures dom == old(dom)

    method Save(slot: string, text: string)
      modifies this
      ensures dom == old(dom)

    // `now`: as the address is written now, with "%20" for a space.
    method Went(path: string) returns (now: string)
      modifies this
      ensures dom == old(dom)

    // Nobody handled that this stopped.
    method Complain(message: string)
      modifies this
      ensures dom == old(dom)
  }

  // What the views since the last call asked for.
  method {:extern "Plus.UiExterns", "TakeWants"} TakeWants() returns (wants: seq<Want>)

  // Who hears the event: the innermost element that listens to it.
  function Find(node: H.Node<Do>, path: seq<nat>, event: string, i: nat := 0, found: Option<H.Listener<Do>> := None): Option<H.Listener<Do>>
    requires i <= |path|
    decreases |path| - i
  {
    var here := if node.Tag? then In(node.listeners, event, 0) else None;
    var best := if here.Some? then here else found;
    if node.Text? || i == |path| || path[i] >= |node.children| then best else Find(node.children[path[i]], path, event, i + 1, best)
  }

  // For UiExterns.js.
  predicate IsHeard(node: H.Node<Do>, path: seq<nat>, event: string) { Find(node, path, event).Some? }

  function In(listeners: seq<H.Listener<Do>>, event: string, i: nat): Option<H.Listener<Do>>
    requires i <= |listeners|
    decreases |listeners| - i
  {
    if i == |listeners| then None else if listeners[i].event == event then Some(listeners[i]) else In(listeners, event, i + 1)
  }

  function Without(store: Store, held: set<string>): Store {
    if forall slot | slot in store :: slot in held then store else map slot | slot in store && slot in held :: store[slot]
  }

  // Where a path leads from this one, as in a link: "?page=2" and "#end" stay on the page, "3" is next to it.
  function Resolved(path: string, from: string): string {
    if path == "" then from
    else if path[0] == '/' then WithoutDots(path)
    else if path[0] == '#' then Before(from, "#", 0) + path
    else if path[0] == '?' then Before(from, "?#", 0) + path
    else WithoutDots(UpToSlash(Before(from, "?#", 0)) + path)
  }

  // "/a/../b/./c" is "/b/c", as browsers write it in the address.
  function WithoutDots(path: string): string {
    var place := Before(path, "?#", 0);
    if T.Contains(place, "/.") then T.Join(Settled(T.Split(place, '/'), 0, []), "/") + path[|place|..] else path
  }

  function Settled(parts: seq<string>, i: nat, done: seq<string>): seq<string>
    requires i <= |parts|
    decreases |parts| - i
  {
    if i == |parts| then done
    else if parts[i] !in [".", ".."] then Settled(parts, i + 1, done + [parts[i]])
    else
      var up := if parts[i] == ".." && |done| > 1 then done[..|done| - 1] else done;
      Settled(parts, i + 1, if i + 1 == |parts| then up + [""] else up)
  }

  // What comes before the first of these.
  function Before(text: string, ends: string, i: nat): (r: string)
    requires i <= |text|
    ensures |r| <= |text|
    decreases |text| - i
  {
    if i == |text| || text[i] in ends then text[..i] else Before(text, ends, i + 1)
  }

  function UpToSlash(text: string): string { if text == "" then "/" else if text[|text| - 1] == '/' then text else UpToSlash(text[..|text| - 1]) }

  class Page {
    const view: Hooks -> Html
    const browser: Browser
    var store: Store
    var path: string
    var saved: map<string, string>
    var shown: H.Node<Do>
    // Something changed since it was shown.
    var isOld: bool
    // What the last view read. All else is forgotten.
    var held: set<string>
    // What was set since then: a component that is not shown yet can get its first value.
    var news: set<string>
    // How to write what the browser saves.
    var writers: map<string, Any -> string>
    // The loads that were started, and which one counts: the last one.
    var turns: map<string, nat>
    var turn: nat
    var follows: bool

    ghost predicate Valid()
      reads this, browser
    {
      browser as object != this as object && browser.dom == Changes.Shown(shown)
    }

    constructor (view: Hooks -> Html, browser: Browser, path: string := "/", saved: map<string, string> := map[])
      requires browser.dom == Changes.DomText("")
      ensures Valid() && this.view == view && this.browser == browser
    {
      this.view, this.browser, this.path, this.saved := view, browser, path, saved;
      store, shown, isOld, held, news, writers, turns, turn, follows := map[], H.Text(""), true, {}, {}, map[], map[], 0, false;
    }

    // The page shows the view of its state.
    method Refresh()
      requires Valid()
      modifies this, browser
      ensures Valid()
      decreases *
    {
      store, news := Without(store, held + news), {};
      var next := view(Hooks(store, path, saved)).node;
      var wants := TakeWants();
      var patch := Changes.Difference(shown, next);
      if !patch.Same? { browser.Change(patch); }
      shown, isOld := next, false;
      assert Valid() && shown == view(Hooks(store, path, saved)).node;
      Meet(wants);
    }

    // Until nothing changes any more by itself.
    method Settle()
      requires Valid()
      modifies this, browser
      ensures Valid()
      decreases *
    {
      for i := 0 to 100
        invariant Valid()
      {
        if !isOld { return; }
        Refresh();
      }
      browser.Complain("the view changes its own state each time that it is shown");
    }

    method Meet(wants: seq<Want>)
      requires Valid()
      modifies this, browser
      ensures Valid()
      decreases *
    {
      held := set i | 0 <= i < |wants| :: wants[i].slot;
      var before := turns;
      turns := map slot | slot in before && slot in held :: before[slot];
      var lasting: seq<Want> := [];
      var times: map<string, nat> := map[];
      for i := 0 to |wants|
        invariant Valid()
      {
        match wants[i]
        case ToHold(slot, write, read) =>
          if write.Some? { writers := writers[slot := write.value]; }
          // The view is the same with it, so it need not be shown again.
          if read.Some? && slot !in store { store := store[slot := read.value]; }
        case ToLoad(slot, task) =>
          if slot !in turns {
            turn := turn + 1;
            turns := turns[slot := turn];
            var mine := turn;
            Perform(task.Then((value: Any) => AskOnly(AskToFill(slot, mine, value))));
          }
        case ToRepeat(slot, _, _) =>
          var name := "every " + slot;
          var before := if name in times then times[name] else 0;
          times, lasting := times[name := before + 1], lasting + [wants[i].(slot := name + "#" + Str(before))];
        case ToHear(slot, _, _) =>
          var name := "on " + slot;
          var before := if name in times then times[name] else 0;
          times, lasting := times[name := before + 1], lasting + [wants[i].(slot := name + "#" + Str(before))];
      }
      if follows || lasting != [] {
        browser.Follow(this, lasting);
        follows := lasting != [];
      }
    }

    // Something happened to the element at this place: the first number is that of the child of the outermost element, and so on. `instead`: the
    // browser does not do what it does by itself.
    method Happened(path: seq<nat>, name: string, event: Event) returns (instead: bool)
      requires Valid()
      modifies this, browser
      ensures Valid()
      decreases *
    {
      var listener := Find(shown, path, name);
      if listener.None? { return false; }
      Perform(listener.value.run(event));
      return listener.value.instead;
    }

    method Answered(task: Do, reply: Reply)
      requires Valid()
      modifies this, browser
      ensures Valid()
      decreases *
    {
      Perform(task.next(reply));
    }

    // The user went back, or further.
    method Moved(path: string)
      requires Valid()
      modifies this
      ensures Valid()
    {
      if path != this.path { this.path, isOld := path, true; }
    }

    // What is here is done at once; for the rest, the browser goes on.
    method Perform(task: Do)
      requires Valid()
      modifies this, browser
      ensures Valid()
      decreases *
    {
      var left := task;
      while left.state.Asking?
        invariant Valid()
        decreases *
      {
        var reply := IsNothing;
        match left.state.question {
          case AskToChange(slot, step) =>
            var value := step(if slot in store then Some(store[slot]) else None);
            store, news, isOld, reply := store[slot := value], news + {slot}, true, IsValue(value);
            if slot in writers {
              var text := writers[slot](value);
              saved := saved[slot := text];
              browser.Save(slot, text);
            }
          case AskToFill(slot, turn, value) =>
            if slot in turns && turns[slot] == turn { store, news, isOld := store[slot := value], news + {slot}, true; }
          case AskToReload(slot) =>
            turns, isOld := turns - {slot}, true;
          case AskToGo(to) =>
            var there := browser.Went(Resolved(to, path));
            if there != path { path, isOld := there, true; }
          case _ =>
            browser.Ask(this, left);
            return;
        }
        left := left.next(reply);
      }
      if left.state.Stopped? { browser.Complain(left.state.message); }
    }
  }


  // The browser that this runs in, and the element where the page goes.
  method {:extern "Plus.UiExterns", "NewBrowser"} {:axiom} NewBrowser(place: string) returns (browser: Browser)
    ensures fresh(browser) && browser.dom == Changes.DomText("")
  // Tells the page what the user does.
  method {:extern "Plus.UiExterns", "Begin"} Begin(page: Page, place: string)
  method {:extern "Plus.UiExterns", "Address"} Address() returns (path: string)
  method {:extern "Plus.UiExterns", "AllSaved"} AllSaved() returns (saved: map<string, string>)

  // Shows the view in the element that this selects.
  method Start(view: Hooks -> Html, place: string := "#app")
    decreases *
  {
    var browser := NewBrowser(place);
    var path := Address();
    var saved := AllSaved();
    var page := new Page(view, browser, path, saved);
    page.Settle();
    Begin(page, place);
  }
}
