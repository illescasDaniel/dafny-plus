#!/usr/bin/env python3
"""Runs the table of js-framework-benchmark in several web frameworks, and prints two tables. See README.md. Linux only.

  benchmarks/web/run.py                  builds what is not built, and measures: about 14 minutes
  benchmarks/web/run.py --quick          one sample of everything: about 2 minutes, and only good to see that all of it works
  benchmarks/web/run.py --only React,Vue --starts 3
  benchmarks/web/run.py --build          builds again, and does not measure
  benchmarks/web/run.py --wait 0         does not wait for an idle machine

A sample counts only when the machine was idle before and after it, so with others at work there it takes longer.

Writes build/results.md and build/results.json (results-quick with --quick), with what every single sample gave.
"""
import argparse, datetime, json, math, os, platform, re, shutil, signal, statistics, subprocess, sys, time

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
built = here + "/build"
stage = built + "/stage"
building = {**os.environ, "npm_config_cache": built + "/npm"}


def call(*command, cwd=here):
    print("  $", " ".join(command), file=sys.stderr, flush=True)
    subprocess.run(["nice", *command], cwd=cwd, env=building, check=True, stdout=sys.stderr)


def change(file, old, new):
    text = open(file, encoding="utf-8").read()
    with open(file, "w", encoding="utf-8") as out:
        out.write(text.replace(old, new))


# ---- the implementations. To add one, add a line here: README.md says what its page has to do.

class Implementation:
    """`build` leaves index.html, and all that it loads, in the folder `dist`. `version` is asked for after that."""
    def __init__(self, build, dist, version=lambda: ""):
        self.build, self.dist, self.version = build, dist, version


def vite(folder, package=None):
    """A folder with package.json, package-lock.json, vite.config.js and src/main.*, built in a copy that has the shared page too."""
    there = f"{stage}/{folder}"

    def build():
        shutil.rmtree(there, ignore_errors=True)
        shutil.copytree(f"{here}/page", there)
        shutil.copytree(f"{here}/{folder}", there, dirs_exist_ok=True)
        entry = next(file for file in os.listdir(there + "/src") if file.startswith("main."))
        change(there + "/index.html", "{entry}", entry)
        call("npm", "ci", "--no-audit", "--no-fund", "--silent", cwd=there)
        call("npm", "run", "build", "--silent", cwd=there)

    def version():
        return json.load(open(f"{there}/node_modules/{package}/package.json"))["version"] if package else ""

    return Implementation(build, there + "/dist", version)


def plus_ui():
    """Built as users do it, with `dafny-plus build`: the project with the shared page in its folder public/."""
    there, packages = stage + "/plus-ui", root + "/packages/"

    def build():
        shutil.rmtree(there, ignore_errors=True)
        shutil.copytree(here + "/plus-ui", there, ignore=shutil.ignore_patterns("bin", ".dafny-native"))
        shutil.copytree(here + "/page", there + "/public", ignore=shutil.ignore_patterns("data.js"))
        change(there + "/public/index.html", "./src/{entry}", "./app.js")
        change(there + "/public/index.html", "id=\"main\"", "id=\"app\"")
        change(there + "/lemmata.toml", "../../../packages/", packages)
        call(root + "/scripts/dafny-plus.sh", "build", there, "-o", there + "/dist", "--", "--no-verify")

    def version():
        return re.search(r'^version = "(.*)"', open(packages + "plus-ui/lemmata.toml").read(), re.M)[1]

    return Implementation(build, there + "/dist", version)


reference = "Vanilla JS"
implementations = {
    reference: vite("vanilla"),
    "plus-ui": plus_ui(),
    "React": vite("react", "react-dom"),
    "Svelte": vite("svelte", "svelte"),
    "Vue": vite("vue", "vue"),
    "Preact": vite("preact", "preact"),
    "Solid": vite("solid", "solid-js"),
}

# ---- what is measured: the name in measure.js, the words for the table, and the weight in the mean of js-framework-benchmark

