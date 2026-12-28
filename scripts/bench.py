#!/usr/bin/env python3
"""Measures the example programs, and prints the results as a table for docs/benchmarks.md. Takes about a minute.

  scripts/check.sh programs sessions     builds the programs first
  scripts/bench.py [--runs 5]            needs wrk for the servers; without it they are left out

Every program runs several times on the same made-up input. The table has the fastest run, which is the least disturbed
one, and the slowest, which shows how much the machine was disturbed. Compare only numbers from one machine.
"""
import argparse, contextlib, json, multiprocessing, os, platform, random, re, shutil, subprocess, sys, tempfile, time, urllib.request

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
runs = 5


def program(name):
    path = f"{root}/examples/{name}/bin/{name}"
    if not os.path.exists(path):
        sys.exit(f"{path} is not there: run scripts/check.sh programs sessions")
    return path


def measure(command, stdin=None, expected=0, runs=None):
    """Seconds and megabytes of each run."""
    results = []
    for _ in range(runs or globals()["runs"]):
        with open(stdin or os.devnull, "rb") as source:
            start = time.perf_counter()
            process = subprocess.Popen(command, stdin=source, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            _, status, usage = os.wait4(process.pid, 0)
            results.append((time.perf_counter() - start, usage.ru_maxrss / 1024))
        process.returncode = os.waitstatus_to_exitcode(status)
        if process.returncode != expected:
            sys.exit(f"{command}: exit code {process.returncode}")
    return results


def row(what, command, stdin=None, expected=0):
    results = measure(command, stdin, expected)
    seconds = [s for s, _ in results]
    print(f"| {what} | {min(seconds) * 1000:.0f} ms | {max(seconds) * 1000:.0f} ms | {max(m for _, m in results):.0f} MB |", flush=True)


def make_inputs(folder):
    numbers = random.Random(1)
    words = ["dafny", "proof", "loop", "ñandú", "sequence", "a", "of", "naïve", "server", "table", "x", "lemma"]
    with open(f"{folder}/text", "w") as f:
        for _ in range(200_000):
            f.write(" ".join(numbers.choices(words, k=9)) + "\n")
    with open(f"{folder}/lines", "w") as f:
        for i in range(100_000):
            f.write(json.dumps({"id": i, "level": numbers.choice(["info", "error"]), "tags": ["a", "b"], "ms": numbers.random()}) + "\n")
    with open(f"{folder}/table", "w") as f:
        f.write("id,name,note\n")
        for i in range(100_000):
            f.write(f'{i},"{numbers.choice(words)}, {numbers.choice(words)}",{numbers.random()}\n')
    with open(f"{folder}/bytes", "wb") as f:
        f.write(numbers.randbytes(100_000_000))


def load(what, url, headers=(), script=None):
    command = ["wrk", "-t2", "-c64", "-d4s", "--latency"] + [part for h in headers for part in ("-H", h)]
    output = subprocess.run(command + (["-s", script] if script else []) + [url], capture_output=True, text=True, check=True).stdout
    rate = float(re.search(r"Requests/sec:\s+([\d.]+)", output)[1])
    late = re.search(r"^\s*99%\s+(\S+)", output, re.M)[1]
    wrong = re.search(r"Non-2xx or 3xx responses: (\d+)", output)
    print(f"| {what} | {rate:,.0f} | {late} |{' ' + wrong[1] + ' failed' if wrong else ''}", flush=True)


@contextlib.contextmanager
def served(command, environment, url):
    process = subprocess.Popen(command, env={**os.environ, **environment}, stderr=subprocess.DEVNULL)
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen(url)
                break
            except urllib.error.HTTPError:
                break
            except OSError:
                time.sleep(0.05)
        else:
            sys.exit(f"{command[0]} did not start")
        yield process.pid
    finally:     # also when a measurement failed
        process.terminate()
        process.wait()


def post(url, value, headers={}):
    request = urllib.request.Request(url, json.dumps(value).encode(), {"Content-Type": "application/json", **headers})
    return json.load(urllib.request.urlopen(request))


def machine():
    """What the numbers belong to: the day, the commit, the processor, and how busy it was."""
    git = lambda *arguments: subprocess.run(["git", "-C", root, *arguments], capture_output=True, text=True).stdout.strip()
    model = next((l.split(":")[1].strip() for l in open("/proc/cpuinfo") if l.startswith("model name")), platform.machine())
    return (f"{time.strftime('%Y-%m-%d')}, commit {git('rev-parse', '--short', 'HEAD')}{' and changes' if git('status', '--porcelain') else ''}, "
            f"{os.cpu_count()} cores ({model}), load before: {os.getloadavg()[0]:.1f}")


def main():
    global runs
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("--runs", type=int, default=5)
    runs = options.parse_args().runs
    with tempfile.TemporaryDirectory() as folder:
        # In a process of its own: a program that this one starts would begin with the memory that making them took.
        maker = multiprocessing.Process(target=make_inputs, args=(folder,))
        maker.start(); maker.join()
        size = lambda name: f"{os.path.getsize(f'{folder}/{name}') / 1e6:.0f} MB"
        print(machine() + "\n")
        print("| Program | Fastest | Slowest | Memory |\n|---|---|---|---|")
        row("`wc` of nothing (start and end)", [program("wc")])
        row(f"`wc`, {size('text')} of text", [program("wc"), f"{folder}/text"])
        row(f"`jsonl-filter`, 100,000 lines, {size('lines')}", [program("jsonl-filter"), "level", "error"], f"{folder}/lines")
        row(f"`csv2json`, 100,000 rows, {size('table')}", [program("csv2json")], f"{folder}/table")
        row(f"`sha256`, {size('bytes')}", [program("sha256"), f"{folder}/bytes"])

        if not shutil.which("wrk"):
            print("\nwrk is not installed: the servers were not measured", file=sys.stderr)
            sys.exit()
        print("\n| Server, 64 connections, `wrk` on the same machine | Requests/s | 99% within |\n|---|---|---|")
        base = "http://127.0.0.1:18595"
        with served([program("http-notes"), "18595"], {}, base + "/notes"):
            urllib.request.urlopen(urllib.request.Request(base + "/notes", b"a note"))
            load("`http-notes`: read a note", base + "/notes/1")

        with served([program("tasks-server")], {"DATABASE": f"{folder}/tasks.db", "PORT": "18595"}, base + "/health"):
            token = post(base + "/accounts", {"name": "Bench"})["token"]
            user = {"Authorization": f"Bearer {token}"}
            post(base + "/import", [{"title": f"Task {i}", "project": f"p{i % 7}"} for i in range(1000)], user)
            header = [f"Authorization: Bearer {token}", "Content-Type: application/json"]
            load("`tasks-server`, SQLite: one task, with the check of the token", base + "/tasks/500", header)
            load("`tasks-server`, SQLite: a page of 20 of 1000 tasks", base + "/tasks", header)
            for name, body in [("add", {"title": "More"}),
                               ("mcp", {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "read_task", "arguments": {"id": 500}}})]:
                with open(f"{folder}/{name}.lua", "w") as f:
                    f.write(f'wrk.method = "POST"\nwrk.body = [==[{json.dumps(body)}]==]\n')
            load("`tasks-server`, SQLite: one task, as a tool of `/mcp`", base + "/mcp", header, f"{folder}/mcp.lua")
            load("`tasks-server`, SQLite: add a task (one transaction each)", base + "/tasks", header, f"{folder}/add.lua")


if __name__ == "__main__":
    main()
