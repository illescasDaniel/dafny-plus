// Plus.Ui: web pages as functions. A view is a function of its state, and what it returns is what the page shows.
//
//   function Counter(use: Hooks): Html {
//     var count := use.State("count", 0);
//     Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
//   }
//
// `dafny-plus` makes the page of it. Plus.UiPage shows it, and Plus.PageTest tries it, without a browser or in one.
module Plus.Ui {
  import opened Std.Wrappers
  import H = Html
  import opened Css
  import Date
  import Format
  import Json
  import S = Schema

  type Event = H.Event

  // ---------------------------------------------------------------- tasks: what a click does, as a value

  // A codatatype with one constructor, for the reasons of Plus.Plans.
  codatatype Task<T> = Task(state: Progress<T>, next: Reply -> Task<T>)
  {
    // Goes on with what this ends in. After a Stop, nothing goes on.
    function Then<U>(after: T -> Task<U>): Task<U> {
      match state
      case Ended(value) => after(value)
      case Stopped(message) => Stop(message)
      case Asking(question) => Task(Asking(question), (reply: Reply) => next(reply).Then(after))
    }

    // Goes on with another task, whatever this one ends in.
    function And<U>(next: Task<U>): Task<U> { Then((_: T) => next) }

    // Ends in this value instead.
    function As<U>(value: U): Task<U> { Map((_: T) => value) }

    function Map<U>(make: T -> U): Task<U> {
      match state
      case Ended(value) => Done(make(value))
      case Stopped(message) => Stop(message)
      case Asking(question) => Task(Asking(question), (reply: Reply) => next(reply).Map(make))
    }

    // Goes on when this one stops, with why it did.
    function Else(after: string -> Task<T>): Task<T> {
      match state
      case Ended(value) => Done(value)
      case Stopped(message) => after(message)
      case Asking(question) => Task(Asking(question), (reply: Reply) => next(reply).Else(after))
    }
  }

  type Do = Task<()>

  datatype Progress<T> = Ended(value: T) | Stopped(message: string) | Asking(question: Question)

  function Done<T>(value: T): Task<T> { Task(Ended(value), (_: Reply) => Done(value)) }
  function Stop<T>(message: string): Task<T> { Task(Stopped(message), (_: Reply) => Stop(message)) }
  const Skip: Do := Done(())

  // Success, or why the task stopped.
  function Try<T>(task: Task<T>): Task<Result<T, string>> {
    match task.state
    case Ended(value) => Done(Success(value))
    case Stopped(message) => Done(Failure(message))
    case Asking(question) => Task(Asking(question), (reply: Reply) => Try(task.next(reply)))
  }

  // All of them, one after the other. By halves: so thousands of them are not thousands of calls within each other, for which a browser has no room.
  function All(tasks: seq<Do>): Do {
    if tasks == [] then Skip else if |tasks| == 1 then tasks[0]
    else
      var half := |tasks| / 2;
      All(tasks[..half]).And(All(tasks[half..]))
  }

  // What a task can ask for. Rather use the functions below, which know what the reply is.
  datatype Question =
    | AskToChange(slot: string, step: Option<Any> -> Any)
    | AskToFill(slot: string, turn: nat, value: Any)
    | AskToReload(slot: string)
    | AskToGo(path: string)
    | AskToWait(milliseconds: nat)
    | AskServer(request: Request)
    | AskProgram(name: string, input: string)
    | AskToFocus(id: string)
    | AskToCopy(text: string)
    | AskTime
    | AskScript(name: string, input: string)

  datatype Reply = IsNothing | IsValue(value: Any) | IsAnswer(answer: Answer) | IsText(text: string) | IsTime(milliseconds: int, minutes: int := 0) | Failed(message: string)

  datatype Request = Request(verb: string, url: string, headers: seq<(string, string)> := [], body: Option<string> := None)
  datatype Answer = Answer(status: nat, body: string)

  function AskOnly(question: Question): Do {
    Task(Asking(question), (reply: Reply) => if reply.Failed? then Stop(reply.message) else Done(()))
  }

  // Shows another page of this program, which `use.path` says, and which the back button leaves again.
  function Go(path: string): Do { AskOnly(AskToGo(path)) }
  function Wait(milliseconds: nat): Do { AskOnly(AskToWait(milliseconds)) }
  // The element with this Id gets the keyboard.
  function Focus(id: string): Do { AskOnly(AskToFocus(id)) }
  // To the clipboard.
  function Copy(text: string): Do { AskOnly(AskToCopy(text)) }

