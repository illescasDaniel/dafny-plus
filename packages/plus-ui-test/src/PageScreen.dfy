// Plus.PageScreen: a page without a browser. It keeps the elements that the view returned, and does what a browser does with them, but for layout and what
// else only a browser knows. Which events come when, was looked up in Chromium; the tests of this package run in it as well.
module Plus.PageScreen {
  import opened Std.Wrappers
  import opened Ui
  import opened UiPage
  import opened PageStage
  import opened PageRules
  import Seen
  import H = Html
  import Changes = UiChanges
  import Text
  import Url

  // ---------------------------------------------------------------- which element is which

  // The elements of a document, each with a name of its own that it keeps as long as it is there: which change of the page made it, and where.
  datatype Thing = Thing(id: Id, children: seq<Thing>)
  datatype Id = Id(change: nat, path: Seen.Path)

  function Made(node: H.Node<Do>, id: Id): Thing {
    Thing(id, if node.Text? then [] else seq(|node.children|, i requires 0 <= i < |node.children| => Made(node.children[i], Id(id.change, id.path + [i]))))
  }

  // A path as a browser writes it in the address: "/a b?who='é'" is "/a%20b?who=%27%C3%A9%27". A ? or a # without anything behind it is left out.
  function Written(path: string): string {
    var end, all := |Before(path, "?#", 0)|, |Before(path, "#", 0)|;
    Escaped(path[..end], "\"<>^`{}") + (if end + 1 < all then Escaped(path[end..all], "\"<>'") else "") + (if all + 1 < |path| then Escaped(path[all..], "\"<>`") else "")
  }

  function Escaped(text: string, those: string): string {
    if forall c <- text :: ' ' < c <= '~' && c !in those then text
    else Text.Join(seq(|text|, i requires 0 <= i < |text| => if ' ' < text[i] <= '~' && text[i] !in those then [text[i]] else Url.PercentEncode([text[i]])), "")
  }

  // As UiChanges.Apply, which says what a browser does with a patch.
  function Changed(patch: Changes.Patch<Do>, it: Thing, now: nat, at: Seen.Path): Thing
    decreases patch
  {
    match patch
    case Same => it
    case Say(_) => it
    case Replace(node) => Made(node, Id(now, at))
    case Update(_, _, children) => it.(children := AllChanged(children, it.children, now, at))
  }

  function AllChanged(children: Changes.Children<Do>, to: seq<Thing>, now: nat, at: Seen.Path): seq<Thing>
    decreases children
  {
    match children
    case InPlace(changes) => SomeChanged(children, |changes|, to, now, at, |to|, 0)
    case Rebuilt(changes, front, items, back) =>
      if front + back > |to| then to
      else
        var there := SomeChanged(children, |changes|, to, now, at, front, front + |items| + back - |to|);
        there[..front]
        + seq(|items|, i requires 0 <= i < |items| =>
            match items[i]
            case New(node) => Made(node, Id(now, at + [front + i]))
            case Old(index, patch, _) => if front + index < |to| then Changed(patch, to[front + index], now, at + [front + i]) else Thing(Id(now, at + [front + i]), []))
        + there[|to| - back..]
  }

  // The first n changes. Those after `front` are further on when all is done, by `more`.
  function SomeChanged(children: Changes.Children<Do>, n: nat, to: seq<Thing>, now: nat, at: Seen.Path, front: nat, more: int): (r: seq<Thing>)
    requires n <= |children.changes|
    ensures |r| == |to|
    decreases children, n
  {
    if n == 0 then to
    else
      var last := children.changes[n - 1];
      var before := SomeChanged(children, n - 1, to, now, at, front, more);
      var place := if last.index < front || last.index + more < 0 then last.index else last.index + more;
      if last.index < |to| then before[last.index := Changed(last.patch, to[last.index], now, at + [place])] else before
  }

  // Where it is now.
  function PlaceOf(it: Thing, id: Id): Option<Seen.Path>
    decreases it, 1, 0
  {
    if it.id == id then Some([]) else PlaceIn(it, id, 0)
  }

  function PlaceIn(it: Thing, id: Id, i: nat): Option<Seen.Path>
    requires i <= |it.children|
    decreases it, 0, |it.children| - i
  {
    if i == |it.children| then None
    else match PlaceOf(it.children[i], id)
      case Some(path) => Some([i as nat] + path)
      case None => PlaceIn(it, id, i + 1)
  }

