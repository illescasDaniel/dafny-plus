import { Sky } from "./sky.js";
import { day, direction } from "./words.js";

const $ = id => document.getElementById(id);
const canvas = $("sky"), form = $("new"), says = $("says");
const still = matchMedia("(prefers-reduced-motion: reduce)");
let observations = [], chosen = null;      // what is written down, and the direction for the next one

// The program asks for `sky.looking()` when it imports files.
const sky = window.sky = new Sky(canvas);
const kept = JSON.parse(localStorage.getItem("looking") ?? "null");
if (kept) sky.turnTo(...kept);

function say(text) { says.textContent = text; says.hidden = !text }

async function ask(path, options) {
  const answer = await fetch(path, options);
  if (answer.status === 204) return null;
  const read = await answer.json();
  if (!answer.ok) throw new Error(read.detail ?? "That did not work.");
  return read;
}

// Every click that asks the program for something: what goes wrong is shown.
const act = work => async event => {
  event?.preventDefault?.();
  say("");
  try { await work(event) } catch (error) { say(error.message) }
};

// ---- the sky

function movePins() {
  for (const pin of $("pins").children) {
    const at = sky.place(Number(pin.dataset.azimuth), Number(pin.dataset.altitude));
    pin.hidden = !at;
    if (at) pin.style.transform = `translate(${at[0]}px, ${at[1]}px)`;
  }
}

function look(azimuth, altitude) {
  sky.turnTo(azimuth, altitude);
  localStorage.setItem("looking", JSON.stringify(sky.looking()));
  const [a, h] = sky.looking();
  $("where").textContent = "Looking " + direction({ azimuth: a, altitude: h });
  movePins();
  if (still.matches) sky.draw(0);
}

function frame(time) {
  sky.draw(time);
  if (!still.matches) requestAnimationFrame(frame);
}

let drag = null;
canvas.onpointerdown = event => { drag = { x: event.clientX, y: event.clientY, looking: [sky.azimuth, sky.altitude], far: false }; canvas.setPointerCapture(event.pointerId) };
canvas.onpointermove = event => {
  if (!drag) return;
  const [dx, dy] = [event.clientX - drag.x, event.clientY - drag.y];
  if (Math.hypot(dx, dy) > 4) drag.far = true;
  if (drag.far) look(drag.looking[0] - dx * 114 / sky.unit, drag.looking[1] + dy * 114 / sky.unit);
};
canvas.onpointerup = event => {
  const wasClick = drag && !drag.far;
  drag = null;
  if (wasClick) begin(sky.directionAt(event.offsetX, event.offsetY));
};
canvas.onpointercancel = () => { drag = null };
canvas.onkeydown = event => {
  const step = { ArrowLeft: [-3, 0], ArrowRight: [3, 0], ArrowUp: [0, 3], ArrowDown: [0, -3] }[event.key];
  if (step) { event.preventDefault(); look(sky.azimuth + step[0], sky.altitude + step[1]) }
  if (event.key === "Enter") { const [azimuth, altitude] = sky.looking(); begin({ azimuth, altitude }) }
};
addEventListener("resize", () => look(sky.azimuth, sky.altitude));

// ---- the logbook

function begin(where) {
  if (where.altitude < 2) return;          // the ground
  chosen = where;
  $("place").textContent = "Seen " + direction(where);
  form.hidden = false;
  show();
  form.elements.name.focus();
}

function end() { chosen = null; form.hidden = true; form.reset(); show() }
$("cancel").onclick = end;
form.onkeydown = event => { if (event.key === "Escape") end() };
form.onsubmit = act(async () => {
  const { name, note } = form.elements;
  await ask("/observations", {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ name: name.value.trim(), note: note.value.trim(), ...chosen })
  });
  end();
});

function show() {
  $("pins").replaceChildren(...[...observations, ...(chosen ? [chosen] : [])].map(it => {
    const pin = document.createElement("button");
    pin.className = it.id ? "pin" : "pin next";
    pin.textContent = it.name ?? "";
    Object.assign(pin.dataset, { azimuth: it.azimuth, altitude: it.altitude });
    if (it.id) pin.onclick = () => open(it.id);
    return pin;
  }));
  $("log").replaceChildren(...observations.map(it => {
    const row = document.createElement("li"), name = document.createElement("button"), when = document.createElement("small"), note = document.createElement("p");
    name.textContent = it.name;
    name.title = "Turn the sky there";
    name.onclick = () => look(it.azimuth, Math.max(12, it.altitude));
    when.textContent = `${day(it.seen)}, ${direction(it)}`;
    note.textContent = it.note;
    const own = document.createElement("button");
    own.className = "own";
    own.textContent = "Open";
    own.title = "Open in a window of its own";
    own.onclick = () => open(it.id);
    row.append(name, own, when, note);
    return row;
  }));
  $("empty").hidden = observations.length > 0 || !form.hidden;
  movePins();
}

const load = async () => { observations = await ask("/observations"); show() };
const open = id => act(() => ask("/desk/open?id=" + id, { method: "POST" }))();   // answers when that window is closed

// The program says so after every change, whatever window it came from.
addEventListener("changed", load);

// ---- what only the program can do

const more = document.querySelector("details");
more.onclick = event => { if (event.target.closest("menu")) more.open = false };

$("import").onclick = act(async () => {
  const { added } = await ask("/desk/import", { method: "POST" });
  if (added) say(added === 1 ? "1 observation imported." : added + " observations imported.");
});
$("picture").onclick = act(async () => {
  const { path } = await ask("/desk/picture", { method: "POST", body: await sky.picture() });
  if (path) say("Saved to " + path);
});
let isFull = false;
const fill = async full => { isFull = full; $("full").textContent = full ? "Leave full screen" : "Fill the screen"; await ask(full ? "/desk/full" : "/desk/normal", { method: "POST" }) };
$("full").onclick = act(() => fill(!isFull));
addEventListener("keydown", event => { if (event.key === "Escape" && isFull && form.hidden) fill(false) });

async function whoDraws() {
  const it = await ask("/desk/graphics");
  const before = sky.frames;
  await new Promise(done => setTimeout(done, 1000));
  const speed = still.matches ? "" : `, ${sky.frames - before} pictures a second`;
  $("drawn").textContent = !it.webgl ? "This computer cannot draw the sky: it has no WebGL."
    : (it.software ? "Drawn by the processor" : "Drawn by the GPU") + speed;
  $("drawn").title = it.webgl + (it.webgpu ? "; WebGPU: " + it.webgpu : "; no WebGPU here");
}

look(sky.azimuth, sky.altitude);
requestAnimationFrame(frame);
await act(load)();
await act(whoDraws)();