  // Milliseconds since 1970.
  function Now(): Task<int> {
    Task(Asking(AskTime), (reply: Reply) => match reply case IsTime(n, _) => Done(n) case Failed(message) => Stop(message) case _ => Stop("no time"))
  }

  // The day where the user is.
  function Today(): Task<Date.Date> {
    Task(Asking(AskTime), (reply: Reply) =>
      match reply
      case IsTime(n, minutes) => Done(Date.OfUnixMilliseconds(n + 60_000 * minutes).date)
      case Failed(message) => Stop(message)
      case _ => Stop("no time"))
  }

  // ---------------------------------------------------------------- servers

  function Send(request: Request): Task<Answer> {
    Task(Asking(AskServer(request)), (reply: Reply) =>
      match reply case IsAnswer(answer) => Done(answer) case Failed(message) => Stop(message) case _ => Stop("no answer"))
  }

  // GET, and what the answer says.
  function Fetch<T>(url: string, schema: S.Schema<T>): Task<T> { Send(Request("GET", url)).Then((answer: Answer) => ReadAnswer(answer, schema)) }

  function Post<A, T>(url: string, input: S.Schema<A>, value: A, output: S.Schema<T>): Task<T> { SendJson("POST", url, input, value, output) }
  function Put<A, T>(url: string, input: S.Schema<A>, value: A, output: S.Schema<T>): Task<T> { SendJson("PUT", url, input, value, output) }
  function Patch<A, T>(url: string, input: S.Schema<A>, value: A, output: S.Schema<T>): Task<T> { SendJson("PATCH", url, input, value, output) }

  function Delete(url: string): Do {
    Send(Request("DELETE", url)).Then((answer: Answer) => if IsFine(answer) then Done(()) else Stop(Refusal(answer)))
  }

  function SendJson<A, T>(verb: string, url: string, input: S.Schema<A>, value: A, output: S.Schema<T>): Task<T> {
    Send(Request(verb, url, [("Content-Type", "application/json")], Some(S.ToText(input, value)))).Then((answer: Answer) => ReadAnswer(answer, output))
  }

  predicate IsFine(answer: Answer) { 200 <= answer.status < 300 }

  function ReadAnswer<T>(answer: Answer, schema: S.Schema<T>): Task<T> {
    if IsFine(answer) then ReadAs(answer.body, schema) else Stop(Refusal(answer))
  }

  function ReadAs<T>(text: string, schema: S.Schema<T>): Task<T> {
    match S.OfText(schema, text)
    case Success(value) => Done(value)
    case Failure(error) => Stop("the answer is not what was expected: " + S.DescribeReadError(error))
  }

  // The `detail` that Plus.Rest and others answer with, or the number.
  function Refusal(answer: Answer): string {
    var otherwise := "the server answered " + Format.Nat(answer.status);
    match Json.Parse(answer.body)
    case Success(Object(fields)) => (match Json.Get(fields, "detail") case Some(String(detail)) => if detail == "" then otherwise else detail case _ => otherwise)
    case _ => otherwise
  }

  // A function of the desktop program around this page, see Plus.Desktop.Call. Without one: window.dafny.NAME.
  function Call<A, T>(name: string, input: S.Schema<A>, value: A, output: S.Schema<T>): Task<T> {
    Task(Asking(AskProgram(name, S.ToText(input, value))), (reply: Reply) => ReadReply(reply, output))
  }

  // A function in JavaScript that is part of this page: scripts.NAME = input => answer, in a .js file next to the Dafny.
  function Script<A, T>(name: string, input: S.Schema<A>, value: A, output: S.Schema<T>): Task<T> {
    Task(Asking(AskScript(name, S.ToText(input, value))), (reply: Reply) => ReadReply(reply, output))
  }

  function ReadReply<T>(reply: Reply, output: S.Schema<T>): Task<T> {
    match reply case IsText(text) => ReadAs(text, output) case Failed(message) => Stop(message) case _ => Stop("no answer")
  }

  // For functions without an input, or without an answer.
  function NoValue(): S.Schema<()> { S.As(S.Anything(), (_: Json.Json) => (), (_: ()) => Json.Null) }

  // ---------------------------------------------------------------- hooks

