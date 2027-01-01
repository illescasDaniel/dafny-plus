"""Clicks and types in the page as a user does, in a real Chrome: check.py CHROME PAGE.html. Needs nothing but Python: it talks to Chrome over a pipe."""
import json, os, pathlib, subprocess, sys, tempfile, time

chrome, page = sys.argv[1], pathlib.Path(sys.argv[2]).resolve().as_uri()
profile = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
theirs, ours = os.pipe()
mine, yours = os.pipe()
process = subprocess.Popen(["bash", "-c", f'exec "$@" 3<&{theirs} 4>&{yours}', "chrome", chrome, "--headless", "--no-sandbox", "--disable-gpu", "--remote-debugging-pipe",
                            "--disable-field-trial-config", "--window-size=1000,800", f"--user-data-dir={profile.name}", "about:blank"], pass_fds=(theirs, yours), stderr=subprocess.DEVNULL)
os.close(theirs); os.close(yours)
rest, count, session = b"", 0, None


def ask(method, **params):
    global rest, count
    count += 1
    message = {"id": count, "method": method, "params": params} | ({"sessionId": session} if session else {})
    os.write(ours, json.dumps(message).encode() + b"\0")
    while True:
        while b"\0" not in rest:
            more = os.read(mine, 1 << 16)
            if not more: sys.exit("FAILED page-events: Chrome is gone")
            rest += more
        first, rest = rest.split(b"\0", 1)
        reply = json.loads(first)
        if reply.get("id") == count:
            if "error" in reply: sys.exit(f"FAILED page-events: {method}: {reply['error']}")
            return reply["result"]


def run(code):
    result = ask("Runtime.evaluate", expression=code, returnByValue=True)
    if "exceptionDetails" in result: sys.exit(f"FAILED page-events: {code}: {result['exceptionDetails']}")
    return result["result"].get("value")


failed = 0


def expect(what, code, wanted):
    """Waits for it, two seconds at most."""
    global failed
    end = time.time() + 2
    while (is_ := run(code)) != wanted and time.time() < end: time.sleep(0.02)
    if is_ != wanted: failed += 1; print(f"FAILED page-events: {what}: {is_!r} and not {wanted!r}", file=sys.stderr)


def text(name): return f"document.getElementById('{name}').textContent"
def value(name): return f"document.getElementById('{name}').value"


def click(name):
    x, y = run(f"(e => {{ e.scrollIntoView({{ block: 'nearest' }}); const r = e.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; }})(document.getElementById('{name}'))")
    for kind in "mousePressed", "mouseReleased": ask("Input.dispatchMouseEvent", type=kind, x=x, y=y, button="left", clickCount=1)


def key(name, code):
    for kind in "rawKeyDown", "keyUp": ask("Input.dispatchKeyEvent", type=kind, key=name, code=name, windowsVirtualKeyCode=code)


def write(name, letters):
    click(name)
    for letter in letters: ask("Input.insertText", text=letter); time.sleep(0.03)


target = ask("Target.createTarget", url=page)["targetId"]
session = ask("Target.attachToTarget", targetId=target, flatten=True)["sessionId"]
expect("the page", "!!document.getElementById('rows')", True)

for wanted in "yes", "no", "yes":
    click("tick")
    expect("a tick is said", text("ticked"), wanted)
    expect("a tick is shown", "document.getElementById('tick').checked", wanted == "yes")
click("stays")
expect("a box that nobody listens to", "document.getElementById('stays').checked", True)
expect("a timer with the name of an event", text("beats"), "often")
write("lazy", "hello")
time.sleep(0.2)   # the timer changes another attribute of this field meanwhile
expect("letters stay until the change", value("lazy"), "hello")
expect("no change yet", text("lazily"), "")
key("Tab", 9)
expect("the change", text("lazily"), "hello")
write("bound", "h\u00e9\U0001f600")
expect("each letter", text("boundly"), "h\u00e9\U0001f600")
write("loud", "abc")
expect("what the view makes of it", value("loud"), "ABC")
write("fixed", "x")
key("Tab", 9)
expect("a field that is always the same", value("fixed"), "fixed")
click("choice")
key("ArrowDown", 40); key("Enter", 13)
expect("a choice", text("chosen"), "c")
expect("the choice is shown", value("choice"), "c")
run("dispatchEvent(new Event('beat'))")
expect("two that listen to one event", text("sizes"), "1 1")
expect("functions in functions see the new values", text("rows"), "1:32:3")
click("open")
expect("a first value for what is not shown yet", value("draft"), "preset")
expect("the keyboard is there", "document.activeElement.id", "draft")
expect("a page from a file begins at", text("path"), "/")
click("notes")
expect("a link", text("path"), "/notes?a=1")
click("next")
expect("next to it", text("path"), "/notes?a=2")
run("history.back()")
expect("back", text("path"), "/notes?a=1")
run("history.back()")
expect("and back", text("path"), "/")
expect("the page is still the same one", text("chosen"), "c")
expect("a slider with a limit", value("range"), "150")
expect("a slider with steps", value("steps"), "1.5")
expect("a choice that is not there", "document.getElementById('blank').selectedIndex", -1)
expect("a class in a drawing", "document.getElementById('foreign').getAttribute('class')", "inside")
expect("names out of an answer", "['circle', 'named'].map(id => document.getElementById(id).localName).join() + document.getElementById('named').lang", "circle,emde")
click("named")
expect("an event out of an answer", text("n"), "1")
expect("the choice of nothing", "document.getElementById('blank').selectedIndex", 0)
click("many")
expect("many tasks at once", text("n"), "20001")
click("r2")
run("window.moved = []; new MutationObserver(all => all.forEach(one => one.addedNodes.forEach(row => moved.push(row.firstChild.id)))).observe(document.getElementById('list'), { childList: true })")
key("Escape", 27)
expect("a row that moves keeps the focus", "[...document.querySelectorAll('#list input')].map(e => e.id).join() + ' ' + document.activeElement.id", "r1,r3,r2,r4 r2")
expect("the rows that stay are left alone", "moved.join()", "r3")
run("addEventListener('error', e => window.said = e.message)")
click("clash")
expect("no mistake yet", "window.said ?? ''", "")
run("e => 0"); run(f"{value('bound')} = ''")
write("bound", "text")
click("clash")
expect("two states with one name", "(window.said ?? '').includes('Two states of one component have the same name')", True)
process.terminate(); process.wait()
if failed: sys.exit(1)
print("ok: clicks, keys, timers and addresses, in Chrome")
