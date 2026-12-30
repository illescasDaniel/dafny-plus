#!/usr/bin/env python3
"""Runs the same page in desktop programs of several frameworks, and prints two tables. See README.md. Linux only.

  benchmarks/desktop/run.py                  builds what is not built, and measures: about 15 minutes
  benchmarks/desktop/run.py --quick          one start of each with fewer calls: about a minute, and only good to see that all of it works
  benchmarks/desktop/run.py --only plus-desktop,Electron --starts 3
  benchmarks/desktop/run.py --build          builds again, and does not measure

A start counts only when the machine was idle before and after it, so with others at work there it takes longer.

Writes build/results.md and build/results.json (results-quick with --quick), with what every single start gave.
"""
import argparse, datetime, glob, json, os, platform, queue, re, shutil, signal, statistics, subprocess, sys, tempfile, threading, time

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
built = here + "/build"
stage = built + "/stage"
WAILS2, WAILS3 = "v2.17.7", "v3.2.0"

# Two of the four cores are for others: see nice() below.
building = {**os.environ, "GOFLAGS": "-p=2", "CARGO_BUILD_JOBS": "2", "UseSharedCompilation": "false", "GOBIN": built + "/bin",
            "PATH": f"{built}/bin:{os.environ['PATH']}", "CARGO_TARGET_DIR": built + "/target", "npm_config_cache": built + "/npm"}


def call(*command, cwd=here):
    print("  $", " ".join(command), file=sys.stderr, flush=True)
    subprocess.run(["nice", *command], cwd=cwd, env=building, check=True, stdout=sys.stderr)


def staged(name, page):
    """A copy of the program, with the shared page and its adapter.js in the folder where the framework wants them."""
    there = f"{stage}/{name}"
    shutil.copytree(f"{here}/{name}", there, dirs_exist_ok=True)
    put_page(name, f"{there}/{page}")
    return there


def put_page(name, folder):
    os.makedirs(folder, exist_ok=True)
    for file in [f"{here}/page/index.html", f"{here}/page/bench.js", f"{here}/{name}/adapter.js"]:
        shutil.copy(file, folder)


# ---- how each is built. The commands are those of the documentation of each framework; what they leave behind is in build/.

def build_ours():
    put_page("ours", here + "/ours/web")
    call(root + "/scripts/dafny-plus.sh", "build", "--", "--no-verify", cwd=here + "/ours")


def build_wails2():
    call("go", "install", "github.com/wailsapp/wails/v2/cmd/wails@" + WAILS2)
    there = staged("wails2", "frontend/dist")
    call("wails", "build", "-tags", "webkit2_41", cwd=there)


def build_wails3():
    call("go", "install", "github.com/wailsapp/wails/v3/cmd/wails3@" + WAILS3)
    there = staged("wails3", "frontend/dist")
    call("wails3", "generate", "bindings", "-b", "-names", "-d", "frontend/dist/bindings", cwd=there)
    # What the Taskfile of its template does.
    call("go", "build", "-tags", "production", "-trimpath", "-buildvcs=false", "-ldflags=-w -s", "-o", "bin/bench-wails3", cwd=there)


def build_tauri():
    there = staged("tauri", "dist")
    call("npm", "install", "--no-audit", "--no-fund", "--silent", cwd=there)
    call("npx", "tauri", "build", "--no-bundle", cwd=there)


def build_electron():
    there = staged("electron", "page")
    call("npm", "install", "--no-audit", "--no-fund", "--silent", cwd=there)
    call("npx", "electron-packager", ".", "bench-electron", "--platform=linux", "--arch=x64", "--asar", "--overwrite", "--out=dist", cwd=there)


def build_pywebview():
    there = staged("pywebview", "page")
    pythons = ["/usr/bin/python3", *sorted(glob.glob("/usr/bin/python3.[0-9]*"))]
    fits = [p for p in pythons if not p.endswith("config") and subprocess.run([p, "-c", "import gi"], stderr=subprocess.DEVNULL).returncode == 0]
    if not fits:
        sys.exit("pywebview needs PyGObject: apt install python3-gi gir1.2-webkit2-4.1")
    call(fits[0], "-m", "venv", "--system-site-packages", "--clear", there + "/venv")
    call(there + "/venv/bin/pip", "-q", "install", "--ignore-installed", "-r", "requirements.txt", cwd=there)