  // A value of any type. What was put in comes out, which is promised for types whose values can be told apart as JSON. Promised for
  // all types it would prove everything: there are more functions from Any than values of Any.
  type {:extern "Plus.UiExterns", "Any"} Any(!new)
  function {:extern "Plus.UiExterns", "Pack"} {:axiom} Pack<T(!new)>(value: T): (any: Any)
    ensures IsData<T>() ==> forall instead: T :: Unpack(any, instead) == value
  // `instead` only says what type it is.
  function {:extern "Plus.UiExterns", "Unpack"} {:axiom} Unpack<T(!new)>(any: Any, instead: T): T

  ghost predicate IsData<T(!new)>() { exists write: T -> Json.Json :: TellsApart(write) }
  ghost predicate TellsApart<T(!new)>(write: T -> Json.Json) { forall a: T, b: T :: write(a) == write(b) ==> a == b }

  // So what has a schema that is correct for all its values is data: `derive` proves that for datatypes with {:json}.
  lemma SchemaIsData<T(!new)>(schema: S.Schema<T>)
    requires S.Correct(schema) && forall x: T :: schema.holds(x)
    ensures IsData<T>()
  {
    forall a: T, b: T | schema.write(a) == schema.write(b) ensures a == b {
      assert schema.read(schema.write(a)) == Success(a) && schema.read(schema.write(b)) == Success(b);
    }
    assert TellsApart(schema.write);
  }

  // What a click sets is what the next view gets, whatever was there.
  lemma SetIsSeen<T(!new)>(use: Hooks, name: string, initial: T, value: T, last: Option<Any>)
    requires IsData<T>()
    ensures var question := use.State(name, initial).Set(value).state.question;
            use.(store := use.store[question.slot := question.step(last)]).State(name, initial).value == value
  {
  }

  type Store = map<string, Any>

  // What a view asked for while it ran. The page does it afterwards, as long as each view asks for it again.
  datatype Want =
    // `write`: it is there when the page is opened again, as this text. `read`: what it was read as, for the page to keep, so that the next view need not.
    | ToHold(slot: string, write: Option<Any -> string>, read: Option<Any> := None)
    | ToLoad(slot: string, load: Task<Any>)
    | ToRepeat(slot: string, milliseconds: nat, task: Do)
    | ToHear(slot: string, event: string, run: Event -> Do)

  // Always true. The page remembers what it is about, and that changes nothing here: a view is still a function.
  function {:extern "Plus.UiExterns", "Noted"} {:axiom} Noted(want: Want): (r: bool)
    ensures r

  // `path` is what the address says after the server: "/notes/3".
  datatype Hooks = Hooks(store: Store, path: string := "/", saved: map<string, string> := map[], place: string := "")
  {
    // The hooks of a component within this one: Counter(use.At("left")).
    function At(name: string): Hooks { this.(place := place + name + "/") }

    // A value that this component keeps while it is shown. Two with the same name at the same place are one.
    function State<T(!new)>(name: string, initial: T): State<T> { Held(Value(place + name, initial, None), Slot(place + name, initial)) }

    // The same, and it is still there when the page is opened again: in the localStorage of the browser.
    function Saved<T(!new)>(name: string, schema: S.Schema<T>, initial: T): State<T> {
      var slot := place + name;
      var read := if slot in store || slot !in saved then None else S.OfText(schema, saved[slot]).ToOption();
      var before := if slot in store then Unpack(store[slot], initial) else read.GetOr(initial);
      Held(Value(slot, before, Some((value: Any) => S.ToText(schema, Unpack(value, before))), if read.Some? then Some(Pack(before)) else None), Slot(slot, before))
    }

    function Value<T(!new)>(slot: string, initial: T, write: Option<Any -> string>, read: Option<Any> := None): T {
      if Noted(ToHold(slot, write, read)) && slot in store then Unpack(store[slot], initial) else initial
    }

    // Runs the task when the view shows this the first time, and says how it goes. What the task depends on belongs in the name:
    // use.Load("user " + Str(id), ...) runs again for another id.
    function Load<T(!new)>(name: string, task: Task<T>): Remote<T> {
      var slot := place + name;
      if Noted(ToLoad(slot, Try(task).Map((r: Result<T, string>) => Pack(RemoteOf(r))))) then Value(slot, Loading, None) else Loading
    }

    // use.Load once more. What was there is shown until the new one is.
    function Reload(name: string): Do { AskOnly(AskToReload(place + name)) }

    // Again and again, while the view asks for it. It says what it was given, so that a view can say `if use.Every(...) then`: always true.
    function Every(name: string, milliseconds: nat, task: Do): (r: bool)
      ensures r
    {
      Noted(ToRepeat(place + name, milliseconds, task))
    }

    // An event of the window, while the view asks for it: "keydown", "resize", or one that a desktop program tells, whose value is JSON in `text`.
    function On(event: string, run: Event -> Do): (r: bool)
      ensures r
    {
      Noted(ToHear(place + event, event, run))
    }
  }

