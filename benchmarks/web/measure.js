// Drives Chromium for run.py: a line of JSON comes in, a line of JSON goes out. See README.md for what the values mean.
//
//   {"do": "browser"}                                      a new browser; the old one ends
//   {"do": "check", "dist": F, "reference": true|false}    all operations once: is each table that of the reference, are the rows keyed?
//   {"do": "operation", "dist": F, "operation": "create"}  one sample, in a new page: total, script, paint and work in ms
//   {"do": "start", "dist": F}                             one sample: ms from the navigation until 1000 rows are painted
//   {"do": "memory", "dist": F}                            one sample: the heap when empty, with 1000 rows, and after 5 cycles
//   {"do": "sizes", "dist": F}                             bytes of the scripts
const { chromium } = require("playwright");
const { createServer } = require("node:http");
const { readFileSync, readdirSync } = require("node:fs");
const { createInterface } = require("node:readline");
const { extname, join, normalize } = require("node:path");
const zlib = require("node:zlib");

const executable = process.env.BENCH_CHROMIUM || "/opt/pw-browsers/chromium";
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

// ---- the operations: those of js-framework-benchmark, with its warmups and its factors for a slower processor

const rowsAre = (count, first) => `document.querySelectorAll("tbody>tr").length === ${count}`
  + (first ? ` && document.querySelector("tbody>tr>td").textContent === "${first}"` : "");
const cell = (row, column) => `tbody>tr:nth-of-type(${row})>td:nth-of-type(${column})`;
const textIs = (row, column, text) => `document.querySelector("${cell(row, column)}").textContent === "${text}"`;
const isRed = (row) => `document.querySelectorAll("tbody>tr.danger").length === 1 && document.querySelector("tbody>tr:nth-of-type(${row})").className === "danger"`;

const run = (first) => ["#run", rowsAre(1000, first)];
const clear = ["#clear", rowsAre(0)];
const times = (count, step) => Array.from({ length: count }, (_, i) => step(i)).flat();
const cycles = times(5, (i) => [run(i * 1000 + 1), clear]);
const marks = (count) => [`#update`, `document.querySelector("${cell(991, 2)}").textContent.endsWith("${" !!!".repeat(count)}")`];
const swap = (second) => ["#swaprows", `${textIs(2, 1, second)} && ${textIs(999, 1, 1001 - second)}`];
const remove = (row, next) => [`${cell(row, 3)}>a>span`, textIs(row, 1, next)];

// A step is what is clicked, and what is true when it is done. `same` compares the rows before and after: what must hold when they are keyed.
const operations = {
  create: { before: cycles, step: run(5001), same: "true" },
  replace: { before: times(5, (i) => [run(i * 1000 + 1)]), step: run(5001), same: "now.every((row) => !old.includes(row))" },
  update: { before: [run(1), ...times(3, (i) => [marks(i + 1)])], step: marks(4), slower: 4, same: "now.every((row, i) => row === old[i])" },
  select: {
    before: [run(1), [`${cell(5, 2)}>a`, isRed(5)]], step: [`${cell(2, 2)}>a`, isRed(2)], slower: 4, same: "now.every((row, i) => row === old[i])",
  },
  swap: {
    before: [run(1), ...times(6, (i) => [swap(i % 2 ? 2 : 999)])], step: swap(999), slower: 4,
    same: "now.every((row, i) => row === old[i === 1 ? 998 : i === 998 ? 1 : i])",
  },
  remove: {
    before: [run(1), ...times(5, (i) => [remove(9 - i, 10)]), remove(6, 12)], step: remove(4, 10), slower: 2,
    same: "now.every((row, i) => row === old[i < 3 ? i : i + 1])",
  },
  create10000: { before: cycles, step: ["#runlots", rowsAre(10000, 5001)], same: "true" },
  append: { before: [...cycles, run(5001)], step: ["#add", rowsAre(2000, 5001)], same: "old.every((row, i) => row === now[i])" },
  clear: { before: [...cycles, run(5001)], step: clear, slower: 4, same: "true" },
};

// ---- a server for the folders of the implementations: /0/ is the first one that was asked for

const folders = [];
const types = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".mjs": "text/javascript", ".css": "text/css", ".wasm": "application/wasm" };
const server = createServer((request, response) => {
  const [, folder, path] = /^\/(\d+)\/([^?]*)/.exec(request.url) ?? [];
  try {
    const body = readFileSync(join(folders[folder], normalize("/" + path)));
    response.writeHead(200, { "Content-Type": types[extname(path)] ?? "application/octet-stream", "Cache-Control": "no-store" }).end(body);
  } catch {
    response.writeHead(404).end();
  }
});

function address(dist) {
  if (!folders.includes(dist)) folders.push(dist);
  return `http://127.0.0.1:${server.address().port}/${folders.indexOf(dist)}/index.html`;
}

// ---- a page. Everything goes through the protocol of the devtools, so that nothing of Playwright is in the heap of the page.

