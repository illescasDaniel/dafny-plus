// The four jobs of ../README.md, in JavaScript for Node, with Fastify and better-sqlite3. One process for each core.
import cluster from "node:cluster";
import { readFileSync, createReadStream } from "node:fs";
import { availableParallelism } from "node:os";
import { createInterface } from "node:readline";
import { once } from "node:events";

const [job, ...a] = process.argv.slice(2);

async function write(text) { if (!process.stdout.write(text)) await once(process.stdout, "drain"); }

if (job === "words") {
  const bytes = readFileSync(a[0]);
  const text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  console.log(text.split("\n").length - 1, text.split(/\s+/).filter(w => w !== "").length, bytes.length, a[0]);
} else if (job === "filter") {
  let expected;
  try { expected = JSON.parse(a[1]); } catch { expected = a[1]; }
  let out = "";
  for await (const line of createInterface({ input: createReadStream(null, { fd: 0 }) })) {
    let value;
    try { value = JSON.parse(line); } catch { continue; }
    if (value?.[a[0]] === expected) out += line + "\n";
    if (out.length > 65536) { await write(out); out = ""; }
  }
  await write(out);
} else if (job === "csv2json") {
  const { parse } = await import("csv-parse/sync");
  let out = "";
  for (const row of parse(readFileSync(0), { columns: true })) {
    out += JSON.stringify(row) + "\n";
    if (out.length > 65536) { await write(out); out = ""; }
  }
  await write(out);
} else if (job === "serve") {
  const { default: Database } = await import("better-sqlite3");
  const db = new Database(a[1], { timeout: 5000 });
  db.pragma("journal_mode = WAL"); db.pragma("synchronous = NORMAL");
  if (cluster.isPrimary) {
    db.exec("CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, text TEXT NOT NULL, created INTEGER NOT NULL)");
    for (let i = 0; i < availableParallelism(); i++) cluster.fork();
    process.on("SIGTERM", () => { for (const w of Object.values(cluster.workers)) w.kill(); process.exit(0); });
  } else {
    const { default: Fastify } = await import("fastify");
    const one = db.prepare("SELECT id, text, created FROM notes WHERE id = ?");
    const many = db.prepare("SELECT id, text, created FROM notes ORDER BY id DESC LIMIT ?");
    const add = db.prepare("INSERT INTO notes (text, created) VALUES (?, ?)");
    const noteOf = row => ({ id: row.id, text: row.text, created: new Date(row.created).toISOString() });
    const Note = { type: "object", properties: { id: { type: "integer" }, text: { type: "string" }, created: { type: "string" } } };
    const app = Fastify();
    app.get("/notes/:id", { schema: { params: { type: "object", properties: { id: { type: "integer", minimum: 0 } } }, response: { 200: Note } } },
      (request, reply) => {
        const row = one.get(request.params.id);
        return row ? reply.send(noteOf(row)) : reply.code(404).send({ title: "Not Found", status: 404, detail: "There is no such note." });
      });
    app.get("/notes", { schema: { querystring: { type: "object", properties: { limit: { type: "integer", minimum: 1, maximum: 100, default: 20 } } },
      response: { 200: { type: "array", items: Note } } } }, (request, reply) => reply.send(many.all(request.query.limit).map(noteOf)));
    app.post("/notes", { schema: { body: { type: "object", required: ["text"], properties: { text: { type: "string", minLength: 1, maxLength: 1000 } } },
      response: { 201: Note } } }, (request, reply) => {
        const now = Date.now();
        const id = add.run(request.body.text, now).lastInsertRowid;
        return reply.code(201).header("Location", "/notes/" + id).send(noteOf({ id, text: request.body.text, created: now }));
      });
    await app.listen({ port: Number(a[0]), host: "127.0.0.1" });
  }
}