  datatype Remote<T> = Loading | Ready(value: T) | Refused(message: string)

  function RemoteOf<T>(r: Result<T, string>): Remote<T> { match r case Success(value) => Ready(value) case Failure(message) => Refused(message) }

  // `slot` is all that a component needs that only changes it.
  datatype State<!T(!new)> = Held(value: T, slot: Slot<T>)
  {
    function Set(value: T): Do { slot.Set(value) }
    function Change(step: T -> T): Do { slot.Change(step) }
  }

  datatype Slot<!T(!new)> = Slot(name: string, initial: T)
  {
    function Set(value: T): Do { Change((_: T) => value) }

    // From what it is then, which can be another value than the one that is shown.
    function Change(step: T -> T): Do {
      var first := initial;
      AskOnly(AskToChange(name, (last: Option<Any>) => Pack(step(if last.Some? then Unpack(last.value, first) else first))))
    }
  }

  // view(input), and not worked out again as long as the input is the same: for the rows of long lists and for large parts of a page.
  // `view` has to be a function with a name, as a new `x => ...` is another one each time.
  function {:extern "Plus.UiExterns", "Cached"} {:axiom} Cached<A(!new), K>(view: A -> Element<K>, input: A): (r: Element<K>)
    ensures r == view(input)

  // ---------------------------------------------------------------- elements

  datatype Flow = Flow
  datatype InList = InList
  datatype InTable = InTable
  datatype InBody = InBody
  datatype InRow = InRow
  datatype InSelect = InSelect
  datatype InDrawing = InDrawing