let browser;

class Tab {
  static async open() {
    const tab = new Tab();
    tab.context = await browser.newContext({ viewport: { width: 1000, height: 800 } });
    tab.page = await tab.context.newPage();
    tab.errors = [];
    tab.page.on("pageerror", (error) => tab.errors.push(error.message));
    tab.devtools = await tab.context.newCDPSession(tab.page);
    return tab;
  }

  static async with(work) {
    const tab = await Tab.open();
    try {
      return await work(tab);
    } finally {
      await tab.context.close();
    }
  }

  async load(url) {
    await this.page.goto(url);
    await this.until(`document.querySelector("#run") !== null`);
  }

  async ask(expression) {
    const { result, exceptionDetails } = await this.devtools.send("Runtime.evaluate", { expression, returnByValue: true });
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
    return result.value;
  }

  async until(expression, pause = 10) {
    const end = Date.now() + 30000;
    while (!await this.ask(`{ let is = false; try { is = ${expression} } catch {} is }`)) {
      if (this.errors.length) throw new Error("in the page: " + this.errors[0]);
      if (Date.now() > end) throw new Error("not true within 30 s: " + expression);
      await sleep(pause);
    }
  }

  async point(selector) {
    const [x, y] = await this.ask(`{
      const at = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect();
      [at.x + at.width / 2, at.y + at.height / 2]
    }`);
    await this.page.mouse.move(x, y);
  }

  async press() {
    await this.page.mouse.down();
    await this.page.mouse.up();
  }

  async take([selector, done]) {
    await this.point(selector);
    await this.press();
    await this.until(done);
  }

  slower(factor) {
    return this.devtools.send("Emulation.setCPUThrottlingRate", { rate: factor });
  }

  collect() {
    return this.devtools.send("HeapProfiler.collectGarbage");
  }

  /** What `work` made the browser do, until the frame after it is over. */
  async trace(work) {
    await browser.startTracing(this.page, { categories: ["blink.user_timing", "devtools.timeline", "disabled-by-default-devtools.timeline"] });
    let buffer;
    try {
      await work();
      await sleep(100);
      await this.ask("0");     // waits for the frame, if it still runs
      await sleep(40);
    } finally {
      buffer = await browser.stopTracing();
    }
    return JSON.parse(buffer.toString()).traceEvents;
  }

  table() {
    return this.ask(`(${serialized})(document.querySelector(".container"))`);
  }
}

/** Elements with their attributes, and text. Without comments and empty text, which some frameworks use as marks, and without class="". */
function serialized(node) {
  const lines = [];
  const add = (node) => {
    if (node.nodeType === Node.TEXT_NODE && node.data.trim()) lines.push(node.data);
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    const attributes = [...node.attributes].filter((it) => it.name !== "class" || it.value).map((it) => ` ${it.name}="${it.value}"`).sort();
    lines.push(`<${node.localName}${attributes.join("")}>`);
    node.childNodes.forEach(add);
    lines.push(`</${node.localName}>`);
  };
  add(node);
  return lines.join("\n");
}

// ---- what a trace says. The names of the events and the rule for the end are those of timeline.ts in js-framework-benchmark.

const scripts = ["EventDispatch", "EvaluateScript", "v8.evaluateModule", "FunctionCall", "TimerFire", "FireIdleCallback", "FireAnimationFrame",
  "RunMicrotasks", "V8.Execute"];
const paints = ["UpdateLayoutTree", "Layout", "Commit", "Paint", "Layerize", "PrePaint"];
const changes = ["EvaluateScript", "v8.evaluateModule", "FunctionCall", "TimerFire", "FireAnimationFrame", "Layout"];

class NoFrame extends Error {}

/** ms from `start` to the end of the first commit after the last change, and how much of it was script; style, layout and paint; and both. */
function measured(events, start, from) {
  const ours = (it) => it.name === "EvaluateScript" && !it.args.data?.url;     // what `ask` runs has no address
  const mine = events.filter((it) => it.ph === "X" && it.pid === start.pid && it.tid === start.tid && it.ts >= start.ts && !ours(it))
    .map((it) => ({ ...it, end: it.ts + it.dur }));
  const commits = mine.filter((it) => it.name === "Commit" && it.ts > from).sort((a, b) => a.ts - b.ts);
  const last = Math.max(from, ...mine.filter((it) => changes.includes(it.name)).map((it) => it.end));
  const commit = commits.find((it) => it.ts >= last) ?? commits.at(-1);
  if (!commit) throw new NoFrame("no frame in the trace");
  const length = (names) => {
    let sum = 0, reached = start.ts;
    for (const it of mine.filter((it) => names.includes(it.name) && it.ts <= commit.end).sort((a, b) => a.ts - b.ts)) {
      if (it.end > reached) sum += it.end - Math.max(it.ts, reached);
      reached = Math.max(reached, it.end);
    }
    return sum / 1000;
  };
  return { total: (commit.end - start.ts) / 1000, script: length(scripts), paint: length(paints), work: length([...scripts, ...paints]) };
}

