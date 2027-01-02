// The other side of Plus.PageBrowser: a program for Node that drives a browser with Playwright. It reads what to do as lines of JSON and answers each with
// one, {"is": ...} or {"error": "..."}. What something on the page is called and whether a check holds is not said here but in Plus.Seen and Plus.PageTest.
module Plus.PageDriver {
  const Program: string := @"
import { createRequire } from 'node:module';
import { createInterface } from 'node:readline';
import { readFileSync, realpathSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join, resolve, sep } from 'node:path';

// Runs in the page: what is there, as a tree, and the elements by their numbers for what comes next. `styles`: the properties of CSS to tell of each.
const look = styles => {
  const unknown = styles.find(name => !CSS.supports(name, 'initial'));
  if (unknown !== undefined) return { unknown };
  const seen = globalThis.plusSeen = [];
  const tree = node => {
    if (node.nodeType === 3) return node.data;
    if (node.nodeType !== 1 || ['SCRIPT', 'STYLE', 'TEMPLATE', 'HEAD'].includes(node.tagName.toUpperCase())) return null;
    seen.push(node);
    const computed = styles.map(name => ['computed ' + name, getComputedStyle(node).getPropertyValue(name)]);   // see Seen.Style
    return [node.localName, [...node.attributes].map(a => [a.name, a.value]).concat(computed), typeof node.value === 'string' ? node.value : '', node.checked === true,
      // The options of a list that is not open are as visible as the list.
      (node.localName.startsWith('opt') && node.closest('select') || node).checkVisibility({ opacityProperty: true, visibilityProperty: true }), node === document.activeElement, [...node.childNodes].map(tree).filter(n => n !== null)];
  };
  const page = tree(document.body);
  return { page, address: location.pathname + location.search + location.hash };
};

let hasProgram = false, browser, context, page, site = 'https://page.test', html = null, folder = '', clock = false, time = 0;
const answers = new Map(), waiting = [], asked = [], errors = [], calls = new Map(), scripts = new Map(), saved = [];
const around = {};   // the size of the window, light or dark, and the time zone, when a step says them

const load = () => {
  const places = [join(resolve('e2e'), 'x.js'), join(resolve('.'), 'x.js')];
  try { places.push(join(execFileSync('npm', ['root', '-g'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim(), 'x.js')); } catch { /* no npm */ }
  for (const place of places) for (const name of ['playwright', '@playwright/test', 'playwright-core']) {
    try { return createRequire(place)(name); } catch (e) { if (e.code !== 'MODULE_NOT_FOUND') throw e; }
  }
  throw new Error('there is no Playwright in this folder: npm install --prefix e2e @playwright/test');
};

// A file next to the page, or null. The browser takes .. out of an address, but not ..%2F, and a link can lead somewhere else: so what counts is where it really is.
const beside = url => {
  try {
    const there = realpathSync(join(folder, decodeURIComponent(new URL(url).pathname)));
    return url.startsWith(site + '/') && there.startsWith(folder + sep) && statSync(there).isFile() ? there : null;
  } catch { return null; }
};
const reply = (route, answer) => answer.status === 0 ? route.abort() : route.fulfill({ status: answer.status, body: answer.body, contentType: 'application/json; charset=utf-8' });
const keyOf = url => url.startsWith(site + '/') ? url.slice(site.length) : url;
const onRequest = route => {
  const request = route.request(), key = keyOf(request.url());
  if (request.isNavigationRequest() || (html === null && !['fetch', 'xhr'].includes(request.resourceType()))) return html === null ? route.continue() : route.fulfill({ body: html, contentType: 'text/html; charset=utf-8' });
  if (!['fetch', 'xhr'].includes(request.resourceType())) {
    const there = beside(request.url());
    return there ? route.fulfill({ path: there }) : route.fulfill({ status: 404, body: '' });
  }
  asked.push({ verb: request.method(), url: key, body: request.postData() ?? '' });
  const answer = answers.get(request.method() + ' ' + key) ?? answers.get(' ' + key);
  if (answer) return reply(route, answer);
  if (html === null) return route.continue();
  waiting.push({ route, verb: request.method(), key });
};

const settle = (name, input) => new Promise((yes, no) => {
  const known = calls.get(name);
  asked.push({ verb: '', url: name, body: input });
  if (known) return known.error === undefined ? yes(known.json) : no(new Error(known.error));
  waiting.push({ call: name, yes, no });
});
// The scripts of the page are its own, but for those that the scenario answers. Each is heard. A page can also say window.scripts = {...}.
const onScripts = known => {
  const said = globalThis.plusSaid = new Map(known);
  let own = {};
  const going = globalThis.plusGoing = [];   // what was called and has no end yet
  const all = new Proxy({}, {
    set: (_, name, run) => { own[name] = run; return true; },
    has: (_, name) => said.has(name) || name in own,
    get: (_, name) => !said.has(name) && typeof own[name] !== 'function' || name in Object.prototype ? own[name] : function (...inputs) {
      globalThis.plusRan(name, JSON.stringify(inputs[0] ?? null));
      if (!said.has(name)) return own[name].apply(this, inputs);
      const { json, error } = said.get(name);
      if (json === undefined && error === undefined) return new Promise((yes, no) => going.push({ name, yes, no }));
      return error === undefined ? Promise.resolve(JSON.parse(json)) : Promise.reject(new Error(error));
    },
  });
  Object.defineProperty(globalThis, 'scripts', { configurable: true, get: () => all, set: it => { if (it !== all) own = it ?? {}; } });
};
const addScript = ([name, it]) => {
  globalThis.plusSaid.set(name, it);
  if (it.json === undefined && it.error === undefined) return;
  for (const one of globalThis.plusGoing.splice(0)) {
    if (one.name !== name) globalThis.plusGoing.push(one); else if (it.error === undefined) one.yes(JSON.parse(it.json)); else one.no(new Error(it.error));
  }
};

const begin = async () => {
  if (page) return;
  // The user is where it is always the same time.
  context = await browser.newContext({ acceptDownloads: false, ...html === null ? {} : { timezoneId: 'UTC', serviceWorkers: 'block' }, ...around, storageState: { cookies: [], origins: [{ origin: site, localStorage: saved.map(([name, value]) => ({ name: 'plus:' + name, value })) }] } });
  context.setDefaultTimeout(5000);
  await context.route('**/*', onRequest);
  if (html !== null) await context.routeWebSocket(() => true, socket => socket.close());
  // The functions of a desktop program around the page. A page that runs somewhere has them only when a step says so.
  if (html !== null || calls.size) {
    hasProgram = true;
    await context.exposeFunction('plusCall', async (name, input) => { try { return { json: await settle(name, input) }; } catch (e) { return { error: e.message }; } });
    await context.addInitScript(() => {
      globalThis.dafny = new Proxy({}, { get: (_, name) => name === 'then' ? undefined : async input => {
        const { json, error } = await globalThis.plusCall(String(name), JSON.stringify(input));
        if (error !== undefined) throw new Error(error);
        return JSON.parse(json);
      } });
    });
  }
  await context.exposeFunction('plusRan', (name, input) => { asked.push({ verb: 'script', url: name, body: input }); });
  await context.addInitScript(onScripts, [...scripts]);
  page = await context.newPage();
  page.on('pageerror', e => errors.push(e.message));
  page.on('console', m => { if (m.type() === 'error' && !m.text().startsWith('Failed to load resource')) errors.push(m.text()); });
  // It would go on between the two calls.
  if (clock) { await page.clock.install({ time: time - 60000 }); await page.clock.pauseAt(time); }
};
// Playwright says nothing when there is no page to go to.
const go = async (by, where) => {
  const isThere = await page.evaluate(by => { const all = globalThis.navigation; return !all?.currentEntry || !!all.entries()[all.currentEntry.index + by]; }, by);
  if (!isThere) throw new Error('there is no page to go ' + where + ' to');
  await (by < 0 ? page.goBack() : page.goForward());
};
const element = async n => (await page.evaluateHandle(n => globalThis.plusSeen[n], n)).asElement();

const does = {
  async start({ name, address, file, waits }) {
    clock = waits;
    if (address) site = address;
    if (file) { html = readFileSync(file, 'utf8'); folder = realpathSync(dirname(file)); }
    const kind = load()[name];
    if (!kind) throw new Error(name + ' is no browser: say chromium, firefox or webkit');
    const place = process.env.PLUS_BROWSER_PATH;   // of the browser, when it is not the one of Playwright
    if (place) { browser = await kind.launch({ executablePath: place }); return; }
    try { browser = await kind.launch(); } catch (e) {
      if (name !== 'chromium') throw e;
      try { browser = await kind.launch({ channel: 'chrome' }); } catch { throw e; }   // the one that is installed
    }
  },
  // From one place of a page to another one, a browser does not load it. An address that somebody types is loaded.
  async open({ path }) {
    await begin();
    const before = page.url().split('#')[0], isInside = before === new URL(site + path).href.split('#')[0] && path.includes('#');
    await page.goto(site + path);
    if (isInside) await page.reload();
  },
  async look({ styles = [] }) {
    const seen = await page.evaluate(look, styles);
    if (seen.unknown !== undefined) throw new Error('CSS has no property ' + seen.unknown + ': write it as there, such as background-color');
    return { ...seen, asked, errors };
  },
  async click({ n }) { await (await element(n)).click(); },
  async hover({ n }) { await (await element(n)).hover(); },
  async type({ n, text }) { await (await element(n)).fill(text); },
  async leave({ n }) {
    const isIn = await (await element(n)).evaluate(it => { const isIn = it === document.activeElement; it.blur(); return isIn; });
    if (!isIn) throw new Error('nobody is in it, so nobody can leave it');
  },
  async press({ n, text }) { await (await element(n)).press(text); },
  // A box that is drawn in another way is ticked by its label, as people do.
  async tick({ n, on }) {
    const box = await element(n), tag = await box.isVisible() ? null : (await box.evaluateHandle(box => box.labels?.[0])).asElement();
    await (tag ?? box).setChecked(on);
  },
  async choose({ n, text }) { await (await element(n)).selectOption(text); },
  async back() { await go(-1, 'back'); },
  async forward() { await go(1, 'forward'); },
  async reload() { await page.reload(); },
  // Bit by bit, so that a long time is not taken for a page that hangs. How long a bit is depends on how much the page does in it.
  async wait({ milliseconds }) {
    for (let left = milliseconds, bit = 1000; left > 0;) {
      const begun = Date.now(), now = Math.min(left, bit);
      await inTime(page.clock.runFor(now));
      left -= now;
      if (Date.now() - begun < 1000) bit *= 2; else bit = Math.max(1, bit / 2 | 0);
    }
  },
  async hear({ name }) { await page.evaluate(name => { globalThis.dispatchEvent(new Event(name)); }, name); },
  async at({ now }) { time = now; },
  async size({ width, height }) { around.viewport = { width, height }; await page?.setViewportSize(around.viewport); },
  async prefer({ scheme }) { around.colorScheme = scheme; await page?.emulateMedia({ colorScheme: scheme }); },
  async zone({ name }) { around.timezoneId = name; },
  async save({ name, text }) { saved.push([name, text]); },
  async answer({ verb, url, status, body }) {
    const answer = { status, body };
    answers.set(verb + ' ' + url, answer);
    for (const it of waiting.splice(0)) {
      if (it.route && it.key === url && (verb === '' || verb === it.verb)) await reply(it.route, answer).catch(() => {}); else waiting.push(it);
    }
  },
  async forget({ verb, url }) { answers.delete(verb + ' ' + url); },
  async script({ name, json, error }) {
    const it = [name, { json, error }];
    if (!page) { scripts.set(...it); return; }
    await context.addInitScript(addScript, it);   // for when it is loaded again
    await page.evaluate(addScript, it);
  },
  async forgetCall({ name }) { calls.delete(name); },
  async call({ name, json, error }) {
    if (page && html === null && !hasProgram) throw new Error('the page is open already, and thinks that there is no program: say this before');
    calls.set(name, { json, error });
    for (const it of waiting.splice(0)) {
      if (it.call === name) { if (error === undefined) it.yes(json); else it.no(new Error(error)); } else waiting.push(it);
    }
  },
};

// A page that never gives back what it was asked is no reason to wait for ever. At the end of the process, Playwright ends the browser too.
const inTime = work => { let clock; return Promise.race([work, new Promise((_, no) => { clock = setTimeout(() => no(new Error('the page does not answer: is there an endless loop?')), 20000); })]).finally(() => clearTimeout(clock)); };
process.stdin.on('end', () => setTimeout(() => process.exit(1), 4000).unref());

for await (const line of createInterface({ input: process.stdin })) {
  let said;
  try {
    const { what, ...how } = JSON.parse(line), work = does[what](how);
    // The first start of a browser can take long, and so can a long time of the page.
    said = { is: await (what === 'start' || what === 'wait' ? work : inTime(work)) ?? null };
  } catch (e) { said = { error: e.message.replace(/\u001b\[\d*m/g, '').split('\n')[0].slice(0, 500) }; }
  process.stdout.write(JSON.stringify(said) + '\n');
}
await browser?.close();
process.exit(0);
"
}
