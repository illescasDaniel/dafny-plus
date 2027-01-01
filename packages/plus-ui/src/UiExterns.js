// What Plus.Ui cannot say in Dafny: the browser. `dafny-plus` puts this file into each page, after the program; Plus_UiExterns$NAME is the extern NAME of Plus.UiExterns.
// Values of datatypes have the number of their constructor in `$tag`, and their fields ($v is `value`); a sequence is an array, and a string is a string, or an
// array of characters when one of them needs two units.
const text_ = s => typeof s === "string" ? s : s.join("");

// ---------------------------------------------------------------- values

const kindOf = x => typeof x === "bigint" ? "number" : Array.isArray(x) ? "sequence" : typeof x === "object" && x !== null ? x.constructor : typeof x;
// Can both be values of one type? An empty sequence is of any, and so is None.
function isLike(a, b, depth) {
  const x = kindOf(a), y = kindOf(b), isText = x === "string", isOne = x === "sequence" || isText;
  if (isOne && (y === "sequence" || y === "string")) return !a.length || !b.length || isText && y === "string" || !depth || isLike(a[0], b[0], depth - 1);
  if (x !== y) return false;
  if (!depth || a === null || a.$tag === undefined || a.$tag !== b.$tag) return true;
  for (const name in a) if (name !== "$tag" && !isLike(a[name], b[name], depth - 1)) return false;
  return true;
}
const Plus_UiExterns$Pack = value => value;
function Plus_UiExterns$Unpack(any, instead) {
  if (!isLike(any, instead, 3)) {
    throw new TypeError("Plus.Ui: a state with this name has a value of another type. Two states of one component have the same name");
  }
  return any;
}

const Plus_UiExterns$IsSame = (a, b) => a === b;
const Plus_UiExterns$IsSameList = (a, b) => a === b;

// Where the elements are that have a key.
function Plus_UiExterns$PlacesOf(nodes, taken) {
  const places = new Map();
  for (let i = nodes.length; i--;) if (!taken[i]) { const key = nodes[i].key; if (key && key.length) places.set(text_(key), i); }
  return places;
}
const Plus_UiExterns$PlaceIn = (places, key) => places.get(text_(key)) ?? -1;

// ---------------------------------------------------------------- what views ask for

let wants = [];
let round = 0;
const Plus_UiExterns$Noted = want => { wants.push(want); return true; };
function Plus_UiExterns$TakeWants() {
  const all = wants;
  wants = []; round++;
  if (kept > 2 * used + 100) {
    for (const [view, results] of memory) { for (const [key, it] of results) if (it.round < round - 1) results.delete(key); if (!results.size) memory.delete(view); }
    lastView = undefined;
    kept = used;
  }
  used = 0;
  return all;
}

// view(input), or what it was the last time when the input is the same. Per view, the first part of the input finds it: that is what tells
// rows apart.
const memory = new Map();
let kept = 0;
let used = 0;
function firstOf(input) {
  while (typeof input === "object" && input !== null) {
    if (Array.isArray(input)) { if (!input.length) return input; input = input[0]; continue; }
    let first;
    for (const name in input) if (name !== "$tag") { first = input[name]; break; }
    return first;
  }
  return input;
}
// Looks at a hundred values at most: what is larger counts as another one. A function is alike only to itself.
let looked = 0;
let alikeOld, alikeNew;
function isAlike(a, b) {
  if (a === b || a === alikeOld && b === alikeNew) return true;
  if (++looked > 100 || typeof a !== "object" || typeof b !== "object" || a === null || b === null || a.constructor !== b.constructor) return false;
  if (Array.isArray(a)) { if (a.length !== b.length) return false; for (let i = 0; i < a.length; i++) if (!isAlike(a[i], b[i])) return false; return true; }
  if (a.$tag === undefined || a.$tag !== b.$tag) return false;
  for (const name in a) if (!isAlike(a[name], b[name])) return false;
  // The next row asks for the same.
  alikeOld = a; alikeNew = b;
  return true;
}
// The same for the input of a view. Most of the time it is a tuple whose parts are the same objects as before: that is seen here, without a call for each.
function isAsBefore(a, b) {
  if (a === b) return true;
  looked = 0;
  if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length || a.length > 100) return isAlike(a, b);
  for (let i = 0; i < a.length; i++) { const x = a[i], y = b[i]; if (x !== y && !(x === alikeOld && y === alikeNew) && !isAlike(x, y)) return false; }
  return true;
}
// The results of the view that was asked for last: a list asks for the same one for each row.
let lastView, lastResults;
function Plus_UiExterns$Cached(view, input) {
  let results = lastResults;
  if (view !== lastView) {
    results = memory.get(view);
    if (!results) memory.set(view, results = new Map());
    lastView = view; lastResults = results;
  }
  const key = typeof input === "object" && input !== null ? firstOf(input) : input, last = results.get(key);
  used++;
  if (last !== undefined && isAsBefore(last.input, input)) {
    last.round = round;
    if (last.wants !== null) wants.push(...last.wants);
    return last.element;
  }
  const from = wants.length, element = view(input);
  if (last === undefined) kept++;
  results.set(key, { input, element, round, wants: wants.length > from ? wants.slice(from) : null });
  return element;
}