  function IdAt(it: Thing, path: Seen.Path): Id {
    if path == [] || path[0] >= |it.children| then it.id else IdAt(it.children[path[0]], path[1..])
  }

  // Those that listen to "show" and were made after this change.
  function Newcomers(node: H.Node<Do>, it: Thing, since: nat, at: Seen.Path): seq<Seen.Path>
    decreases node, 0
  {
    if node.Text? then []
    else (if it.id.change > since && In(node.listeners, "show", 0).Some? then [at] else []) + NewcomersIn(node, it, since, at, 0)
  }

  function NewcomersIn(node: H.Node<Do>, it: Thing, since: nat, at: Seen.Path, i: nat): seq<Seen.Path>
    requires node.Tag? && i <= |node.children|
    decreases node, 0, |node.children| - i
  {
    if i >= |node.children| || i >= |it.children| then []
    else Newcomers(node.children[i], it.children[i], since, at + [i]) + NewcomersIn(node, it, since, at, i + 1)
  }

  // ---------------------------------------------------------------- the other side of the page

  // Remembers what the page asks for, and answers what it knows.
  class Pretend extends Browser {
    var answers: map<(string, string), PageStage.Reply>
    var program: map<string, Result<string, string>>
    // None: it has begun and does not end.
    var scripts: map<string, Option<Result<string, string>>>
    var ready: seq<(Do, Ui.Reply)>
    // All that was asked, and what of it nobody answered yet.
    var heard: seq<Asked>
    var asked: seq<(Do, Question)>
    var waiting: seq<(int, Do)>
    var wants: seq<Want>
    // When each of them is to run again, by its slot, and after how long.
    var due: map<string, (int, nat)>
    var time: int
    var saved: map<string, string>
    // The addresses, for back and forward, and which one this is. Each is one of a document: going to one of another document loads the page again.
    var visited: seq<(string, nat)>
    var current: nat
    var document: nat
    // The elements, and how often they changed. `seen`: until then, all heard that they are shown.
    var things: Thing
    var changes: nat
    var seen: nat
    // The one that gets the keys, and the id of the one that the page wants to have them next.
    var focus: Option<Id>
    var next: string
    var copied: string
    // What stopped, and nobody handled it.
    var problems: seq<string>

    constructor ()
      ensures dom == Changes.DomText("")
    {
      answers, program, scripts, ready, heard, asked, waiting, wants, due, time := map[], map[], map[], [], [], [], [], [], map[], 0;
      saved, visited, current, document, copied, problems := map[], [], 0, 0, "", [];
      things, changes, seen, focus, next := Thing(Id(0, []), []), 0, 0, None, "";
      dom := Changes.DomText("");
    }

    // As the page is loaded again: what it was waiting for is forgotten.
    constructor After(before: Pretend)
      ensures dom == Changes.DomText("")
    {
      answers, program, scripts, heard, time, saved, visited, current, document
        := before.answers, before.program, before.scripts, before.heard, before.time, before.saved, before.visited, before.current, before.document;
      ready, asked, waiting, wants, due, copied, problems := [], [], [], [], map[], before.copied, before.problems;
      things, changes, seen, focus, next := Thing(Id(0, []), []), 0, 0, None, "";
      dom := Changes.DomText("");
    }

    method Change(patch: Changes.Patch<Do>)
      modifies this
      ensures dom == Changes.Apply(patch, old(dom))
    {
      dom := Changes.Apply(patch, dom);
      changes := changes + 1;
      things := Changed(patch, things, changes, []);
    }

    method Ask(page: Page, task: Do)
      requires task.state.Asking?
      modifies this
      ensures dom == old(dom)
    {
      match task.state.question {
        case AskServer(Request(verb, to, headers, body)) =>
          // From the root of the server, as a browser says it.
          var url := if IsHere(to) then Resolved(to, page.path) else to;
          heard := heard + [Asked(verb, url, body.GetOr(""))];
          var reply := AnswerTo(verb, url);
          if reply.Some? { ready := ready + [(task, Said(reply.value))]; } else { asked := asked + [(task, AskServer(Request(verb, url, headers, body)))]; }
        case AskProgram(name, input) =>
          heard := heard + [Asked("", name, input)];
          if name in program { ready := ready + [(task, Returned(program[name]))]; } else { asked := asked + [(task, task.state.question)]; }
        case AskScript(name, input) =>
          heard := heard + [Asked("script", name, input)];
          if name in scripts && scripts[name].None? { asked := asked + [(task, task.state.question)]; }
          else { ready := ready + [(task, if name in scripts then Returned(scripts[name].value) else Ui.Failed("there is no script " + name))]; }
        case AskToWait(milliseconds) => waiting := waiting + [(time + milliseconds, task)];
        case AskTime => ready := ready + [(task, IsTime(time))];
        case AskToFocus(id) => next := id; ready := ready + [(task, IsNothing)];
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
          case AskScript(name, _) => if name in scripts && scripts[name].Some? then Some(Returned(scripts[name].value)) else None
          case _ => None;
        if known.Some? { ready := ready + [(asked[i].0, known.value)]; } else { left := left + [asked[i]]; }
      }
      asked := left;
    }

