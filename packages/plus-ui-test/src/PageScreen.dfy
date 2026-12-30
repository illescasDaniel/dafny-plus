// Plus.PageScreen: a page without a browser. It keeps the elements that the view returned, and does what a browser does with them, but for layout, focus and
// what only a browser knows.
module Plus.PageScreen {
  import opened Std.Wrappers
  import opened Ui
  import opened UiPage
  import opened PageStage
  import Seen
  import H = Html
  import Changes = UiChanges
  import Text

  // ---------------------------------------------------------------- the other side of the page

  // Remembers what the page asks for, and answers what it knows.
  class Pretend extends Browser {
    var answers: map<(string, string), PageStage.Reply>
    var program: map<string, Result<string, string>>
    var ready: seq<(Do, Ui.Reply)>
    // All that was asked, and what of it nobody answered yet.
    var heard: seq<Asked>
    var asked: seq<(Do, Question)>
    var waiting: seq<(int, Do)>
    var wants: seq<Want>
    // When each of them is to run again, by its slot.
    var due: map<string, int>
    var time: int
    var saved: map<string, string>
    // The addresses, for back and forward, and which one this is.
    var visited: seq<string>
    var current: nat
    var focused: string
    var copied: string
    // What stopped, and nobody handled it.
    var problems: seq<string>

    constructor ()
      ensures dom == Changes.DomText("")
    {
      answers, program, ready, heard, asked, waiting, wants, due, time := map[], map[], [], [], [], [], [], map[], 0;
      saved, visited, current, focused, copied, problems := map[], [], 0, "", "", [];
      dom := Changes.DomText("");
    }

    // As the page is loaded again: what it was waiting for is forgotten.
    constructor After(before: Pretend)
      ensures dom == Changes.DomText("")
    {
      answers, program, heard, time, saved, visited, current := before.answers, before.program, before.heard, before.time, before.saved, before.visited, before.current;
      ready, asked, waiting, wants, due, focused, copied, problems := [], [], [], [], map[], "", before.copied, before.problems;
      dom := Changes.DomText("");
    }

    method Change(patch: Changes.Patch<Do>)
      modifies this
      ensures dom == Changes.Apply(patch, old(dom))
    {
      dom := Changes.Apply(patch, dom);
    }

    method Ask(page: Page, task: Do)
      requires task.state.Asking?
      modifies this
      ensures dom == old(dom)
    {
      match task.state.question {
        case AskServer(Request(verb, url, _, body)) =>
          heard := heard + [Asked(verb, url, body.GetOr(""))];
          var reply := AnswerTo(verb, url);
          if reply.Some? { ready := ready + [(task, Said(reply.value))]; } else { asked := asked + [(task, task.state.question)]; }
        case AskProgram(name, input) =>
          heard := heard + [Asked("", name, input)];
          if name in program { ready := ready + [(task, Returned(program[name]))]; } else { asked := asked + [(task, task.state.question)]; }
        case AskToWait(milliseconds) => waiting := waiting + [(time + milliseconds, task)];
        case AskTime => ready := ready + [(task, IsTime(time))];
        case AskToFocus(id) => focused := id; ready := ready + [(task, IsNothing)];
        case AskToCopy(text) => copied := text; ready := ready + [(task, IsNothing)];
        case _ => ready := ready + [(task, IsNothing)];
      }
    }

    function AnswerTo(verb: string, url: string): Option<PageStage.Reply>
      reads this
    {
      if (verb, url) in answers then Some(answers[(verb, url)]) else if ("", url) in answers then Some(answers[("", url)]) else None
    }

    // What was asked and has an answer now gets it.
    method Serve()
      modifies this
      ensures dom == old(dom)
    {
      var left := [];
      for i := 0 to |asked|
        invariant dom == old(dom) && asked == old(asked)
      {
        var known := match asked[i].1
          case AskServer(request) => (match AnswerTo(request.verb, request.url) case Some(reply) => Some(Said(reply)) case None => None)
          case AskProgram(name, _) => if name in program then Some(Returned(program[name])) else None
          case _ => None;
        if known.Some? { ready := ready + [(asked[i].0, known.value)]; } else { left := left + [asked[i]]; }
      }
      asked := left;
    }