// Instead of the function in Ui.dfy: the attributes of an element that has a class or a look and nothing else, once for each text.
const alone = new Map();
function Plus_Ui$Alone(name, text, isStyle) {
  let all = alone.get(text);
  if (all === undefined || (all[0].$tag === 3) !== isStyle) {
    if (alone.size > 1000) alone.clear();
    alone.set(text, all = [isStyle ? Plus_Html$Attribute.create_Style(name, text) : Plus_Html$Attribute.create_Attribute(name, text)]);
  }
  return all;
}

// ---------------------------------------------------------------- the page

const heard = new Set();
const looks = new Map();
let page;
let root;
let rules = "";
let shown = [];

function hear(event) {
  const name = text_(event);
  if (heard.has(name)) return;
  heard.add(name);
  if (name !== "show") root.addEventListener(name, happened, true);
}

// Each look has a rule of its own, made when it is needed the first time. Those of one change come in one new element, so that the browser does
// not read the others again.
function lookOf(css) {
  let name = looks.get(css);
  if (name === undefined) {
    looks.set(css, name = "" + looks.size);
    rules += css.replaceAll("\u0001", `[data-look="${name}"]`) + "\n";
  }
  return name;
}

// The names that Html.dfy takes, here as well as in Render: 0 for one that it refuses, 2 for an address.
const names = new Map();
function kindOfName(name) {
  name = text_(name);
  let kind = names.get(name);
  if (kind === undefined) names.set(name, kind = !Plus_Html$IsName(name) ? 0 : Plus_Html$IsAddress(name) ? 2 : 1);
  return kind;
}

function put(element, a) {
  const kind = a.$tag === 3 ? 1 : kindOfName(a.name);
  if (!kind) return;
  const name = text_(a.name);
  switch (a.$tag) {
    case 0:
      if (kind === 2) element.setAttribute(name, text_(Plus_Html$AddressFor(element.localName, a.$v)));
      else if (name === "class" && element.namespaceURI !== svg) element.className = text_(a.$v); else element.setAttribute(name, text_(a.$v));
      return;
    case 1: element.toggleAttribute(name, a.on); return;
    case 2: if (name !== "value" && name !== "checked") return; wish(element, name, name === "checked" ? a.$v.length > 0 : text_(a.$v)); hear("input"); hear("change"); return;
    case 3: element.setAttribute(name, lookOf(text_(a.text)));
  }
}

// A field shows what the view says, also after the user changed it. But while somebody writes and nobody listens to each letter, `$isOpen`, the text
// is that of the user, until it is done or the view says something new.
function keep(element) {
  const wants = element.$wants;
  // The value of a <select> without a choice is "" as well.
  for (const name in wants) if ((element[name] !== wants[name] || name === "value" && element.selectedIndex < 0) && !(element.$isOpen && name === "value")) element[name] = wants[name];
}
function wish(element, name, value) {
  const wants = element.$wants ??= {};
  if (name === "value" && wants.value !== value) element.$isOpen = false;
  wants[name] = value;
  keep(element);
}

const svg = "http://www.w3.org/2000/svg";
const isDrawing = element => element.namespaceURI === svg && element.localName !== "foreignObject";

function make(node, parent) {
  if (node.$tag === 0) return document.createTextNode(text_(node.text));
  const { attributes, listeners, children } = node, name = kindOfName(node.name) ? text_(node.name) : "template";   // which shows nothing
  const element = name === "svg" || isDrawing(parent) ? document.createElementNS(svg, name) : document.createElement(name);
  for (let i = 0; i < attributes.length; i++) put(element, attributes[i]);
  if (listeners.length) listen(element, listeners);
  if (children.length === 1 && children[0].$tag === 0 && children[0].text.length) element.textContent = text_(children[0].text);
  else for (let i = 0; i < children.length; i++) element.append(make(children[i], element));
  // Again, now that its choices, or its smallest and largest value, are there.
  if (element.$wants) keep(element);
  return element;
}

