#!/usr/bin/env python3
"""Times logs and archives next to Go, Python and the programs zip and unzip, and prints a table for docs/benchmarks.md. About half a minute.

  benchmarks/programs/compare.py --build     builds the programs first (needs go)
"""
import os, random, shutil, subprocess, sys, tempfile, time

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
programs = {"plus-sys": [here + "/bin/programs"], "Go": [here + "/peers/go/bin/peer"], "Python": [sys.executable, here + "/peers/peer.py"]}

if "--build" in sys.argv:
    subprocess.run([root + "/scripts/dafny-plus.sh", "build", here, "--", "--no-verify"], check=True)
    subprocess.run(["go", "build", "-o", "bin/peer", "."], cwd=here + "/peers/go", check=True)


def fastest(command, before=lambda: None, own_time=False):
    """The fastest of three, in milliseconds."""
    took = []
    for _ in range(3):
        before()
        start = time.perf_counter()
        run = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        whole = (time.perf_counter() - start) * 1000
        if run.returncode: sys.exit(f"{command} failed: {run.stdout}")
        took.append(whole if own_time else int(run.stdout))
    return f"{min(took):,.0f}"


with tempfile.TemporaryDirectory() as folder:
    rand, words = random.Random(1), "the and to on over quick brown fox jumps lazy dog while wait writes writing seeing at with".split()
    for i in range(2000):
        os.makedirs(f"{folder}/in/{i % 40}", exist_ok=True)
        with open(f"{folder}/in/{i % 40}/{i}.txt", "w") as file: file.write(" ".join(rand.choice(words) for _ in range(4000)))
    out = f"{folder}/out"
    clean = lambda: shutil.rmtree(out, ignore_errors=True)
    print("| ms | " + " | ".join(programs) + " | `zip`, `unzip` |\n|---|---|---|---|---|")
    for what, job in [("300,000 lines of a log", "log"), ("the same as JSON", "json")]:
        print(f"| {what} | " + " | ".join(fastest(p + [job]) for p in programs.values()) + " | - |", flush=True)
    size = sum(os.path.getsize(os.path.join(at, name)) for at, _, names in os.walk(folder + "/in") for name in names) / 1e6
    gone = lambda: os.path.exists(folder + "/a.zip") and os.remove(folder + "/a.zip")
    has_zip = shutil.which("zip") and shutil.which("unzip")
    print(f"| zip 2000 files, {size:.0f} MB | " + " | ".join(fastest(p + ["pack", folder + "/a.zip", folder + "/in"], gone) for p in programs.values()) + " | " + (fastest(["zip", "-qr", folder + "/a.zip", folder + "/in"], gone, True) if has_zip else "-") + " |", flush=True)
    gone(); subprocess.run(programs["Python"] + ["pack", folder + "/a.zip", folder + "/in"], check=True, stdout=subprocess.DEVNULL)
    print("| unzip them | " + " | ".join(fastest(p + ["unpack", folder + "/a.zip", out], clean) for p in programs.values()) + " | " + (fastest(["unzip", "-q", folder + "/a.zip", "-d", out], clean, True) if has_zip else "-") + " |")