class Program:
    def __init__(self, build, command, shipped, what):
        self.build, self.command, self.shipped, self.what = build, command, shipped, what


electron = stage + "/electron/dist/bench-electron-linux-x64"
programs = {
    "plus-desktop": Program(build_ours, [here + "/ours/bin/desktop-bench"], [here + "/ours/bin/desktop-bench"], "one executable"),
    "Wails 2": Program(build_wails2, [stage + "/wails2/build/bin/bench-wails2"], [stage + "/wails2/build/bin/bench-wails2"], "one executable"),
    "Wails 3": Program(build_wails3, [stage + "/wails3/bin/bench-wails3"], [stage + "/wails3/bin/bench-wails3"], "one executable"),
    "Tauri 2": Program(build_tauri, [built + "/target/release/bench-tauri"], [built + "/target/release/bench-tauri"], "one executable"),
    # Chromium refuses to run as root with its sandbox.
    "Electron": Program(build_electron, [electron + "/bench-electron"] + (["--no-sandbox"] if os.geteuid() == 0 else []), [electron],
                        "a folder with Chromium and Node"),
    "pywebview": Program(build_pywebview, [stage + "/pywebview/venv/bin/python", stage + "/pywebview/main.py"],
                         [stage + "/pywebview/main.py", stage + "/pywebview/page", stage + "/pywebview/venv/lib"],
                         "the program and its packages, without Python and PyGObject"),
}


def size(paths):
    """Bytes of files and folders; links are not followed, and what Python's venv brings for itself does not count."""
    total = 0
    for path in paths:
        if os.path.isfile(path):
            total += os.path.getsize(path)
        for folder, folders, files in os.walk(path):
            folders[:] = [f for f in folders if not re.match(r"(pip|setuptools)(-|$)|__pycache__$", f)]
            total += sum(os.lstat(f"{folder}/{file}").st_size for file in files)
    return total


# ---- processes

def tree(first):
    """The processes that belong to `first`: its descendants, and all of its session."""
    parents, sessions = {}, {}
    for entry in os.listdir("/proc"):
        if entry.isdigit():
            try:
                fields = open(f"/proc/{entry}/stat").read().rpartition(")")[2].split()
            except OSError:
                continue
            parents[int(entry)], sessions[int(entry)] = int(fields[1]), int(fields[3])
    found = {pid for pid, session in sessions.items() if session == first or pid == first}
    while True:
        more = {pid for pid, parent in parents.items() if parent in found} - found
        if not more:
            return found
        found |= more


def cpu(pids):
    """Seconds of the processor, with those of children that have ended already."""
    ticks = 0
    for pid in pids:
        try:
            ticks += sum(int(n) for n in open(f"/proc/{pid}/stat").read().rpartition(")")[2].split()[11:15])
        except OSError:
            pass
    return ticks / os.sysconf("SC_CLK_TCK")


def memory(pids):
    """Each process: its name, and its proportional share in bytes."""
    shares = []
    for pid in pids:
        try:
            name = open(f"/proc/{pid}/comm").read().strip()
            shares.append((name, int(re.search(r"^Pss:\s+(\d+)", open(f"/proc/{pid}/smaps_rollup").read(), re.M)[1]) * 1024))
        except (OSError, TypeError):
            pass     # it ended, or it is a zombie
    return sorted(shares, key=lambda share: -share[1])


