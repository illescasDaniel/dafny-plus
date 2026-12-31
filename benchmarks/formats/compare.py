#!/usr/bin/env python3
"""Times regular expressions, TOML, YAML, XML and Markdown next to other languages, and prints two tables for docs/benchmarks.md.

  benchmarks/formats/compare.py --build     builds all programs first (needs go, dotnet, node, npm, python3 and the network)
  benchmarks/formats/compare.py [regex] [formats]

About a minute. The fastest of seven runs in one program that is warm counts, without the start and without reading the file.
"""
import glob, os, random, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
peers = here + "/peers"
ours, go, csharp = [here + "/bin/formats"], [peers + "/go/bin/peer"], [peers + "/csharp/bin/peer"]
node, python = ["node", peers + "/node/main.js"], [peers + "/python/bin/bin/python", peers + "/python/main.py"]

PATTERNS = [r"\w+", r"(\w+)@([\w.]+)", r"\d{4}-\d\d-\d\d", r"Holmes|Watson", r"(?i)holmes", r"\b(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b", r"[a-z]+ing\b", r"(?m)^.*dog.*$", r"[^@]+@[^@]+", "zzz"]


def build():
    subprocess.run([root + "/scripts/dafny-plus.sh", "build", here, "--", "--no-verify"], check=True)
    for folder, *commands in [
        ("csharp", ["dotnet", "publish", "-c", "Release", "-o", "bin", "--nologo", "-v", "quiet"]),
        ("go", ["go", "build", "-o", "bin/peer", "."]),
        ("node", ["npm", "install", "--no-audit", "--no-fund", "--silent"]),
        ("python", ["python3", "-m", "venv", "bin"], ["bin/bin/pip", "-q", "install", "-r", "requirements.txt"]),
    ]:
        for command in commands:
            subprocess.run(command, cwd=f"{peers}/{folder}", check=True)


def inputs(folder):
    rand = random.Random(1)
    words = "Holmes Watson the and to on over quick brown fox jumps lazy dog while wait writes writing seeing at with".split()
    special = lambda: rand.choice(["ana@example.com", "2026-12-31", "10:45", "192.168.0.1"])
    line = lambda n: " ".join(special() if rand.random() < 0.08 else rand.choice(words) for _ in range(n))
    files = {"text": "\n".join(line(rand.randrange(1, 25)) for _ in range(58000))}
    files["toml"] = "".join(f'[item{i}]\nname = "{line(4)}"\nsize = {i * 7}\nweight = {i}.25\ntags = ["{line(1)}", "{line(1)}"]\nmade = 2026-12-31T10:45:00Z\n[item{i}.place]\nx = -{i}\ndone = {"true" if i % 3 else "false"}\n\n' for i in range(9000))
    files["toml-one"] = "".join(f'[package.name{i}]\nversion = "{i}.0.1"\nhash = "{rand.randrange(10**18)}"\n\n' for i in range(20000))   # as in the lock files of package managers
    files["yaml"] = "".join(f'item{i}:\n  name: "{line(4)}"\n  size: {i * 7}\n  weight: {i}.25\n  text: {line(9).replace(":", "-")}\n  tags:\n    - a{i}\n    - {{x: 1, y: [2, three]}}\n  done: {"true" if i % 3 else "false"}\n' for i in range(9000))
    files["xml"] = "<items>\n" + "".join(f'  <item id="{i}" kind="a &amp; b">\n    <name>{line(4)}</name>\n    <text>{line(9)} &lt; {i}</text>\n    <place x="{i}" y="-3"/>\n  </item>\n' for i in range(15000)) + "</items>\n"
    for name in sorted(glob.glob(root + "/docs/**/*.md", recursive=True)) + sorted(glob.glob(root + "/packages/*/README.md")):
        files["markdown"] = files.get("markdown", "") + open(name, encoding="utf-8").read().split("\n---\n", 1)[-1] + "\n\n"
    files["readme"] = open(root + "/examples/tasks-server/README.md", encoding="utf-8").read()
    for name, text in files.items():
        with open(f"{folder}/{name}", "w", encoding="utf-8") as file: file.write(text)


def time(program, job, path, *more):
    run = subprocess.run(program + [job, path, *more], capture_output=True, text=True)
    if run.returncode: sys.exit(f"{program[-1]} {job} {more}: {run.stdout}{run.stderr}")
    took, got = run.stdout.split()
    return int(took), int(got)


def shown(microseconds): return f"{microseconds / 1000:.1f}" if microseconds < 100_000 else f"{microseconds / 1000:.0f}"


def regex(folder):
    path = folder + "/text"
    print(f"\n| ms for {os.path.getsize(path) / 1e6:.1f} MB | Found | plus-regex | Go | .NET, linear | .NET | Node | Python |\n|---|---|---|---|---|---|---|---|")
    for pattern in PATTERNS:
        all_ = [time(ours, "regex", path, pattern), time(go, "regex", path, pattern), time(csharp, "regex-linear", path, pattern), time(csharp, "regex", path, pattern), time(node, "regex", path, pattern), time(python, "regex", path, pattern)]
        if len({got for _, got in all_}) > 1: sys.exit(f"{pattern}: they do not agree: {all_}")
        print(f"| `{pattern}` | {all_[0][1]:,} | ".replace("a|W", "a\\|W").replace("s|W", "s\\|W") + " | ".join(shown(took) for took, _ in all_) + " |", flush=True)


def formats(folder):
    print("\n| ms | Size | plus-formats | Node | Python | .NET | Go |\n|---|---|---|---|---|---|---|")
    for what, job, name, others in [("read TOML", "toml", "toml", [node, python, None, None]), ("read TOML, tables of one table", "toml", "toml-one", [node, python, None, None]), ("read YAML", "yaml", "yaml", [node, python, None, None]), ("read XML", "xml", "xml", [node, python, csharp, go]),
                                    ("write XML", "write-xml", "xml", [node, python, csharp, None]), ("Markdown to HTML", "markdown", "markdown", [node, None, None, None]), ("Markdown, one page", "markdown", "readme", [node, None, None, None])]:
        path = f"{folder}/{name}"
        size = os.path.getsize(path)
        print(f"| {what} | {f'{size / 1e6:.1f} MB' if size > 100_000 else f'{size / 1e3:.0f} KB'} | " + " | ".join(shown(time(p, job, path)[0]) if p else "-" for p in [ours] + others) + " |", flush=True)


if "--build" in sys.argv: build()
parts = [a for a in sys.argv[1:] if a != "--build"] or ["regex", "formats"]
with tempfile.TemporaryDirectory() as folder:
    inputs(folder)
    if "regex" in parts: regex(folder)
    if "formats" in parts: formats(folder)
