// Tries the script of Plus.PageDriver by itself: what a page cannot get at, and what happens when it hangs.
//   node driver.mjs PageDriver.dfy FOLDER    in a folder with Playwright, or with NODE_PATH; FOLDER is empty
import { spawn } from 'node:child_process';
import { mkdirSync, readFileSync, symlinkSync, writeFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { createServer } from 'node:http';

const [source, folder] = process.argv.slice(2);
const program = /const Program: string := @"([^]*?)"\n}/.exec(readFileSync(source, 'utf8'))[1].replaceAll('""', '"');
mkdirSync(folder + '/site.d/more', { recursive: true });
writeFileSync(folder + '/secret.json', '"outside"');
writeFileSync(folder + '/site.d/near.json', '"near"');
writeFileSync(folder + '/site.d/more/ñ.json', '"more"');
symlinkSync(folder + '/secret.json', folder + '/site.d/link.json');
let heard = 0;
const server = createServer((_, answer) => { heard++; answer.end(); }).on('upgrade', (_, socket) => { heard++; socket.destroy(); }).listen(0, '127.0.0.1');
await new Promise(done => server.on('listening', done));
const near = '127.0.0.1:' + server.address().port;
writeFileSync(folder + '/site.d/index.html', `<!doctype html><meta charset="utf-8"><body><p id="said"></p><button onclick="for(;;);">hang</button><script type="module">
  const read = path => import(path, { with: { type: 'json' } }).then(it => it.default, () => 'refused');
  const paths = ['/near.json', '/more/%C3%B1.json', '/..%2Fsecret.json', '/more/..%2F..%2Fsecret.json', '/%2e%2e%2fsecret.json', '/link.json', '/..%5Csecret.json', '/more', '/%', '/%00'];
  const all = []; for (const path of paths) all.push(await read(path));
  all.push(await new Promise(done => { const it = new WebSocket('ws://${near}'); it.onopen = () => setTimeout(() => done('open'), 100); it.onclose = () => done('closed'); }));
  all.push(await new Promise(done => { const it = new Image(); it.onload = () => done('picture'); it.onerror = () => done('no picture'); it.src = 'http://${near}/a.png'; }));
  document.querySelector('p').textContent = all.join(' ');
</script></body>`);

const driver = spawn(process.execPath, ['--input-type=module', '-e', program], { stdio: ['pipe', 'pipe', 'inherit'] });
const lines = createInterface({ input: driver.stdout })[Symbol.asyncIterator]();
const say = async (what, how = {}) => { driver.stdin.write(JSON.stringify({ what, ...how }) + '\n'); return JSON.parse((await lines.next()).value); };
const wrong = [];
const should = (words, is, expected) => { if (is !== expected) wrong.push(`${words}: ${is}, and not ${expected}`); };

should('start', (await say('start', { name: 'chromium', file: folder + '/site.d/index.html', waits: false })).error, undefined);
should('open', (await say('open', { path: '/' })).error, undefined);
let text = '';
const paragraph = ([name, , , , , , inside]) => name === 'p' ? inside.join('') : inside.filter(Array.isArray).map(paragraph).join('');
for (let i = 0; i < 100 && text === ''; i++) { await new Promise(done => setTimeout(done, 50)); text = paragraph((await say('look')).is.page); }
should('what the page read', text, 'near more' + ' refused'.repeat(8) + ' closed no picture');
should('requests that left the page', heard, 0);
// The click never comes back. Then nobody waits for it: the process ends by itself, and its browser too.
driver.stdin.write(JSON.stringify({ what: 'click', n: 2 }) + '\n');
await new Promise(done => setTimeout(done, 500));
const ended = new Promise(done => driver.on('exit', () => done('ended')));
driver.stdin.end();
should('a page that hangs, at the end', await Promise.race([ended, new Promise(done => setTimeout(done, 9000, 'still there'))]), 'ended');
driver.kill('SIGKILL');
server.close();
if (wrong.length) { console.error('FAILED page driver:\n  ' + wrong.join('\n  ')); process.exit(1); }
console.log('ok: a page gets only the files next to it, reaches no server, and cannot hold up the end');
process.exit(0);