def start(name, environment, plan):
    """One start, from the beginning to the end: what was measured."""
    log = open(f"{built}/{name.replace(' ', '')}.log", "ab")
    began = time.time()
    process = subprocess.Popen(programs[name].command, cwd=built, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=log, text=True,
                               env={**environment, "BENCH_PLAN": json.dumps(plan)}, start_new_session=True)
    lines, result = queue.Queue(), {}

    def read():
        for line in process.stdout:
            if line.startswith("ready "):
                result["cpu"] = cpu(tree(process.pid))     # at once
            lines.put(line)
        lines.put("")

    threading.Thread(target=read, daemon=True).start()
    try:
        def wait_for(word, seconds):
            until = time.time() + seconds
            while True:
                try:
                    line = lines.get(timeout=max(0.01, until - time.time()))
                except queue.Empty:
                    raise RuntimeError(f"{name}: no '{word}' within {seconds} s")
                if line == "":
                    raise RuntimeError(f"{name}: ended before '{word}', see {log.name}")
                if line.startswith(word + " "):
                    return line[len(word) + 1:]
        result["start"] = float(wait_for("ready", 60)) / 1000 - began
        if plan["wait"] > 3000:
            time.sleep(3)
            result["processes"] = memory(tree(process.pid))
            result["memory"] = sum(share for _, share in result["processes"])
        page = json.loads(wait_for("done", 300))
        if "error" in page:
            raise RuntimeError(f"{name}: {page['error']}")
        result.update(page)
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            print(f"{name}: does not end by itself", file=sys.stderr)
    finally:
        for pid in tree(process.pid):
            try:
                os.kill(pid, signal.SIGKILL)
            except OSError:
                pass
        process.wait()
        log.close()
    return result


def busy(seconds=0.7):
    """The share of the processor that is in use: by others, as this is asked when nothing of ours runs."""
    def read():
        fields = [int(n) for n in open("/proc/stat").readline().split()[1:9]]
        return sum(fields), fields[3] + fields[4]
    before = read()
    time.sleep(seconds)
    after = read()
    return 1 - (after[1] - before[1]) / max(1, after[0] - before[0])


def undisturbed(measure, most=0.12):
    """A start with an idle machine before and after it. Others may work here too; after 10 minutes it counts anyway, and says so."""
    until = time.time() + 600
    while True:
        while busy() > most and time.time() < until:
            time.sleep(3)
        result = measure()
        time.sleep(0.5)
        result["disturbed"] = busy() > most
        if not result["disturbed"] or time.time() > until:
            return result


# ---- the surroundings: a screen and a bus of our own, and nothing of the user

class Surroundings:
    def __enter__(self):
        self.running = []
        reader, writer = os.pipe()
        self.running.append(subprocess.Popen(["Xvfb", "-displayfd", str(writer), "-screen", "0", "1280x800x24", "-nolisten", "tcp"],
                                             pass_fds=[writer], stderr=subprocess.DEVNULL))
        os.close(writer)
        display = os.fdopen(reader).readline().strip()
        bus = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                               text=True, env={"PATH": os.environ["PATH"], "DISPLAY": ":" + display}, start_new_session=True)
        self.running.append(bus)
        # Sockets go into the second one, and the path of a socket can only have 107 characters.
        home, self.runtime = built + "/home", tempfile.mkdtemp(prefix="bench-")
        os.makedirs(home, exist_ok=True)
        return {"PATH": os.environ["PATH"], "HOME": home, "LANG": "C.UTF-8", "DISPLAY": ":" + display, "XDG_RUNTIME_DIR": self.runtime,
                "DBUS_SESSION_BUS_ADDRESS": bus.stdout.readline().strip()}

    def __exit__(self, *_):
        for process in reversed(self.running):
            for pid in tree(process.pid) if process is self.running[-1] else [process.pid]:
                try:
                    os.kill(pid, signal.SIGTERM)
                except OSError:
                    pass
            process.wait()
        shutil.rmtree(self.runtime, ignore_errors=True)


# ---- what comes out

def middle(values):
    return statistics.median(values) if values else None


def summary(starts):
    """The median over the starts of everything."""
    whole = {key: middle([s[key] for s in starts if key in s]) for key in ("start", "cpu", "memory")}
    whole["ways"] = {}
    for way in starts[0]["ways"]:
        cells = whole["ways"][way] = {}
        for what, first in starts[0]["ways"][way].items():
            errors = [s["ways"][way][what]["error"] for s in starts if "error" in s["ways"][way][what]]
            cells[what] = {"error": errors[0]} if errors else {key: middle([s["ways"][way][what][key] for s in starts]) for key in first}
    return whole


