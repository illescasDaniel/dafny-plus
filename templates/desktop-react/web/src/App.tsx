import { useEffect, useState, type SubmitEvent } from "react";
import { add, all, exportNotes, toggle, type Note } from "./dafny";

export function App() {
  const [notes, setNotes] = useState<Note[]>([]);
  const [text, setText] = useState("");
  const [message, setMessage] = useState("");

  // What Dafny refuses comes here as an error, with its words.
  async function run(work: () => Promise<string | void>) {
    try { setMessage(await work() ?? ""); } catch (error) { setMessage((error as Error).message); }
  }

  useEffect(() => { void run(async () => setNotes(await all())); }, []);

  function submit(event: SubmitEvent) {
    event.preventDefault();
    void run(async () => {
      setNotes(await add(text));
      setText("");
    });
  }

  return <>
    <h1>Notes</h1>
    <form onSubmit={submit}>
      <input name="text" value={text} onChange={event => setText(event.target.value)} placeholder="What to remember" autoComplete="off" autoFocus />
      <button>Add</button>
    </form>
    <p role="status">{message}</p>
    <ul>
      {notes.map(note =>
        <li key={note.id}>
          <label className={note.done ? "done" : ""}>
            <input type="checkbox" checked={note.done} onChange={() => run(async () => setNotes(await toggle(note.id)))} />
            {note.text}
          </label>
        </li>)}
    </ul>
    <button type="button" onClick={() => run(async () => {
      const path = await exportNotes();
      return path ? `Written to ${path}` : "";
    })}>Export</button>
  </>;
}