  // K says where it can be: only an Item in a list, only a Cell in a row.
  datatype Element<!K> = Element(node: H.Node<Do>)
  {
    // Instead of one with this name, if there is one: an element has each only once.
    function Put(attribute: H.Attribute): Element<K> {
      if node.Text? then this else Element(H.Tag(node.name, node.key, H.With(node.attributes, attribute), node.listeners, node.children))
    }

    // After what this event did before: .OnKey("Enter", ...).OnKey("Escape", ...).
    function Listen(event: string, run: Event -> Do, instead: bool := false): Element<K> {
      if node.Text? then this
      else Element(H.Tag(node.name, node.key, node.attributes, Heard(node.listeners, H.Listener(event, run, instead)), node.children))
    }

    // More, after what is there.
    function With<L>(children: seq<Element<L>>): Element<K> {
      if node.Text? then this else Element(H.Tag(node.name, node.key, node.attributes, node.listeners, node.children + NodesOf(children)))
    }

    // Which one it is, for lists whose elements change places.
    function Key(key: string): Element<K> {
      if node.Text? then this else Element(H.Tag(node.name, key, node.attributes, node.listeners, node.children))
    }

    // ---- how it looks

    // More of these add up.
    function Class(name: string): Element<K> { PutMore("class", name, " ", false) }

    // Another one adds to the first, and counts where both say something.
    function Style(look: Looks): Element<K> { PutMore("data-look", look.text, "", true) }

    function PutMore(name: string, text: string, between: string, isStyle: bool): Element<K> {
      if node.Text? then this
      else if node.attributes == [] then Element(H.Tag(node.name, node.key, Alone(name, text, isStyle), node.listeners, node.children))
      else
        var i := H.IndexOf(node.attributes, name, 0);
        var all := if i == |node.attributes| || node.attributes[i].Flag? || H.TextOf(node.attributes[i]) == "" then text else H.TextOf(node.attributes[i]) + between + text;
        Put(if isStyle then H.Style(name, all) else H.Attribute(name, all))
    }

    // ---- attributes

    function Attr(name: string, value: string): Element<K>
      requires H.IsName(name)
    {
      Put(H.Attribute(name, if H.IsAddress(name) then H.SafeUrl(value) else value))
    }

    function Id(id: string): Element<K> { Put(H.Attribute("id", id)) }
    // For tests in a browser: getByTestId of Playwright and of Testing Library finds it.
    function TestId(name: string): Element<K> { Put(H.Attribute("data-testid", name)) }
    function Title(text: string): Element<K> { Put(H.Attribute("title", text)) }
    function Role(role: string): Element<K> { Put(H.Attribute("role", role)) }
    // What a screen reader says.
    function Says(text: string): Element<K> { Put(H.Attribute("aria-label", text)) }
    // Addresses that would run a script are left out.
    function Href(url: string): Element<K> { Put(H.Attribute("href", H.SafeUrl(url))) }
    function Kind(kind: string): Element<K> { Put(H.Attribute("type", kind)) }
    function Name(name: string): Element<K> { Put(H.Attribute("name", name)) }
    function Hint(text: string): Element<K> { Put(H.Attribute("placeholder", text)) }
    function Value(text: string): Element<K> { Put(H.Property("value", text)) }
    function Ticked(on: bool): Element<K> { Put(H.Property("checked", if on then "true" else "")) }
    function Disabled(on: bool := true): Element<K> { Put(H.Flag("disabled", on)) }
    function Needed(on: bool := true): Element<K> { Put(H.Flag("required", on)) }

    // ---- what happens

    // The innermost element that listens gets the event, and no other one.
    function OnClick(task: Do): Element<K> { Listen("click", (_: Event) => task) }
    function OnDoubleClick(task: Do): Element<K> { Listen("dblclick", (_: Event) => task) }
    function OnInput(task: string -> Do): Element<K> { Listen("input", (event: Event) => task(event.text)) }
    function OnChange(task: string -> Do): Element<K> { Listen("change", (event: Event) => task(event.text)) }
    function OnTick(task: bool -> Do): Element<K> { Listen("change", (event: Event) => task(event.ticked)) }
    // Of a form: Enter in a field, or its button. The page stays.
    function OnSubmit(task: Do): Element<K> { Listen("submit", (_: Event) => task, instead := true) }
    function OnKey(key: string, task: Do): Element<K> { Listen("keydown", (event: Event) => if event.key == key then task else Skip) }
    function OnFocus(task: Do): Element<K> { Listen("focus", (_: Event) => task) }
    function OnBlur(task: Do): Element<K> { Listen("blur", (_: Event) => task) }
    // When it appears in the page.
    function OnShow(task: Do): Element<K> { Listen("show", (_: Event) => task) }

    // The field shows this state, and changes it.
    function Bind(state: State<string>): Element<K> { Value(state.value).OnInput((text: string) => state.Set(text)) }
    function BindTick(state: State<bool>): Element<K> { Ticked(state.value).OnTick((on: bool) => state.Set(on)) }
  }

  // For many elements with the same class. In browsers these are the same object each time: see UiExterns.js.
  function Alone(name: string, text: string, isStyle: bool): seq<H.Attribute> { [if isStyle then H.Style(name, text) else H.Attribute(name, text)] }

  function Heard(listeners: seq<H.Listener<Do>>, more: H.Listener<Do>): seq<H.Listener<Do>> {
    if listeners == [] then [more]
    else if listeners[0].event != more.event then [listeners[0]] + Heard(listeners[1..], more)
    else
      var before := listeners[0].run;
      [H.Listener(more.event, (event: Event) => before(event).And(more.run(event)), listeners[0].instead || more.instead)] + listeners[1..]
  }

  type Html = Element<Flow>
  type Item = Element<InList>
  type Part = Element<InTable>
  type Row = Element<InBody>
  type Cell = Element<InRow>
  type Shape = Element<InDrawing>

  function NodesOf<K>(elements: seq<Element<K>>): seq<H.Node<Do>> { seq(|elements|, i requires 0 <= i < |elements| => elements[i].node) }

  // One element for each of them.
  function Each<T, K>(items: seq<T>, view: T -> Element<K>): seq<Element<K>> { seq(|items|, i requires 0 <= i < |items| => view(items[i])) }

  function NewElement<K>(name: string, children: seq<H.Node<Do>>): Element<K> { Element(H.Tag(name, "", [], [], children)) }
  function WithText<K>(name: string, text: string): Element<K> { NewElement(name, if text == "" then [] else [H.Text(text)]) }
  function WithAll<K, L>(name: string, children: seq<Element<L>>): Element<K> { NewElement(name, NodesOf(children)) }

  // Any other element.
  function Other(name: string, children: seq<Html> := []): Html
    requires H.IsName(name)
  {
    WithAll(name, children)
  }