def tables(results):
    shown = lambda value, text: "-" if value is None else text.format(value)
    lines = ["| | Shipped | Page and first answer | Processor until then | Memory |", "|---|---|---|---|---|"]
    for name, it in results.items():
        lines.append(f"| {name} | {it['shipped'] / 1e6:.1f} MB, {programs[name].what} | {it['start'] * 1000:.0f} ms | {it['cpu'] * 1000:.0f} ms | "
                     + shown(it["memory"] and it["memory"] / 1e6, "{:.0f} MB") + " |")
    lines += ["", "| | One small call | 99% within | Small calls, 32 at a time | 10 MB from the program | 1 MB to the program | JSON of 1000 objects |",
              "|---|---|---|---|---|---|---|"]
    columns = [("small", "median", "{:,.0f} µs"), ("small", "p99", "{:,.0f} µs"), ("parallel", "rate", "{:,.0f}/s"),
               ("download", "rate", "{:,.0f} MB/s"), ("upload", "rate", "{:,.0f} MB/s"), ("json", "rate", "{:,.0f}/s")]
    for way, words in [("fetch", "`fetch`"), ("calls", "its own calls")]:
        for name, it in results.items():
            if way in it["ways"]:
                cells = [it["ways"][way].get(what, {}) for what, _, _ in columns]
                lines.append(f"| {name}, {words} | " + " | ".join(
                    "failed" if "error" in cell else shown(cell.get(key), text) for cell, (_, key, text) in zip(cells, columns)) + " |")
    return "\n".join(lines) + "\n"


def machine():
    model = re.search(r"model name\s*:\s*(.*)", open("/proc/cpuinfo").read())
    commit = subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=root, capture_output=True, text=True).stdout.strip()
    webkit = subprocess.run(["pkg-config", "--modversion", "webkit2gtk-4.1"], capture_output=True, text=True).stdout.strip()
    return (f"{datetime.date.today()}, commit {commit}, {os.cpu_count()} cores ({model[1] if model else platform.machine()}), "
            f"WebKitGTK {webkit}, " + ("with a GPU" if os.path.isdir("/dev/dri") else "no GPU"))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--build", action="store_true")
    parser.add_argument("--starts", type=int, default=7)
    parser.add_argument("--only", default="")
    options = parser.parse_args()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))     # so that what was started ends too
    chosen = [name for name in programs if not options.only or name in options.only.split(",")]

    for name in chosen:
        if options.build or not all(map(os.path.exists, [programs[name].command[0], *programs[name].shipped])):
            print(f"building {name}", file=sys.stderr)
            programs[name].build()
    if options.build:
        return

    starts = 1 if options.quick else options.starts
    counts = ({"small": 500, "parallel": 500, "download": 3, "upload": 10, "json": 30} if options.quick
              else {"small": 2000, "parallel": 2000, "download": 10, "upload": 50, "json": 200})
    where = machine()
    found = {name: [] for name in chosen}
    with Surroundings() as environment:
        for name in chosen:     # so that all files are in memory, and each has its folders
            start(name, environment, {"wait": 0, "counts": {"small": 10}})
        for turn in range(starts):
            order = chosen[turn % len(chosen):] + chosen[:turn % len(chosen)]
            for name in order[::-1] if turn % 2 else order:
                measure = lambda: start(name, environment, {"wait": 4000, "counts": counts, "backwards": turn % 2 == 1})
                found[name].append(measure() if options.quick else undisturbed(measure))
                print(f"{turn + 1}/{starts} {name}: {found[name][-1]['start'] * 1000:.0f} ms", file=sys.stderr, flush=True)
    results = {name: {"shipped": size(programs[name].shipped), **summary(found[name])} for name in chosen}
    disturbed = sum(s.get("disturbed", False) for all in found.values() for s in all)
    idle = "" if options.quick else f", {disturbed} of them with others on the machine"
    text = f"{where}. The median of {starts} starts{idle}.\n\n" + tables(results)
    print(text)
    for name, it in results.items():
        for way, cells in it["ways"].items():
            for what, cell in cells.items():
                if "error" in cell:
                    print(f"{name}, {way}, {what}: {cell['error']}")
    file = built + ("/results-quick" if options.quick else "/results")
    with open(file + ".md", "w") as f:
        f.write(text)
    with open(file + ".json", "w") as f:
        json.dump({"machine": where, "counts": counts, "results": results, "starts": found}, f, indent=1)


if __name__ == "__main__":
    main()