function listen(element, listeners) {
  for (let i = 0; i < listeners.length; i++) { const { event } = listeners[i]; if (text_(event) === "show") shown.push(element); hear(event); }
}

// Another element like this one: a copy, in which only what is different is put again.
function copy(last, element, node, parent) { const other = element.cloneNode(true); return adapt(other, last, node) ? other : make(node, parent); }
// Is it like the last one? Then the element shows this node.
function adapt(element, last, node) {
  if (last.$tag !== node.$tag) return false;
  if (node.$tag === 0) { if (last.text !== node.text) element.data = text_(node.text); return true; }
  const x = last.attributes, y = node.attributes, c = last.children, d = node.children;
  if (last.name !== node.name || x.length !== y.length || c.length !== d.length || element.localName === "select") return false;
  if (x !== y || y.length > 1 || y.length && y[0].$tag === 2) for (let i = 0; i < y.length; i++) {
    const a = x[i], b = y[i];
    if (a === b && b.$tag !== 2) continue;
    if (a.$tag !== b.$tag || a.name !== b.name) return false;
    if (b.$tag === 2 || (b.$tag === 1 ? a.on !== b.on : (a.$v ?? a.text) !== (b.$v ?? b.text))) put(element, b);
  }
  if (element.$wants) keep(element);
  if (node.listeners.length) listen(element, node.listeners);
  if (d.length === 1 && d[0].$tag === 0) {
    if (c[0].$tag !== 0) return false;
    if (c[0].text !== d[0].text) { if (element.firstChild) element.firstChild.data = text_(d[0].text); else element.textContent = text_(d[0].text); }
    return true;
  }
  for (let i = 0, child = element.firstChild; i < d.length; i++) { const next = child.nextSibling; if (!adapt(child, c[i], d[i])) return false; child = next; }
  return true;
}

// Does what the patch says, and answers with the element that is there then.
function change(dom, patch) {
  switch (patch.$tag) {
    case 0: return dom;
    case 1: { const made = make(patch.node, dom.parentNode); dom.replaceWith(made); return made; }
    case 2: dom.data = text_(patch.text); return dom;
  }
  const { attributes, events, children } = patch, { changes } = children;
  for (let i = 0; i < attributes.length; i++) { const c = attributes[i]; if (c.$tag === 0) put(dom, c.attribute); else remove(dom, c.name); }
  for (let i = 0; i < events.length; i++) hear(events[i]);
  if (children.$tag === 0) changeAll(dom, changes);
  else rebuild(dom, children);
  if (dom.$wants) keep(dom);
  return dom;
}

function remove(dom, attribute) {
  const name = text_(attribute);
  if (dom.$wants && name in dom.$wants) { delete dom.$wants[name]; dom[name] = name === "checked" ? false : ""; }
  dom.removeAttribute(name);
}

// The browser remembers where it was in `childNodes` as long as no child comes or goes: then it is one call for the next place, and not one for each
// element on the way.
function changeAll(dom, changes) {
  let at = 0, node = null, isAsBefore = true;
  for (let i = 0; i < changes.length; i++) {
    const { index, patch } = changes[i];
    if (node === null || index < at || index - at > (isAsBefore ? 2 : 100)) { at = index; node = index ? dom.childNodes[index] : dom.firstChild; }
    for (; at < index; at++) node = node.nextSibling;
    if (patch.$tag === 1) isAsBefore = false;
    node = change(node, patch);
  }
}

// A browser takes the focus from an element that is moved. So when the one with the focus is to move, or is in one that is, then that one stays where
// it is, and all others move around it. Which one: -1 when nothing of that is so.
function placeOfFocus(dom, items, old) {
  if (!focused || focused === dom || !dom.contains(focused)) return -1;
  let child = focused;
  while (child.parentNode !== dom) child = child.parentNode;
  return items.findIndex(item => item.$tag === 0 && !item.stays && old[item.index] === child);
}

