import "./style.css";
import { add, all, exportNotes, toggle, type Note } from "./dafny";

const find = <T extends Element>(selector: string) => document.querySelector<T>(selector)!;
const form = find<HTMLFormElement>("#new");
const list = find<HTMLUListElement>("#notes");
const message = find<HTMLParagraphElement>("#message");

function show(notes: Note[]) {
  list.replaceChildren(...notes.map(note => {
    const item = document.createElement("li");
    const label = document.createElement("label");
    const box = document.createElement("input");
    box.type = "checkbox";
    box.checked = note.done;
    box.onchange = () => run(async () => show(await toggle(note.id)));
    label.className = note.done ? "done" : "";
    label.append(box, note.text);
    item.append(label);
    return item;
  }));
}

// What Dafny refuses comes here as an error, with its words.
async function run(work: () => Promise<string | void>) {
  try { message.textContent = await work() ?? ""; } catch (error) { message.textContent = (error as Error).message; }
}

form.onsubmit = event => {
  event.preventDefault();
  void run(async () => {
    show(await add(new FormData(form).get("text") as string));
    form.reset();
  });
};
find<HTMLButtonElement>("#export").onclick = () => run(async () => {
  const path = await exportNotes();
  return path ? `Written to ${path}` : "";
});

void run(async () => show(await all()));