/** The first frame can come late when others use the processor. Then the sample is made again. */
async function again(sample) {
  for (let turn = 1; ; turn++) {
    try {
      return await Tab.with(sample);
    } catch (error) {
      if (!(error instanceof NoFrame) || turn === 5) throw error;
    }
  }
}

// ---- what run.py can ask for

const expected = {};     // the tables of the reference

function compare(name, table) {
  if (table === expected[name]) return;
  const [is, should] = [table.split("\n"), expected[name].split("\n")];
  const at = should.findIndex((line, i) => line !== is[i]);
  throw new Error(`not the table of the reference: ${JSON.stringify(is[at])} instead of ${JSON.stringify(should[at])}, in line ${at + 1} of ${should.length}`);
}

const first_line = (error) => error.message.split("\n")[0];

const answers = {
  async browser() {
    await browser?.close();
    browser = await chromium.launch({ executablePath: executable, headless: true, args: ["--window-size=1000,800", "--enable-benchmarking"] });
    return { version: browser.version() };
  },

  async check({ dist, reference }) {
    const failed = {};
    const attempt = async (name, work) => {
      try {
        await Tab.with(async (tab) => {
          await work(tab);
          const table = await tab.table();
          if (reference) expected[name] = table;
          compare(name, table);
        });
      } catch (error) {
        failed[name] = first_line(error);
      }
    };
    for (const [name, { before, step, same }] of Object.entries(operations)) {
      await attempt(name, async (tab) => {
        await tab.load(address(dist));
        for (const one of before) await tab.take(one);
        await tab.ask(`window.old = [...document.querySelectorAll("tbody>tr")]; 0`);
        await tab.take(step);
        if (!await tab.ask(`{ const now = [...document.querySelectorAll("tbody>tr")]; ${same} }`)) throw new Error("the rows are not keyed");
      });
    }
    await attempt("start", async (tab) => {
      await tab.load(address(dist) + "?rows=1000");
      await tab.until(rowsAre(1000, 1));
    });
    return { failed };
  },

  operation: ({ dist, operation }) => again(async (tab) => {
    const { before, step: [selector, done], slower = 1 } = operations[operation];
    await tab.load(address(dist));
    for (const one of before) await tab.take(one);
    await tab.point(selector);
    await tab.collect();
    await tab.slower(slower);
    const events = await tab.trace(async () => {
      await tab.press();
      await tab.until(done);
    });
    await tab.slower(1);
    compare(operation, await tab.table());
    const clicks = events.filter((it) => it.name === "EventDispatch" && it.args.data.type === "click");
    if (clicks.length !== 1) throw new Error(`${clicks.length} clicks in the trace`);
    return measured(events, clicks[0], clicks[0].ts + clicks[0].dur);
  }),

  start: ({ dist }) => again(async (tab) => {
    const url = address(dist) + "?rows=1000";
    await tab.slower(4);
    const events = await tab.trace(async () => {
      await tab.page.goto(url, { waitUntil: "commit" });
      await tab.until(rowsAre(1000, 1), 25);
    });
    await tab.slower(1);
    compare("start", await tab.table());
    const start = events.find((it) => it.name === "navigationStart" && it.args.data?.documentLoaderURL === url);
    return measured(events, start, start.ts);
  }),

  memory: ({ dist }) => Tab.with(async (tab) => {
    const used = async () => {
      await sleep(100);
      await tab.collect();
      const { usedSize, embedderHeapUsedSize } = await tab.devtools.send("Runtime.getHeapUsage");
      return { heap: usedSize, dom: embedderHeapUsedSize };
    };
    await tab.load(address(dist));
    const empty = await used();
    await tab.take(run(1));
    const full = await used();
    for (const one of [clear, ...cycles.slice(2)]) await tab.take(one[0] === "#run" ? ["#run", rowsAre(1000)] : one);
    return { empty, full, cycles: await used() };
  }),

  async sizes({ dist }) {
    const files = readdirSync(dist, { recursive: true }).filter((file) => /\.m?js$/.test(file)).map((file) => readFileSync(join(dist, file)));
    const sum = (packed) => files.reduce((bytes, file) => bytes + packed(file).length, 0);
    const brotli = { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 11 } };
    return { raw: sum((it) => it), gzip: sum((it) => zlib.gzipSync(it, { level: 9 })), brotli: sum((it) => zlib.brotliCompressSync(it, brotli)) };
  },
};

async function main() {
  await new Promise((ready) => server.listen(0, "127.0.0.1", ready));
  for await (const line of createInterface({ input: process.stdin })) {
    const request = JSON.parse(line);
    let answer;
    try {
      answer = await answers[request.do](request);
    } catch (error) {
      answer = { error: first_line(error) };
    }
    console.log(JSON.stringify(answer));
  }
  await browser?.close();
  server.close();
}

main();
