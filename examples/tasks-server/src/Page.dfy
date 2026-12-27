// The page at "/": the task list in a browser. It logs in with the token of an account and then has a session, in a
// cookie that the script cannot read. It uses the same API as the command line, and /live to notice changes.
module TasksPage {
  const Html := @"<!doctype html>
<html lang='en'>
<head>
<meta charset='utf-8'>
<meta name='viewport' content='width=device-width'>
<title>Tasks</title>
<style>
  body { font: 1rem system-ui, sans-serif; max-width: 40rem; margin: 2rem auto; padding: 0 1rem; color-scheme: light dark }
  ul { list-style: none; padding: 0 } li { padding: .3rem 0 } .done { text-decoration: line-through; opacity: .6 }
  form { display: flex; gap: .5rem } input[type=text], input[type=password] { flex: 1 } [hidden] { display: none }
</style>
</head>
<body>
<h1>Tasks</h1>
<form id='login' hidden><input type='password' name='token' placeholder='Your token' aria-label='Your token' required><button>Log in</button></form>
<main id='app' hidden>
  <form id='add'><input type='text' name='title' placeholder='A new task' aria-label='A new task' maxlength='200' required><button>Add</button></form>
  <ul id='tasks'></ul>
  <p><span id='statistics'></span> · <a href='/export'>CSV</a> · <a href='/docs'>API</a> · <button id='logout'>Log out</button></p>
</main>
<p id='problem' role='alert'></p>
<script>
const $ = id => document.getElementById(id);
async function api(method, path, body) {
  const r = await fetch(path, { method, headers: body ? { 'Content-Type': 'application/json' } : {}, body: body && JSON.stringify(body) });
  if (r.status == 401) { show(false); }
  if (!r.ok) { throw new Error((await r.json().catch(() => ({}))).detail || 'Error ' + r.status); }
  return r.status == 204 ? null : r.json();
}
function show(inside) { $('app').hidden = !inside; $('login').hidden = inside; }
function attempt(work) { return async event => {
  if (event) { event.preventDefault(); }
  $('problem').textContent = '';
  try { await work(event); } catch (e) { $('problem').textContent = e.message; }
}; }
function line(task) {
  const li = document.createElement('li'), label = document.createElement('label'), box = document.createElement('input');
  const text = document.createElement('span');
  box.type = 'checkbox'; box.checked = task.done; text.textContent = ' ' + task.title + (task.project ? ' (' + task.project + ')' : '');
  text.className = task.done ? 'done' : '';
  box.onchange = attempt(() => api('PATCH', '/tasks/' + task.id, { done: box.checked }));
  label.append(box, text); li.append(label);
  return li;
}
const load = attempt(async () => {
  const page = await api('GET', '/tasks?size=100&sort=priority'), s = await api('GET', '/statistics');
  $('tasks').replaceChildren(...page.items.map(line));
  $('statistics').textContent = s.open + ' open, ' + s.done + ' done, ' + s.files + ' files';
  show(true);
  listen();
});
let socket;
function listen() {
  if (socket) { return; }
  socket = new WebSocket(location.origin.replace(/^http/, 'ws') + '/live');
  socket.onmessage = load;
  socket.onclose = () => { socket = null; if (!$('app').hidden) { setTimeout(load, 2000); } };
}
$('login').onsubmit = attempt(async event => {
  await api('POST', '/session', { token: event.target.token.value });
  event.target.reset();
  await load();
});
$('add').onsubmit = attempt(async event => {
  await api('POST', '/tasks', { title: event.target.title.value });
  event.target.reset();
});
$('logout').onclick = attempt(async () => { await api('DELETE', '/session'); show(false); if (socket) { socket.close(); } });
load();
</script>
</body>
</html>
"
}