    method Follow(page: Page, wants: seq<Want>)
      modifies this
      ensures dom == old(dom)
    {
      var next: map<string, (int, nat)> := map[];
      for i := 0 to |wants|
        invariant dom == old(dom)
      {
        var want := wants[i];
        if want.ToRepeat? { next := next[want.slot := if want.slot in due && due[want.slot].1 == want.milliseconds then due[want.slot] else (time + want.milliseconds, want.milliseconds)]; }
      }
      this.wants, due := wants, next;
    }

    method Save(slot: string, text: string)
      modifies this
      ensures dom == old(dom)
    {
      saved := saved[slot := text];
    }

    method Went(path: string) returns (now: string)
      modifies this
      ensures dom == old(dom)
    {
      now := Written(path);
      if current >= |visited| || visited[current].0 != now { Enter(now, document); }
    }

    // To this address, in this document. The addresses that were further on are gone.
    method Enter(path: string, document: nat)
      modifies this
      ensures dom == old(dom)
    {
      if current < |visited| && visited[current].0 == path { visited := visited[current := (path, document)]; }
      else {
        visited := (if current < |visited| then visited[..current + 1] else visited) + [(path, document)];
        current := |visited| - 1;
      }
      this.document := document;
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

  // `typed`: what somebody wrote and the view did not take yet, and what the view said then. It is there until the view says something else.
  function SeenOf(node: H.Node<Do>, it: Thing, typed: map<Id, (string, string)>): Seen.Seen {
    match node
    case Text(text) => Seen.Letters(text)
    case Tag(name, _, attributes, _, children) =>
      var value := Property(attributes, "value");
      Seen.Element(name, Plain(attributes), if it.id in typed && typed[it.id].1 == value then typed[it.id].0 else value, Property(attributes, "checked") == "true", true, false,
                   seq(|children|, i requires 0 <= i < |children| => SeenOf(children[i], if i < |it.children| then it.children[i] else it, typed)))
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

  function At(node: H.Node<Do>, path: seq<nat>): H.Node<Do> {
    if path == [] || node.Text? || path[0] >= |node.children| then node else At(node.children[path[0]], path[1..])
  }

  // Does the view say what is in this field?
  predicate IsHeld(node: H.Node<Do>) { node.Tag? && exists a <- node.attributes :: a.Property? && a.name == "value" }

  // Another place of the same document, which is not loaded for it.
  predicate IsInside(path: string, from: string) { '#' in path && Before(path, "#", 0) == Before(from, "#", 0) }

  // ---------------------------------------------------------------- the page

  class Screen extends Stage {
    const view: Hooks -> Html
    var page: Page
    var browser: Pretend
    var isOpen: bool
    // What was written, see SeenOf; and in the field with the focus: was something, since it told of a change, and what was in it then?
    var typed: map<Id, (string, string)>
    var isEdited: bool
    var textThen: string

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
      page, browser, isOpen, typed, isEdited, textThen := made, other, false, map[], false, "";
      Parts := {this, made, other};
    }

    // What there is now, as somebody sees it.
    function Now(): Seen.Seen
      reads this, page, browser
    {
      SeenOf(page.shown, browser.things, typed)
    }

    function Place(id: Id): Option<Seen.Path>
      reads this, browser
    {
      PlaceOf(browser.things, id)
    }

    method See(styles: seq<string> := []) returns (r: Result<Look, string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      return Success(Look(Now(), page.path, browser.heard, browser.problems));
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
      page, browser, isOpen, typed, isEdited, textThen := made, other, true, map[], false, "";
      Parts := Parts + {made, other};
      Go();
    }

    // Until all is shown, and those that are new know it.
    method Settle()
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      page.Settle();
      while true
        invariant Valid() && Parts == old(Parts)
        decreases *
      {
        var news := Newcomers(page.shown, browser.things, browser.seen, []);
        browser.seen := browser.changes;
        if news == [] { return; }
        for i := 0 to |news|
          invariant Valid() && Parts == old(Parts)
        {
          var _ := page.Happened(news[i], "show", H.Event());
        }
        page.Settle();
      }
    }

    // Until all is answered that can be.
    method Go()
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      Settle();
      while browser.ready != [] || browser.next != ""
        invariant Valid() && Parts == old(Parts)
        decreases *
      {
        if browser.next != "" {
          var name, all := browser.next, Now();
          browser.next := "";
          var it := Seen.FirstPath(all, (node: Seen.Seen) => TakesFocus(node) && node.Attribute("id") == Some(name));
          if it.Some? && !Seen.IsOffAt(all, it.value) { var _ := Focus(Some(IdAt(browser.things, it.value))); }
        } else {
          var (task, reply) := browser.ready[0];
          browser.ready := browser.ready[1..];
          page.Answered(task, reply);
          Settle();
        }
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
        case ToOpen(address) =>
          var path := Written(address);
          var from := if browser.current < |browser.visited| then browser.visited[browser.current].0 else "";
          browser.Enter(path, if from != "" && IsInside(path, from) then browser.document else browser.document + 1);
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
        case ToAnswerScript(name, answer) =>
          browser.scripts := browser.scripts[name := answer];
          browser.Serve();
          if isOpen { Go(); }
        case ToSave(name, text) => browser.saved := browser.saved[name := text];
        case ToBe(now) => browser.time := now;
        case ToClick(at) => r := Click(at);
        case ToType(at, text) => r := Type(at, text);
        case ToChoose(at, value) => r := Choose(at, value);
        case ToTick(at, on) =>
          var it := Seen.At(Now(), at);
          if !Seen.IsTickBox(it) || it.isTicked == on { return; }
          var id := IdAt(browser.things, at);
          var _ :- Click(at);
          var place := Place(id);
          if place.Some? && Seen.IsTickBox(Seen.At(Now(), place.value)) && Seen.At(Now(), place.value).isTicked != on {
            return Failure("it does not stay so: the view says that it is " + if on then "not ticked" else "ticked");
          }
        case ToPress(at, key) => r := Press(at, key);
        case ToLeave(at) =>
          if browser.focus != Some(IdAt(browser.things, at)) { return Failure("nobody is in it, so nobody can leave it"); }
          var _ := Focus(None);
          Go();
        case ToPointAt(_) => r := Failure("a mouse needs a browser");
        case ToSize(_, _) | ToPrefer(_) | ToBeIn(_) => r := Failure("this needs a browser");
      }
    }

