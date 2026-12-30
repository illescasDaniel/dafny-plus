// Plus.UiTest: pages in tests, without a browser. What it does to the page is what a user does: it clicks what it can read.
//
//   method {:test} Counts() decreases * {
//     var screen := new Screen(Counter);
//     screen.Click("Clicked 0 times");
//     expect screen.Text() == "Clicked 1 times";
//   }
module Plus.UiTest {
  import opened Std.Wrappers
  import opened Ui
  import opened UiPage
  import H = Html
  import Changes = UiChanges

  // The other side of a page: remembers what it is asked, and answers what it knows.
  class Pretend extends Browser {
    const answers: Request -> Option<Answer>
    const program: (string, string) -> Option<string>
    var ready: seq<(Do, Reply)>
    // Requests and calls that nobody answered yet.
    var asked: seq<(Do, Question)>
    var waiting: seq<(int, Do)>
    var wants: seq<Want>
    // When each of them is to run again, by its slot.
    var due: map<string, int>
    var time: int
    var saved: map<string, string>
    var focused: string
    var copied: string
    // What stopped, and nobody handled it.
    var problems: seq<string>

    constructor (answers: Request -> Option<Answer>, program: (string, string) -> Option<string>, saved: map<string, string>)
      ensures dom == Changes.DomText("")
    {
      this.answers, this.program, this.saved := answers, program, saved;
      ready, asked, waiting, wants, due, time, focused, copied, problems := [], [], [], [], map[], 0, "", "", [];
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
      match task.state.question
      case AskServer(request) =>
        var answer := answers(request);
        if answer.Some? { ready := ready + [(task, IsAnswer(answer.value))]; } else { asked := asked + [(task, task.state.question)]; }
      case AskProgram(name, input) =>
        var answer := program(name, input);
        if answer.Some? { ready := ready + [(task, IsText(answer.value))]; } else { asked := asked + [(task, task.state.question)]; }
      case AskToWait(milliseconds) => waiting := waiting + [(time + milliseconds, task)];
      case AskTime => ready := ready + [(task, IsTime(time))];
      case AskToFocus(id) => focused := id; ready := ready + [(task, IsNothing)];
      case AskToCopy(text) => copied := text; ready := ready + [(task, IsNothing)];
      case _ => ready := ready + [(task, IsNothing)];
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

    method Went(path: string) modifies this ensures dom == old(dom) {}

    method Complain(message: string)
      modifies this
      ensures dom == old(dom)
    {
      problems := problems + [message];
    }
  }

  // ---------------------------------------------------------------- to find something

  // "#id", or what can be read there: its words, its label, its hint, its name.
  predicate Matches(node: H.Node<Do>, what: string) {
    node.Tag? && (if |what| > 1 && what[0] == '#' then Says(node.attributes, "id", what[1..], 0)
                  else H.Words(node) == what || Says(node.attributes, "aria-label", what, 0) || Says(node.attributes, "placeholder", what, 0)
                       || Says(node.attributes, "title", what, 0) || Says(node.attributes, "name", what, 0))
  }

  predicate Says(attributes: seq<H.Attribute>, name: string, value: string, i: nat)
    requires i <= |attributes|
    decreases |attributes| - i
  {
    i < |attributes| && ((attributes[i].Attribute? && attributes[i].name == name && attributes[i].value == value) || Says(attributes, name, value, i + 1))
  }

  // The innermost element that is it, the first one on the page.
  function PathTo(node: H.Node<Do>, isIt: H.Node<Do> -> bool): Option<seq<nat>>
    decreases node, 1, 0
  {
    if node.Text? then None
    else
      var inside := PathIn(node, isIt, 0);
      if inside.Some? then inside else if isIt(node) then Some([]) else None
  }

  function PathIn(node: H.Node<Do>, isIt: H.Node<Do> -> bool, i: nat): Option<seq<nat>>
    requires node.Tag? && i <= |node.children|
    decreases node, 0, |node.children| - i
  {
    if i == |node.children| then None
    else match PathTo(node.children[i], isIt) case Some(path) => Some([i] + path) case None => PathIn(node, isIt, i + 1)
  }

  function At(node: H.Node<Do>, path: seq<nat>): H.Node<Do> {
    if path == [] || node.Text? || path[0] >= |node.children| then node else At(node.children[path[0]], path[1..])
  }

  predicate Listens(node: H.Node<Do>, event: string) { node.Tag? && In(node.listeners, event, 0).Some? }

  predicate IsOff(node: H.Node<Do>) { node.Tag? && exists a <- node.attributes :: a == H.Flag("disabled", true) }

  predicate IsTickBox(node: H.Node<Do>) {
    node.Tag? && node.name == "input" && (Says(node.attributes, "type", "checkbox", 0) || Says(node.attributes, "type", "radio", 0))
  }

  // The box that a click there ticks: it is that box, or is in the label of one.
  function TickedBy(shown: H.Node<Do>, path: seq<nat>): Option<seq<nat>> {
    var it := At(shown, path);
    if IsTickBox(it) then Some(path)
    else if it.Tag? && it.name == "label" then (match PathTo(it, IsTickBox) case Some(more) => Some(path + more) case None => None)
    else if path == [] then None
    else TickedBy(shown, path[..|path| - 1])
  }

  predicate IsTicked(node: H.Node<Do>) { node.Tag? && exists a <- node.attributes :: a == H.Property("checked", "true") }

  // ---------------------------------------------------------------- a page that a test uses