function rebuild(dom, { changes, front, items, back }) {
  if (changes.length) changeAll(dom, changes);
  const all = dom.childNodes, count = all.length, middle = count - front - back, isUsed = new Uint8Array(middle);
  let reused = 0, old = null, end = null;
  for (let i = 0; i < items.length; i++) if (items[i].$tag === 0) { isUsed[items[i].index] = 1; reused++; }
  if (!reused && middle === count) dom.textContent = "";
  else {
    old = new Array(middle);
    end = middle ? all[front] : back ? all[count - back] : null;
    for (let i = 0; i < middle; i++) { old[i] = end; end = end.nextSibling; }
    if (reused < middle) for (let i = 0; i < middle; i++) if (!isUsed[i]) old[i].remove();
  }
  const fixed = placeOfFocus(dom, items, old);
  for (let next = end, i = items.length; i--;) {
    const item = items[i];
    if (item.$tag === 0) {
      const { patch } = item, node = patch.$tag ? change(old[item.index], patch) : old[item.index];
      // One that is at its place is left alone: a frame would load again, and a video stop.
      if ((fixed < 0 ? !item.stays : i !== fixed) && node.nextSibling !== next) dom.insertBefore(node, next);
      next = node;
      continue;
    }
    // All new ones in a row go into the page at once.
    let from = i;
    while (from && items[from - 1].$tag === 1) from--;
    const all = document.createDocumentFragment();
    let last = null, element = null;
    for (let k = from; k <= i; k++) { const { node } = items[k]; element = last ? copy(last, element, node, dom) : make(node, dom); last = node; all.append(element); }
    const first = all.firstChild;
    dom.insertBefore(all, next);
    next = first;
    i = from;
  }
}

// ---------------------------------------------------------------- what happens

// While the page is changed, some browsers tell a field that is taken away that it was changed and lost the focus, and others do not. Nobody hears that:
// the field is gone, and the places of the elements are not to be trusted then.
let isChanging = false;
// The element with the focus, meanwhile.
let focused = null;

function pathOf(node) {
  const path = [];
  for (let parent; node !== page.browser.top; node = parent) {
    parent = node.parentNode;
    if (!parent || node === root) return null;
    let i = 0;
    for (let one = node; (one = one.previousSibling);) i++;
    path.push(i);
  }
  return path.reverse();
}

const eventOf = e => {
  const at = e.target ?? {}, detail = e.detail !== undefined && e instanceof CustomEvent ? JSON.stringify(e.detail) : undefined;
  return Plus_Html$Event.create_Event(readable(detail ?? at.value ?? ""), !!at.checked, readable(e.key ?? ""), Math.round(e.clientX ?? 0), Math.round(e.clientY ?? 0));
};
// A string of Dafny.
const readable = s => { s = String(s); return s !== "" && /[\ud800-\udfff]/.test(s) ? Array.from(s, c => c.length === 1 && c >= "\ud800" && c <= "\udfff" ? "\ufffd" : c) : s; };

function happened(e) {
  const path = page && !isChanging && pathOf(e.target);
  if (!path) return;
  // A link opens in a new tab when the user wants that.
  if (e.type === "click" && (e.ctrlKey || e.metaKey || e.shiftKey) && e.target.closest("a[href]")) return;
  // The browser tells of one tick as click, input and change, and of a choice as input and change: nothing is put back before the last of them.
  const field = e.target, isDone = e.type === "change", isLetter = e.type === "input" && field.$wants && field.$wants.checked === undefined;
  if (isLetter) field.$isOpen = field.localName === "select" || !Plus_UiPage$IsHeard(page.shown, path, "input");
  if (page.Happened(path, e.type, eventOf(e))) e.preventDefault();
  soon();
  if (field.$wants && (isDone || isLetter)) queueMicrotask(() => { if (isDone) field.$isOpen = false; keep(field); });
}

// A promise that is done, and not queueMicrotask: after the browser has thrown its code away, the first call of that one costs as much as a small
// view. reportError tells of a problem as the browser tells of one that nobody caught.
let isSoon = false;
const settled = Promise.resolve();
function soon() { if (!isSoon) { isSoon = true; settled.then(settleOrSay); } }
function settleOrSay() { try { settle(); } catch (e) { if (globalThis.reportError) reportError(e); else setTimeout(() => { throw e; }); } }
function settle() {
  isSoon = false;
  page.Settle();
  if (shown.length) {
    const all = shown;
    shown = [];
    for (const element of all) { const path = element.isConnected && pathOf(element); if (path) page.Happened(path, "show", Plus_Html$Event.create_Event("", false, "", 0, 0)); }
    soon();
  }
}

const Reply = Plus_Ui$Reply;
const timers = new Map();
const ears = new Map();

class Browser {
  constructor() { this.top = document.createTextNode(""); root.replaceChildren(this.top); }

  Change(patch) {
    isChanging = true;
    focused = document.activeElement;
    try { this.top = change(this.top, patch); } finally { isChanging = false; focused = null; }
    if (rules) { const sheet = document.createElement("style"); sheet.textContent = rules; document.head.append(sheet); rules = ""; }
  }