    method Visit(which: nat)
      requires Valid() && which < |browser.visited|
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var (path, document) := browser.visited[which];
      browser.current := which;
      if document == browser.document {
        page.Moved(path);
        Go();
      } else {
        browser.document := document;
        Load(path);
      }
    }

    // ---- events

    // Tells the page, and then the window, where most events go as well. `on` and `text` instead of what the field has.
    method Tell(id: Id, event: string, key: string := "", on: Option<bool> := None, text: Option<string> := None) returns (isHeard: bool, instead: bool)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      isHeard, instead := false, false;
      var path := Place(id);
      if path.None? { return; }
      var node := Seen.At(Now(), path.value);
      var value := if text.Some? then text.value else if node.Element? then node.value else "";
      var more := H.Event(text := value, ticked := if on.Some? then on.value else node.Element? && node.isTicked, key := key);
      if Find(page.shown, path.value, event).Some? {
        instead := page.Happened(path.value, event, more);
        isHeard := true;
        Settle();
      }
      if event !in ["focus", "blur"] {
        var there := ToWindow(event, more);
        isHeard := isHeard || there;
      }
    }

    // The window hears it, see use.On.
    method ToWindow(event: string, more: Event) returns (isHeard: bool)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      var wants := browser.wants;
      isHeard := false;
      for i := 0 to |wants|
        invariant Valid() && Parts == old(Parts)
      {
        if wants[i].ToHear? && wants[i].event == event {
          page.Perform(wants[i].run(more));
          isHeard := true;
        }
      }
      if isHeard { Settle(); }
    }

    // Somebody has written all that they want in the field with the focus.
    method Finish() returns (isHeard: bool)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      if browser.focus.None? || !isEdited { return false; }
      var id := browser.focus.value;
      var path := Place(id);
      isEdited := false;
      if path.None? { return false; }
      var node := Seen.At(Now(), path.value);
      if !Seen.IsForText(node) || node.value == textThen { return false; }
      textThen := node.value;
      var instead;
      isHeard, instead := Tell(id, "change");
      LetGo(id);
    }

    // From now on the field has what the view says, if it says something.
    method LetGo(id: Id)
      requires Valid()
      modifies this
      ensures Valid() && Parts == old(Parts) && page == old(page) && browser == old(browser)
    {
      var path := Place(id);
      if path.None? || IsHeld(At(page.shown, path.value)) { typed := typed - {id}; }
    }

    // The keys go to this one now, or to none.
    method Focus(to: Option<Id>) returns (isHeard: bool)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      isHeard := false;
      if browser.focus == to { return; }
      if browser.focus.Some? {
        var last := browser.focus.value;
        isHeard := Finish();
        browser.focus := None;
        var left, _ := Tell(last, "blur");
        var out, _ := Tell(last, "focusout");
        isHeard := isHeard || left || out;
      }
      if to.None? { return; }
      var path := Place(to.value);
      if path.None? { return; }
      var node := Seen.At(Now(), path.value);
      browser.focus, isEdited, textThen := to, false, if node.Element? then node.value else "";
      var came, _ := Tell(to.value, "focus");
      var into, _ := Tell(to.value, "focusin");
      isHeard := isHeard || came || into;
    }

    // ---- what somebody does

    method Click(at: Seen.Path) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var all, id := Now(), IdAt(browser.things, at);
      // The mouse goes down: the focus moves, and what had it hears that.
      var to := Outwards(all, at, TakesFocus);
      var isHeard := Focus(if to.Some? then Some(IdAt(browser.things, to.value)) else None);
      if Place(id).None? { return Failure("it is gone as soon as the field before it loses the focus, so the click does not reach it"); }
      var isDone :- Activate(id);
      if !isHeard && !isDone { return Failure("nothing happens then: nobody listens to a click there"); }
      Go();
      return Success(());
    }

    // The click itself, and what a browser does then. Does anything happen?
    method Activate(id: Id) returns (r: Result<bool, string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var before := Place(id);
      if before.None? { return Success(false); }
      var node := Seen.At(Now(), before.value);
      var isBox := Seen.IsTickBox(node) && node.Element?;
      var on := isBox && (Seen.Role(node) == "radio" || !node.isTicked);
      var isHeard, instead := Tell(id, "click", on := if isBox then Some(on) else None);
      var path := Place(id);
      if instead || path.None? { return Success(isHeard); }
      if isBox {
        // A round one that is on stays so, and says nothing.
        if node.isTicked == on { return Success(true); }
        var _, _ := Tell(id, "input", on := Some(on));
        var _, _ := Tell(id, "change", on := Some(on));
        return Success(true);
      }
      var all := Now();
      var button := Outwards(all, path.value, Seen.IsForClicks);
      if button.Some? {
        var it := Seen.At(all, button.value);
        if Submits(it) {
          var form := Outwards(all, button.value, IsForm);
          if form.None? { return Success(isHeard); }
          r := Send(form.value, it.Has("formnovalidate"));
          return;
        }
        if !IsAnchor(it) { return Success(isHeard); }
        var to := it.Attribute("href").GetOr("");
        if !IsHere(to) || it.Has("target") { return Failure("this link leaves the page, to " + to + ", which needs a browser"); }
        var there := Resolved(to, page.path);
        if IsInside(there, page.path) {
          there := browser.Went(there);
          page.Moved(there);
          Settle();
        } else {
          browser.Enter(Written(there), browser.document + 1);
          Load(Written(there));
        }
        return Success(true);
      }
      var field := Seen.LabelFor(all, path.value);
      if field.Some? {
        // The words of a label: another click, on its field.
        if Seen.IsOffAt(all, field.value) { return Success(isHeard); }
        var other := IdAt(browser.things, field.value);
        var _ := Focus(Some(other));
        var isDone :- Activate(other);
        return Success(isHeard || isDone);
      }
      // A field gets the keys.
      return Success(isHeard || Seen.IsField(node));
    }

    // Sends this form, unless a field stops it: then that one gets the focus, as in a browser.
    method Send(form: Seen.Path, isAnyway: bool) returns (r: Result<bool, string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var it := Seen.At(Now(), form);
      if !isAnyway && !it.Has("novalidate") {
        var stop :- Stops(it, Seen.AllPaths(it, Seen.IsField));
        if stop.Some? {
          var _ := Focus(Some(IdAt(browser.things, form + stop.value)));
          return Success(true);
        }
      }
      var isHeard, _ := Tell(IdAt(browser.things, form), "submit");
      return if isHeard then Success(true) else Failure("the form has no OnSubmit: a browser sends it to the server and leaves the page");
    }

    method Type(at: Seen.Path, text: string) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      var id := IdAt(browser.things, at);
      var _ := Focus(Some(id));
      var path := Place(id);
      if path.None? { return Failure("it is gone as soon as it has the focus"); }
      var node := Seen.At(Now(), path.value);
      if !node.Element? { return Failure("it takes no letters"); }
      var written := Taken(node, text);
      // Taking nothing away is no event.
      if written == "" && node.value == "" { Go(); return Success(()); }
      typed, isEdited := typed[id := (written, Property(AttributesAt(path.value), "value"))], true;
      var isHeard, _ := Tell(id, "input");
      if isHeard { LetGo(id); }
      if IsPicked(node) { var _ := Finish(); }
      Go();
      return Success(());
    }

    function AttributesAt(path: Seen.Path): seq<H.Attribute>
      reads this, page
    {
      var node := At(page.shown, path);
      if node.Tag? then node.attributes else []
    }

    method Choose(at: Seen.Path, value: string) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      var id := IdAt(browser.things, at);
      typed := typed[id := (value, Property(AttributesAt(at), "value"))];
      var first, _ := Tell(id, "input", text := Some(value));
      var second, _ := Tell(id, "change", text := Some(value));
      LetGo(id);
      if !first && !second && id !in typed { return Failure("nothing happens then: nobody listens to change"); }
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
      if key == "Tab" { return Failure("where Tab goes needs a browser; without one there is Leave, for the field that somebody is in"); }
      var id, node := IdAt(browser.things, at), Seen.At(Now(), at);
      var isHeard := Focus(Some(id));
      var down, instead := Tell(id, "keydown", key);
      isHeard := isHeard || down;
      if !instead && Place(id).Some? {
        if key == "Enter" && SendsWithEnter(node) {
          var _ :- Enter(id);
        } else if (key == "Enter" && Seen.IsForClicks(node)) || (key == " " && (Seen.Role(node) == "button" || Seen.IsTickBox(node))) {
          var isDone :- Activate(id);
          isHeard := isHeard || isDone;
        }
      }
      if browser.focus.Some? {
        var up, _ := Tell(browser.focus.value, "keyup", key);
        isHeard := isHeard || up;
      }
      if !isHeard && !Seen.IsField(node) { return Failure("nothing happens then: nobody listens to the keys there"); }
      Go();
      return Success(());
    }

    // Enter in a field: it is done, and its form is sent by its first button. Without one, only from a line of text, and when that is the only one.
    method Enter(id: Id) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && fresh(Parts - old(Parts))
      decreases *
    {
      r := Success(());
      var _ := Finish();
      var path := Place(id);
      if path.None? { return; }
      var all := Now();
      var form := Outwards(all, path.value, IsForm);
      if form.None? { return; }
      var it := Seen.At(all, form.value);
      var button := Seen.FirstPath(it, Submits);
      if button.None? {
        if IsLine(Seen.At(all, path.value)) && |Seen.AllPaths(it, IsLine)| <= 1 { var _ :- Send(form.value, false); }
      } else if !Seen.IsOffAt(it, button.value) {
        var _ :- Activate(IdAt(browser.things, form.value + button.value));
      }
    }

    method Hear(event: string) returns (r: Result<(), string>)
      requires Valid()
      modifies Parts
      ensures Valid() && Parts == old(Parts)
      decreases *
    {
      var isHeard := ToWindow(event, H.Event());
      if !isHeard { return Failure("nothing happens then: the page does not listen to " + event); }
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
          if want.ToRepeat? && want.slot in browser.due && browser.due[want.slot].0 < next { next, at, slot := browser.due[want.slot].0, -1, want.slot; }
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
              browser.due := browser.due[slot := (next + (if want.milliseconds == 0 then 1 else want.milliseconds), want.milliseconds)];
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
