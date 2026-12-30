// The measurements, the same for every framework. The adapter.js next to this file is that of the framework, and calls `run`:
//
//   run({
//     ways: { fetch: byFetch(""), calls: {...} },   // how the page can ask the program; all have the same five functions
//     plan: () => ...,                              // the first call: what to do, as JSON text (the variable BENCH_PLAN)
//     ready: milliseconds => ...,                   // tells the program when that was answered, in milliseconds since 1970
//     done: text => ...,                            // the results as JSON text: the program prints them, and ends
//   })
//
// A way has:
//   now(i)                 "I NANOSECONDS": the number of the call, and the clock of the program
//   download(size)         the first `size` bytes of the data below, as Uint8Array
//   upload(bytes)          "LENGTH LAST": how many bytes came, and the last of them
//   total(order)           { count, sum } of { items: [{ id, name, price }] }
//
// WebKit rounds performance.now() to a millisecond. So the time of one small call is not taken here: calls go one after the other, and the
// time from one answer of the program to its next is one whole round.

const datum = i => (i * 7 + (i >>> 8)) % 251;     // each program makes the same bytes

export function byFetch(base) {
  const ask = async (path, options) => {
    const answer = await fetch(base + path, { cache: "no-store", ...options });
    if (!answer.ok) throw new Error(path + " answers " + answer.status);
    return answer;
  };
  let asked = 0;     // no address is used twice
  return {
    now: async i => (await ask("/api/now?i=" + i)).text(),
    download: async size => new Uint8Array(await (await ask("/api/data?size=" + size + "&n=" + asked++)).arrayBuffer()),
    // No Content-Type for either: with one, a browser asks another origin for permission first, and the scheme of Tauri is one.
    upload: async bytes => (await ask("/api/upload?n=" + asked++, { method: "POST", body: bytes })).text(),
    total: async order => (await ask("/api/total?n=" + asked++, { method: "POST", body: JSON.stringify(order) })).json(),
  };
}

// For frameworks that only pass JSON: with what the browser has for it, which is much faster than a loop over atob().
export const toBase64 = bytes => bytes.toBase64();
export const fromBase64 = text => Uint8Array.fromBase64(text);

function check(isTrue, what) { if (!isTrue) throw new Error("wrong answer: " + what); }

const middle = numbers => numbers[Math.floor(numbers.length / 2)];
const within = (numbers, share) => numbers[Math.min(numbers.length - 1, Math.ceil(numbers.length * share) - 1)];

async function now(way, i) {
  const [number, time] = (await way.now(i)).split(" ");
  check(number === String(i), "now " + i + " says " + number);
  return Number(time);
}

const measurements = {
  // One after the other: microseconds for each.
  async small(way, count) {
    for (let i = 0; i < 200; i++) await now(way, i);
    const rounds = [], from = performance.now();
    let last = await now(way, 200);
    for (let i = 1; i <= count; i++) {
      const time = await now(way, 200 + i);
      rounds.push((time - last) / 1000);
      last = time;
    }
    const elapsed = performance.now() - from;
    rounds.sort((a, b) => a - b);
    check(rounds[0] > 0, "a clock that stands still");
    return { median: middle(rounds), p99: within(rounds, 0.99), mean: elapsed * 1000 / (count + 1) };
  },

  // 32 at the same time: calls per second.
  async parallel(way, count) {
    let next = 0;
    const from = performance.now();
    await Promise.all(Array.from({ length: 32 }, async () => { while (next < count) await now(way, 100000 + next++); }));
    return { rate: count * 1000 / (performance.now() - from) };
  },

  // 10 MB from the program: MB/s. The size is another one each time, so an old answer would be seen.
  async download(way, count) {
    const size = 10_000_000, first = await way.download(size + 999);
    check(first.length === size + 999, "a download of " + first.length);
    for (let i = 0; i < first.length; i++) { if (first[i] !== datum(i)) check(false, "byte " + i + " of a download"); }
    let bytes = 0;
    const from = performance.now();
    for (let n = 0; n < count; n++) {
      const data = await way.download(size + n);
      check(data.length === size + n && data[size - 1 - n] === datum(size - 1 - n), "download " + n + " has " + data.length);
      bytes += data.length;
    }
    return { rate: bytes / 1000 / (performance.now() - from) };
  },

  // 1 MB to the program: MB/s. The last byte is another one each time.
  async upload(way, count) {
    const data = Uint8Array.from({ length: 1_000_000 }, (_, i) => datum(i));
    const send = async n => {
      data[data.length - 1] = n;
      const answer = await way.upload(data);
      check(answer === data.length + " " + n, "upload " + n + " says " + answer);
    };
    for (let n = 0; n < 3; n++) await send(200 + n);
    const from = performance.now();
    for (let n = 0; n < count; n++) await send(n);
    return { rate: count * data.length / 1000 / (performance.now() - from) };
  },

  // 1000 objects to the program, which reads them and answers with two numbers: calls per second.
  async json(way, count) {
    const items = Array.from({ length: 1000 }, (_, i) => ({ id: i + 1, name: "Item number " + (i + 1), price: (100 + (i * 37) % 9900) / 100 }));
    const cents = items.reduce((sum, item) => sum + Math.round(item.price * 100), 0) - Math.round(items[0].price * 100);
    const send = async n => {
      items[0].price = (100 + n) / 100;
      const answer = await way.total({ items });
      check(answer.count === 1000 && Math.round(answer.sum * 100) === cents + 100 + n, "json " + n + " says " + JSON.stringify(answer));
    };
    for (let n = 0; n < 10; n++) await send(1000 + n);
    const from = performance.now();
    for (let n = 0; n < count; n++) await send(n);
    return { rate: count * 1000 / (performance.now() - from), bytes: JSON.stringify({ items }).length };
  },
};

export async function run({ ways, plan, ready, done }) {
  const running = Date.now();
  const loaded = new Promise(resolve => { if (document.readyState === "complete") resolve(); else addEventListener("load", resolve); })
    .then(() => Date.now());
  const state = document.getElementById("state");
  const results = { ways: {}, agent: navigator.userAgent };
  try {
    const [[text, answered], done] = await Promise.all([Promise.resolve(plan()).then(text => [text, Date.now()]), loaded]);
    const at = Date.now(), todo = JSON.parse(text);
    // Where the time went until here: the page was asked for, this script runs, the page has loaded, and the program has answered.
    results.times = { asked: performance.timeOrigin, running, loaded: done, answered };
    await ready(at);
    // Nothing happens in this time: the runner looks at the memory.
    await new Promise(resolve => setTimeout(resolve, todo.wait));
    for (const name of todo.backwards ? Object.keys(ways).reverse() : Object.keys(ways)) {
      results.ways[name] = {};
      for (const [what, count] of Object.entries(todo.counts)) {
        state.textContent = name + ": " + what;
        try {
          results.ways[name][what] = await measurements[what](ways[name], count);
        } catch (error) {
          results.ways[name][what] = { error: String(error) };
        }
      }
    }
  } catch (error) {
    results.error = String(error);
  }
  state.textContent = "Done";
  await done(JSON.stringify(results));
}