  class Screen {
    const page: Page
    const browser: Pretend

    ghost predicate Valid()
      reads this, page, browser
    {
      page.browser == browser && page.Valid() && this !in {page as object, browser as object}
    }

    // `answers` is the server, and `program` the functions of the desktop program: None for an answer that comes later, see Answer.
    constructor (view: Hooks -> Html, path: string := "/", saved: map<string, string> := map[],
                 answers: Request -> Option<Answer> := _ => None, program: (string, string) -> Option<string> := (_, _) => None)
      ensures Valid() && fresh(page) && fresh(browser)
      decreases *
    {
      var other := new Pretend(answers, program, saved);
      var made := new Page(view, other, path, saved);
      page, browser := made, other;
      new;
      Go();
    }

    // Until all is answered that can be.
    method Go()
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      page.Settle();
      while browser.ready != []
        invariant Valid()
        decreases *
      {
        var (task, reply) := browser.ready[0];
        browser.ready := browser.ready[1..];
        page.Answered(task, reply);
        page.Settle();
      }
    }

    // What can be read, with a space between the elements.
    method Text() returns (text: string) { text := H.Words(page.shown); }
    method Html() returns (html: string) { html := H.Render(page.shown); }
    // Is there an element that says this, or has this id?
    method Shows(what: string) returns (r: bool) { r := PathTo(page.shown, (node: H.Node<Do>) => Matches(node, what)).Some?; }

    // What is in the field.
    method ValueOf(what: string) returns (value: string) {
      var path := PathTo(page.shown, (node: H.Node<Do>) => Matches(node, what));
      expect path.Some?, "there is no " + what;
      var node := At(page.shown, path.value);
      value := "";
      if node.Tag? {
        for i := 0 to |node.attributes| { if node.attributes[i].Property? { value := node.attributes[i].value; } }
      }
    }

    method Click(what: string)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      Do("click", what, H.Event());
    }

    method Type(what: string, text: string)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      Do("input", what, H.Event(text := text));
    }

    method Choose(what: string, value: string)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      Do("change", what, H.Event(text := value));
    }

    method Tick(what: string, on: bool := true)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      Do("change", what, H.Event(ticked := on));
    }

    method Press(what: string, key: string)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      Do("keydown", what, H.Event(key := key));
    }

    // Any event, for the element or the first one inside of it that listens. The test fails when nobody does.
    method Do(event: string, what: string, more: Event)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      var shown := page.shown;
      var path := PathTo(shown, (node: H.Node<Do>) => Matches(node, what));
      expect path.Some?, "there is no \"" + what + "\" on the page: " + H.Words(shown);
      var it := At(shown, path.value);
      if IsOff(it) { return; }
      var heard := false;
      if Find(shown, path.value, event).Some? {
        var _ := page.Happened(path.value, event, more);
        heard := true;
      } else {
        var inside := PathTo(it, (node: H.Node<Do>) => Listens(node, event));
        if inside.Some? {
          var _ := page.Happened(path.value + inside.value, event, more);
          heard := true;
        }
      }
      if event == "click" {
        var box := TickedBy(shown, path.value);
        if box.Some? && Find(shown, box.value, "change").Some? {
          var _ := page.Happened(box.value, "change", more.(ticked := !IsTicked(At(shown, box.value))));
          heard := true;
        }
      }
      // The button of a form.
      if event == "click" && it.Tag? && it.name == "button" && !Says(it.attributes, "type", "button", 0) && Find(shown, path.value, "submit").Some? {
        var _ := page.Happened(path.value, "submit", more);
        heard := true;
      }
      expect heard, "nobody listens to " + event + " of \"" + what + "\"";
      Go();
    }

    // Time passes: what waited goes on, and what repeats runs, in the right order.
    method Pass(milliseconds: nat)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      var end := browser.time + milliseconds;
      while true
        invariant Valid()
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
            invariant Valid()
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

    // The window hears an event, see use.On.
    method Hear(event: string, more: Event := H.Event())
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      var wants := browser.wants;
      for i := 0 to |wants|
        invariant Valid()
      {
        if wants[i].ToHear? && wants[i].event == event { page.Perform(wants[i].run(more)); }
      }
      Go();
    }

    // The answer to the oldest request to this address that has none. Status 0: there is no connection.
    method Answer(url: string, status: nat := 200, body: string := "")
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      var asked := browser.asked;
      for i := 0 to |asked|
        invariant Valid()
      {
        if asked[i].1.AskServer? && asked[i].1.request.url == url {
          browser.asked := asked[..i] + asked[i + 1..];
          page.Answered(asked[i].0, if status == 0 then Failed("no connection") else IsAnswer(Ui.Answer(status, body)));
          Go();
          return;
        }
      }
      expect false, "nobody asked for " + url;
    }

    // The answer of the desktop program to the first call of this function: Success with JSON, or Failure with what it says.
    method AnswerCall(name: string, answer: Result<string, string>)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      var asked := browser.asked;
      for i := 0 to |asked|
        invariant Valid()
      {
        if asked[i].1.AskProgram? && asked[i].1.name == name {
          browser.asked := asked[..i] + asked[i + 1..];
          page.Answered(asked[i].0, match answer case Success(json) => IsText(json) case Failure(message) => Failed(message));
          Go();
          return;
        }
      }
      expect false, "nobody called " + name;
    }

    method Back(path: string)
      requires Valid()
      modifies page, browser
      ensures Valid()
      decreases *
    {
      page.Moved(path);
      Go();
    }
  }
}