  function Text(text: string): Html { Element(H.Text(text)) }
  const Nothing: Html := Text("")
  function Str(n: int): string { Format.Int(n) }

  // ---- with a text, and .With([...]) for more

  function H1(text: string := ""): Html { WithText("h1", text) }
  function H2(text: string := ""): Html { WithText("h2", text) }
  function H3(text: string := ""): Html { WithText("h3", text) }
  function H4(text: string := ""): Html { WithText("h4", text) }
  function P(text: string := ""): Html { WithText("p", text) }
  function Span(text: string := ""): Html { WithText("span", text) }
  function A(text: string := ""): Html { WithText("a", text) }
  function Button(text: string := ""): Html { WithText("button", text).Kind("button") }
  // The button that sends the form.
  function Submit(text: string := ""): Html { WithText("button", text) }
  function Label(text: string := ""): Html { WithText("label", text) }
  function Strong(text: string := ""): Html { WithText("strong", text) }
  function Em(text: string := ""): Html { WithText("em", text) }
  function Small(text: string := ""): Html { WithText("small", text) }
  function Code(text: string := ""): Html { WithText("code", text) }
  function Pre(text: string := ""): Html { WithText("pre", text) }
  function Summary(text: string := ""): Html { WithText("summary", text) }
  function Legend(text: string := ""): Html { WithText("legend", text) }

  // A page of this program, without loading anything.
  function Link(text: string, path: string): Html { A(text).Href(path).Listen("click", (_: Event) => Go(path), instead := true) }

  // ---- with others in them

  function Div(children: seq<Html> := []): Html { WithAll("div", children) }
  function Section(children: seq<Html> := []): Html { WithAll("section", children) }
  function Article(children: seq<Html> := []): Html { WithAll("article", children) }
  function Header(children: seq<Html> := []): Html { WithAll("header", children) }
  function Footer(children: seq<Html> := []): Html { WithAll("footer", children) }
  function Nav(children: seq<Html> := []): Html { WithAll("nav", children) }
  function Aside(children: seq<Html> := []): Html { WithAll("aside", children) }
  // <main>.
  function Body(children: seq<Html> := []): Html { WithAll("main", children) }
  function Form(children: seq<Html> := []): Html { WithAll("form", children) }
  function Fieldset(children: seq<Html> := []): Html { WithAll("fieldset", children) }
  function Details(children: seq<Html> := []): Html { WithAll("details", children) }
  function Quote(children: seq<Html> := []): Html { WithAll("blockquote", children) }

  function Ul(items: seq<Item>): Html { WithAll("ul", items) }
  function Ol(items: seq<Item>): Html { WithAll("ol", items) }
  function Li(text: string := ""): Item { WithText("li", text) }

  function Table(parts: seq<Part>): Html { WithAll("table", parts) }
  function Thead(rows: seq<Row>): Part { WithAll("thead", rows) }
  function Tbody(rows: seq<Row>): Part { WithAll("tbody", rows) }
  function Tr(cells: seq<Cell>): Row { WithAll("tr", cells) }
  function Th(text: string := ""): Cell { WithText("th", text) }
  function Td(text: string := ""): Cell { WithText("td", text) }

  // ---- fields

  function Input(value: string := ""): Html { NewElement("input", []).Value(value) }
  function Checkbox(on: bool := false): Html { NewElement("input", []).Kind("checkbox").Ticked(on) }
  function TextArea(value: string := ""): Html { NewElement("textarea", []).Value(value) }
  // The value is that of the choice that is taken.
  function Select(value: string, choices: seq<Element<InSelect>>): Html { WithAll("select", choices).Value(value) }
  function Choice(text: string, value: string): Element<InSelect> { WithText("option", text).Put(H.Attribute("value", value)) }

  function Img(src: string, alt: string): Html { NewElement("img", []).Put(H.Attribute("src", H.AddressFor("img", src))).Put(H.Attribute("alt", alt)) }
  function Br(): Html { NewElement("br", []) }
  function Hr(): Html { NewElement("hr", []) }

  // ---- drawings: Svg("0 0 10 10", [Draw("circle").Attr("r", "5")])

  function Svg(box: string, shapes: seq<Shape>): Html { WithAll("svg", shapes).Put(H.Attribute("viewBox", box)) }
  function Draw(name: string, shapes: seq<Shape> := []): Shape
    requires H.IsName(name)
  {
    WithAll(name, shapes)
  }
}