    method Follow(page: Page, wants: seq<Want>)
      modifies this
      ensures dom == old(dom)
    {
      var next: map<string, int> := map[];
      for i := 0 to |wants|
        invariant dom == old(dom)
      {
        var want := wants[i];
        if want.ToRepeat? { next := next[want.slot := if want.slot in due then due[want.slot] else time + want.milliseconds]; }
      }
      this.wants, due := wants, next;
    }

    method Save(slot: string, text: string)
      modifies this
      ensures dom == old(dom)
    {
      saved := saved[slot := text];
    }

    method Went(path: string)
      modifies this
      ensures dom == old(dom)
    {
      if current >= |visited| || visited[current] != path {
        visited := (if current < |visited| then visited[..current + 1] else visited) + [path];
        current := |visited| - 1;
      }
    }

    method Complain(message: string)
      modifies this
      ensures dom == old(dom)
    {
      problems := problems + [message];
    }
  }

  function Said(reply: PageStage.Reply): Ui.Reply { if reply.status == 0 then Failed("no connection") else IsAnswer(Answer(reply.status, reply.body)) }
  function Returned(answer: Result<string, string>): Ui.Reply { match answer case Success(json) => IsText(json) case Failure(message) => Failed(message) }

  // ---------------------------------------------------------------- what is there

  function SeenOf(node: H.Node<Do>): Seen.Seen {
    match node
    case Text(text) => Seen.Letters(text)
    case Tag(name, _, attributes, _, children) =>
      Seen.Element(name, Plain(attributes), Property(attributes, "value"), Property(attributes, "checked") == "true", true, false,
                   seq(|children|, i requires 0 <= i < |children| => SeenOf(children[i])))
  }

  function Plain(attributes: seq<H.Attribute>): seq<(string, string)> {
    if attributes == [] then []
    else
      (match attributes[0]
       case Attribute(name, value) => [(name, value)]
       case Flag(name, on) => if on then [(name, "")] else []
       case _ => []) + Plain(attributes[1..])
  }

  function Property(attributes: seq<H.Attribute>, name: string): string {
    if attributes == [] then ""
    else if attributes[0].Property? && attributes[0].name == name then attributes[0].value
    else Property(attributes[1..], name)
  }

  // ---------------------------------------------------------------- what a browser does by itself

  function At(node: H.Node<Do>, path: seq<nat>): H.Node<Do> {
    if path == [] || node.Text? || path[0] >= |node.children| then node else At(node.children[path[0]], path[1..])
  }

  // From this element outwards, the first one that is it.
  function Outwards(root: Seen.Seen, path: Seen.Path, isIt: Seen.Seen -> bool): Option<Seen.Path>
    decreases |path|
  {
    if isIt(Seen.At(root, path)) then Some(path) else if path == [] then None else Outwards(root, path[..|path| - 1], isIt)
  }

  predicate IsForm(node: Seen.Seen) { node.Element? && node.name == "form" }
  predicate IsAnchor(node: Seen.Seen) { node.Element? && node.name == "a" && node.Has("href") }
  // A button that sends its form.
  predicate Submits(node: Seen.Seen) {
    node.Element? && ((node.name == "button" && node.Attribute("type").GetOr("submit") == "submit") || (node.name == "input" && node.Attribute("type") in {Some("submit"), Some("image")}))
  }

  // The box that a click there ticks: it is that box, or is in the label of one.
  function BoxOf(root: Seen.Seen, path: Seen.Path): Option<Seen.Path> {
    if Seen.IsTickBox(Seen.At(root, path)) then Some(path)
    else match Seen.LabelFor(root, path)
      case Some(field) => if Seen.IsTickBox(Seen.At(root, field)) then Some(field) else None
      case None => None
  }

  // ---------------------------------------------------------------- the page

  class Screen extends Stage {
    const view: Hooks -> Html
    var page: Page
    var browser: Pretend
    var isOpen: bool

    ghost predicate Valid()
      reads this, Parts
      ensures Valid() ==> this in Parts
    {
      && this in Parts && page in Parts && browser in Parts
      && page.browser == browser && page.Valid() && this != page as object && this != browser as object
    }

    predicate IsBrowser() { false }

    constructor (view: Hooks -> Html)
      ensures Valid() && fresh(Parts)
    {
      this.view := view;
      var other := new Pretend();
      var made := new Page(view, other);
      page, browser, isOpen := made, other, false;
      Parts := {this, made, other};
    }