operations = {
    "create": ("Create 1,000 rows", 0.64280248137063),
    "replace": ("Replace all 1,000 rows", 0.5607178150466176),
    "update": ("Update every 10th of 1,000 rows, 4x slower", 0.5643800750716564),
    "select": ("Select a row, 4x slower", 0.1925635870170522),
    "swap": ("Swap rows 2 and 999, 4x slower", 0.13200612879341714),
    "remove": ("Remove a row, 2x slower", 0.5277091212292658),
    "create10000": ("Create 10,000 rows", 0.5644449600965534),
    "append": ("Append 1,000 rows to 1,000", 0.5508359820582848),
    "clear": ("Clear 1,000 rows, 4x slower", 0.4225836631419211),
}


class Driver:
    """measure.js, which has the browser."""
    def __enter__(self):
        self.process = subprocess.Popen(["node", here + "/measure.js"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, start_new_session=True)
        return self

    def __exit__(self, *_):
        self.process.stdin.close()
        try:
            self.process.wait(15)
        except subprocess.TimeoutExpired:
            pass
        try:
            os.killpg(self.process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass

    def ask(self, do, **more):
        print(json.dumps({"do": do, **more}), file=self.process.stdin, flush=True)
        line = self.process.stdout.readline()
        if not line:
            sys.exit("measure.js has ended")
        return json.loads(line)


def busy(seconds=0.5):
    """The share of the processor that is in use: by others, as this is asked when nothing of ours runs."""
    def read():
        fields = [int(n) for n in open("/proc/stat").readline().split()[1:9]]
        return sum(fields), fields[3] + fields[4]
    before = read()
    time.sleep(seconds)
    after = read()
    return 1 - (after[1] - before[1]) / max(1, after[0] - before[0])


class Quiet:
    """Makes samples with an idle machine before and after them. It waits for that `patience` seconds in all; after that they count anyway."""
    def __init__(self, patience, most=0.12):
        self.patience, self.most, self.all, self.disturbed = patience, most, 0, 0

    def samples(self, measure):
        while True:
            began = time.time()
            while self.patience > 0 and busy() > self.most:
                time.sleep(2)
                self.patience -= time.time() - began
                began = time.time()
            result = measure()
            time.sleep(0.2)
            disturbed = busy() > self.most
            if not disturbed or self.patience <= 0:
                self.all += 1
                self.disturbed += disturbed
                return result
            self.patience -= time.time() - began     # made again


# ---- what comes out

def summary(samples):
    """The median of everything; an error in one sample is an error."""
    errors = [s["error"] for s in samples if "error" in s]
    if errors:
        return {"error": errors[0]}
    if isinstance(next(iter(samples[0].values())), dict):
        return {key: summary([s[key] for s in samples]) for key in samples[0]}
    return {key: statistics.median(s[key] for s in samples) for key in samples[0]}


def mean(it, base, what):
    """The geometric mean of how many times as long the operations take as those of `base`, with the weights."""
    sum_of_weights = total = 0
    for operation, (_, weight) in operations.items():
        if "error" in it[operation] or "error" in base[operation]:
            return None
        total += weight * math.log(it[operation][what] / base[operation][what])
        sum_of_weights += weight
    return math.exp(total / sum_of_weights)


def tables(results):
    shown = lambda cell, show: "failed" if "error" in cell else show(cell)
    names, base = list(results), results.get(reference)
    lines = ["| ms, and script alone | " + " | ".join(names) + " |", "|---" * (len(names) + 1) + "|"]
    for operation, (words, _) in operations.items():
        lines.append(f"| {words} | " + " | ".join(shown(results[name][operation], lambda it: f"{it['total']:.1f} ({it['script']:.1f})") for name in names) + " |")
    for words, what in [(f"**Geometric mean, {reference} = 1**", "total"), ("The same without the waits", "work"), ("Of script alone", "script")]:
        means = [base and mean(results[name], base, what) for name in names]
        lines.append(f"| {words} | " + " | ".join("-" if it is None else f"{it:.2f}" for it in means) + " |")
    lines += ["", "| | Version | JavaScript | gzip | brotli | Start with 1,000 rows, 4x slower | Heap, empty | with 1,000 rows | after 5 times create and clear |",
              "|---|---|---|---|---|---|---|---|---|"]
    for name, it in results.items():
        memory = [shown(it["memory"], lambda cell: f"{cell[when]['heap'] / 1e6:.2f} MB") for when in ("empty", "full", "cycles")]
        sizes = [f"{it['sizes'][how] / 1000:.1f} KB" for how in ("raw", "gzip", "brotli")]
        lines.append(f"| {name} | {it['version'] or '-'} | " + " | ".join(sizes) + " | " + shown(it["start"], lambda cell: f"{cell['total']:.0f} ms")
                     + " | " + " | ".join(memory) + " |")
    return "\n".join(lines) + "\n"


def machine(chromium):
    model = re.search(r"model name\s*:\s*(.*)", open("/proc/cpuinfo").read())
    commit = subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=root, capture_output=True, text=True).stdout.strip()
    return (f"{datetime.date.today()}, commit {commit}, {os.cpu_count()} cores ({model[1] if model else platform.machine()}), "
            f"Chromium {chromium}, headless, " + ("with a GPU" if os.path.isdir("/dev/dri") else "no GPU"))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--build", action="store_true")
    parser.add_argument("--starts", type=int, default=10, help="samples of each operation (10)")
    parser.add_argument("--only", default="")
    parser.add_argument("--wait", type=float, default=600, help="seconds that it waits for an idle machine, in all (600)")
    options = parser.parse_args()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))     # so that the browser ends too
    wanted = options.only.split(",") if options.only else list(implementations)
    if unknown := set(wanted) - set(implementations):
        sys.exit(f"not known: {', '.join(unknown)}. There are {', '.join(implementations)}")
    chosen = [name for name in implementations if name in wanted]

    needed = chosen if options.build or reference in chosen else [reference, *chosen]     # its tables are what the others have to show
    for name in needed:
        if options.build or not os.path.exists(implementations[name].dist + "/index.html"):
            print(f"building {name}", file=sys.stderr)
            implementations[name].build()
    if options.build:
        return

    starts = 1 if options.quick else options.starts
    quiet = Quiet(0 if options.quick else options.wait)
    whats = [*operations, "start", "memory"]
    found = {name: {what: [] for what in whats} for name in chosen}
    with Driver() as driver:
        where = machine(driver.ask("browser")["version"])
        failed = {}
        for name in needed:
            failed[name] = driver.ask("check", dist=implementations[name].dist, reference=name == reference)["failed"]
            for what, error in failed[name].items():
                print(f"{name}, {what}: {error}", file=sys.stderr)
        if failed[reference]:
            sys.exit(f"{reference} has to work, as the others are compared with it")

        def one(name, what):
            if what in failed[name]:
                return {"error": failed[name][what]}
            request = {"do": "operation", "operation": what} if what in operations else {"do": what}
            return driver.ask(**request, dist=implementations[name].dist)

        for turn in range(starts):
            driver.ask("browser")
            order = chosen[turn % len(chosen):] + chosen[:turn % len(chosen)]
            order = order[::-1] if turn % 2 else order
            for what in whats:
                for name, sample in quiet.samples(lambda: {name: one(name, what) for name in order}).items():
                    found[name][what].append(sample)
            print(f"{turn + 1}/{starts}", file=sys.stderr, flush=True)
        sizes = {name: driver.ask("sizes", dist=implementations[name].dist) for name in chosen}

    results = {name: {"version": implementations[name].version(), "sizes": sizes[name], **{what: summary(found[name][what]) for what in whats}} for name in chosen}
    text = f"{where}. The median of {starts} samples; {quiet.disturbed} of {quiet.all} rounds of an operation with others on the machine.\n\n" + tables(results)
    print(text)
    for name in chosen:
        for what in whats:
            if "error" in results[name][what]:
                print(f"{name}, {what}: {results[name][what]['error']}")
    file = built + ("/results-quick" if options.quick else "/results")
    with open(file + ".md", "w") as f:
        f.write(text)
    with open(file + ".json", "w") as f:
        json.dump({"machine": where, "disturbed": [quiet.disturbed, quiet.all], "results": results, "samples": found}, f, indent=1)


if __name__ == "__main__":
    main()