  Ask(page, task) {
    const { question } = task.state, answer = reply => { page.Answered(task, reply); soon(); }, fail = e => answer(Reply.create_Failed(readable(e?.message ?? e)));
    const done = () => answer(Reply.create_IsNothing()), tell = text => answer(Reply.create_IsText(readable(text)));
    switch (question.$tag) {
      case 4: setTimeout(done, Number(question.milliseconds)); return;
      case 5: {
        const { verb, url, headers, body } = question.request;
        fetch(text_(url), { method: verb, headers: headers.map(h => h.map(text_)), body: body.$tag === 0 ? undefined : text_(body.$v) })
          .then(async r => { const text = await r.text(); return Reply.create_IsAnswer(Plus_Ui$Answer.create_Answer(r.status, readable(text))); })
          .then(answer, () => fail("no connection"));
        return;
      }
      case 6: case 10: {
        const name = text_(question.name), isProgram = question.$tag === 6;
        const all = isProgram ? globalThis.dafny : globalThis.scripts, run = isProgram || !(name in Object.prototype) ? all?.[name] : undefined;
        if (!run) { queueMicrotask(() => fail((isProgram ? "there is no program with " : "there is no script ") + name)); return; }
        // A script can end with something that is no JSON, such as the chart it made: nothing, for who asks for nothing.
        const write = value => { try { return JSON.stringify(value ?? null) ?? "null"; } catch (e) { if (isProgram) throw e; return "null"; } };
        Promise.resolve().then(() => run.call(all, JSON.parse(text_(question.input)))).then(write).then(tell, fail);
        return;
      }
      case 7: soon(); queueMicrotask(() => { document.getElementById(text_(question.id))?.focus(); done(); }); return;   // the view first
      case 8: Promise.resolve().then(() => navigator.clipboard.writeText(text_(question.text))).then(done, fail); return;
      case 9: queueMicrotask(() => answer(Reply.create_IsTime(Date.now(), -new Date().getTimezoneOffset())));
    }
  }

  Follow(page, wants) {
    const now = new Map();
    for (const want of wants) now.set(text_(want.slot), want);
    for (const [slot, timer] of timers) if (now.get(slot)?.milliseconds !== timer.want.milliseconds) { clearInterval(timer.id); timers.delete(slot); }
    for (const [slot, ear] of ears) if (now.get(slot)?.event === undefined) { removeEventListener(ear.name, ear.run); ears.delete(slot); }
    for (const [slot, want] of now) {
      if (want.event === undefined) {
        const timer = timers.get(slot);
        if (timer) timer.want = want;
        else { const next = { want }; next.id = setInterval(() => { page.Perform(next.want.task); soon(); }, Number(want.milliseconds)); timers.set(slot, next); }
      } else {
        const ear = ears.get(slot);
        if (ear) ear.want = want;
        else {
          const next = { want, name: text_(want.event), run: e => { page.Perform(next.want.run(eventOf(e))); soon(); } };
          addEventListener(next.name, next.run); ears.set(slot, next);
        }
      }
    }
  }

  Save(slot, text) { try { localStorage.setItem("plus:" + text_(slot), text_(text)); } catch (e) { console.error(e); } }
  Went(path) {
    try {
      const to = new URL((isFile ? "#" : "") + text_(path), location.href).href;
      if (to !== location.href) { history.pushState(null, "", to); scrollTo(0, 0); }
      return Plus_UiExterns$Address();
    } catch (e) { console.error(e); return path; }
  }
  Complain(message) { console.error(text_(message)); }
}

function Plus_UiExterns$NewBrowser(place) {
  root = document.querySelector(text_(place));
  if (!root) throw new Error("Plus.Ui: there is no " + text_(place) + " in this page");
  return new Browser();
}
function Plus_UiExterns$Begin(p) { page = p; addEventListener("popstate", () => { page.Moved(Plus_UiExterns$Address()); soon(); }); if (shown.length) soon(); }
// A page that was opened from a file cannot change its address, but for what comes after #.
const isFile = location.protocol === "file:";
const Plus_UiExterns$Address = () => readable(isFile ? location.hash.slice(1) || "/" : location.pathname + location.search + location.hash);
function Plus_UiExterns$AllSaved() {
  let all = new _dafny$Map();
  try { for (let i = 0; i < localStorage.length; i++) { const key = localStorage.key(i); if (key.startsWith("plus:")) all = all.update(readable(key.slice(5)), readable(localStorage.getItem(key))); } } catch { /* it is off */ }
  return all;
}