    method See() returns (r: Result<Look, string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      return Success(Look(SeenOf(page.shown), page.path, browser.heard, browser.problems));
    }

    method Close()
      requires Valid()
      modifies Parts
      decreases *
    {
    }

    // The page as it is when it is opened at this path.
    method Load(path: string)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var other := new Pretend.After(browser);
      var made := new Page(view, other, path, browser.saved);
      page, browser, isOpen := made, other, true;
      Parts := Parts + {made, other};
      Go();
    }

    // Until all is answered that can be.
    method Go()
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      page.Settle();
      while browser.ready != []
        invariant Valid() && Parts == old(Parts)
        decreases *
      {
        var (task, reply) := browser.ready[0];
        browser.ready := browser.ready[1..];
        page.Answered(task, reply);
        page.Settle();
      }
    }

    method Do(act: Act) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      r := Success(());
      match act {
        case ToOpen(path) =>
          browser.Went(path);
          Load(path);
        case ToReload => Load(page.path);
        case ToGoBack =>
          if browser.current == 0 || browser.current > |browser.visited| { return Failure("there is no page to go back to"); }
          Visit(browser.current - 1);
        case ToGoForward =>
          if browser.current + 1 >= |browser.visited| { return Failure("there is no page to go forward to"); }
          Visit(browser.current + 1);
        case ToPass(milliseconds) => Pass(milliseconds);
        case ToHear(event) => r := Hear(event);
        case ToAnswer(verb, url, reply) =>
          browser.answers := if reply.Some? then browser.answers[(verb, url) := reply.value] else browser.answers - {(verb, url)};
          browser.Serve();
          if isOpen { Go(); }
        case ToAnswerCall(name, answer) =>
          browser.program := if answer.Some? then browser.program[name := answer.value] else browser.program - {name};
          browser.Serve();
          if isOpen { Go(); }
        case ToSave(name, text) => browser.saved := browser.saved[name := text];
        case ToBe(now) => browser.time := now;
        case ToClick(at) => r := Click(at);
        case ToType(at, text) => r := Tell(at, ["input", "change"], H.Event(text := text));
        case ToChoose(at, value) => r := Tell(at, ["input", "change"], H.Event(text := value));
        case ToTick(at, on) =>
          var root := SeenOf(page.shown);
          if Seen.IsTickBox(Seen.At(root, at)) && Seen.At(root, at).Element? && Seen.At(root, at).isTicked != on { r := Click(at); }
        case ToPress(at, key) => r := Press(at, key);
        case ToPointAt(_) => r := Failure("a mouse needs a browser");
      }
    }

    method Visit(which: nat)
      requires Valid() && which < |browser.visited|
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      browser.current := which;
      page.Moved(browser.visited[which]);
      Go();
    }

    // Somebody listens to one of these events, here or around it, or it is an error.
    method Tell(at: Seen.Path, events: seq<string>, more: Event) returns (r: Result<(), string>)
      requires Valid() && |events| > 0
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      var heard := false;
      for i := 0 to |events|
        invariant Valid() && Parts == old(Parts)
      {
        if Find(page.shown, at, events[i]).Some? {
          var _ := page.Happened(at, events[i], more);
          heard := true;
        }
      }
      if !heard { return Failure("nothing happens then: nobody listens to " + events[|events| - 1]); }
      Go();
      return Success(());
    }

    method Click(at: Seen.Path) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var root := SeenOf(page.shown);
      var heard, instead := Find(page.shown, at, "click").Some?, false;
      if heard { instead := page.Happened(at, "click", H.Event()); }
      if !instead {
        var box := BoxOf(root, at);
        var button := Outwards(root, at, Submits);
        var link := Outwards(root, at, IsAnchor);
        if box.Some? {
          var it := Seen.At(root, box.value);
          var on := if Seen.Role(it) == "radio" then true else !(it.Element? && it.isTicked);
          if Find(page.shown, box.value, "change").Some? {
            var _ := page.Happened(box.value, "change", H.Event(ticked := on));
            heard := true;
          }
        } else if button.Some? && Find(page.shown, button.value, "submit").Some? {
          var _ := page.Happened(button.value, "submit", H.Event());
          heard := true;
        } else if link.Some? {
          var to := Seen.At(root, link.value).Attribute("href").GetOr("");
          if !IsHere(to) || Seen.At(root, link.value).Has("target") { return Failure("this link leaves the page, to " + to + ", which needs a browser"); }
          var there := Resolved(to, page.path);
          browser.Went(there);
          if Text.StartsWith(to, "#") { page.Moved(there); } else { Load(there); return Success(()); }
          heard := true;
        } else if Seen.IsField(Seen.At(root, at)) || Seen.LabelFor(root, at).Some? {
          heard := true;   // it gets the keys
        }
      }
      if !heard { return Failure("nothing happens then: nobody listens to a click there"); }
      Go();
      return Success(());
    }

    method Press(at: Seen.Path, key: string) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      if Text.Contains(key, "+") && |key| > 1 { return Failure("several keys at once need a browser"); }
      var root := SeenOf(page.shown);
      var it := Seen.At(root, at);
      var heard, instead := Find(page.shown, at, "keydown").Some?, false;
      if heard { instead := page.Happened(at, "keydown", H.Event(key := key)); }
      if instead { Go(); return Success(()); }
      if Seen.IsForClicks(it) && (key == "Enter" || (key == " " && Seen.Role(it) == "button")) { r := Click(at); return; }
      if key == " " && Seen.IsTickBox(it) { r := Click(at); return; }
      if key == "Enter" && Seen.IsForText(it) && it.name == "input" {
        // The first button of the form is pressed, unless it is off.
        var form := Outwards(root, at, IsForm);
        if form.Some? {
          var button := Seen.FirstPath(Seen.At(root, form.value), Submits);
          if button.Some? && Seen.At(root, form.value + button.value).IsOff() {
            if !heard { return Failure("nothing happens then: the button of the form is off"); }
          } else if Find(page.shown, at, "submit").Some? {
            var _ := page.Happened(at, "submit", H.Event());
            heard := true;
          }
        }
      }
      if !heard { return Failure("nothing happens then: nobody listens to the keys there"); }
      Go();
      return Success(());
    }

    // The window hears an event, see use.On.
    method Hear(event: string, more: Event := H.Event()) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      var wants, heard := browser.wants, false;
      for i := 0 to |wants|
        invariant Valid() && Parts == old(Parts)
      {
        if wants[i].ToHear? && wants[i].event == event {
          page.Perform(wants[i].run(more));
          heard := true;
        }
      }
      if !heard { return Failure("nothing happens then: the page does not listen to " + event); }
      Go();
      return Success(());
    }

    // Time passes: what waited goes on, and what repeats runs, in the right order.
    method Pass(milliseconds: nat)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      var end := browser.time + milliseconds;
      while true
        invariant Valid() && Parts == old(Parts)
        decreases *
      {
        var next, at, slot := end + 1, -1, "";
        for i := 0 to |browser.waiting|
          invariant -1 <= at < |browser.waiting|
        {
          if browser.waiting[i].0 < next { next, at := browser.waiting[i].0, i; }
        }
        for i := 0 to |browser.wants|
          invariant -1 <= at < |browser.waiting|
        {
          var want := browser.wants[i];
          if want.ToRepeat? && want.slot in browser.due && browser.due[want.slot] < next { next, at, slot := browser.due[want.slot], -1, want.slot; }
        }
        if next > end { break; }
        browser.time := next;
        if at >= 0 {
          var task := browser.waiting[at].1;
          browser.waiting := browser.waiting[..at] + browser.waiting[at + 1..];
          page.Answered(task, IsNothing);
        } else {
          for i := 0 to |browser.wants|
            invariant Valid() && Parts == old(Parts)
          {
            if i < |browser.wants| && browser.wants[i].slot == slot && browser.wants[i].ToRepeat? {
              var want := browser.wants[i];
              browser.due := browser.due[slot := next + (if want.milliseconds == 0 then 1 else want.milliseconds)];
              page.Perform(want.task);
              break;
            }
          }
        }
        Go();
      }
      browser.time := end;
    }
  }

  // An address of the same server.
  predicate IsHere(url: string) { !Text.StartsWith(url, "//") && !(exists i :: 0 <= i < |url| && url[i] == ':' && !(exists j :: 0 <= j < i && url[j] in "/?#")) }
}
