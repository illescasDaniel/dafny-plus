#!/usr/bin/env python3
"""Runs the four jobs of README.md in every language, and prints two tables for docs/benchmarks.md.

  benchmarks/compare.py --build          builds the programs of peers/ first (needs go, dotnet, node, npm, python3 and the network)
  benchmarks/compare.py [--runs 3] [--only dafny-plus,Go] [--seconds 3] [programs] [servers]

About 100 seconds for all five. One program runs at a time: several at once disturb each other. The fastest run counts.
"""
import argparse, json, multiprocessing, os, re, shutil, subprocess, sys, tempfile, time

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
sys.path.insert(0, root + "/scripts")
from bench import make_inputs, machine, measure, post, served

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("--build", action="store_true")
parser.add_argument("--runs", type=int, default=3)
parser.add_argument("--seconds", type=int, default=3)
parser.add_argument("--only", default="")
parser.add_argument("parts", nargs="*", default=["programs", "servers"])
options = parser.parse_args()

peers = here + "/peers"
languages = {
    "dafny-plus": None,
    "C#": [peers + "/csharp/bin/peer"],
    "Go": [peers + "/go/bin/peer"],
    "Node": ["node", peers + "/node/main.js"],
    "Python": [peers + "/python/bin/bin/python", peers + "/python/main.py"],
}


def build():
    for folder, *commands in [
        ("csharp", ["dotnet", "publish", "-c", "Release", "-o", "bin", "--nologo", "-v", "quiet"]),
        ("go", ["go", "build", "-o", "bin/peer", "."]),
        ("node", ["npm", "install", "--no-audit", "--no-fund", "--silent"]),
        ("python", ["python3", "-m", "venv", "bin"], ["bin/bin/pip", "-q", "install", "-r", "requirements.txt"]),
    ]:
        for command in commands:
            subprocess.run(command, cwd=f"{peers}/{folder}", check=True)


def job(language, name, *arguments):
    """The command for a job: our example programs, or the one program of another language."""
    if languages[language]:
        return languages[language] + [name, *arguments]
    program = {"words": "wc", "filter": "jsonl-filter", "csv2json": "csv2json"}[name]
    return [f"{root}/examples/{program}/bin/{program}", *arguments]


def programs(folder, chosen):
    text, lines, table = (f"{folder}/{name}" for name in ("text", "lines", "table"))
    megabytes = lambda path: f"{os.path.getsize(path) / 1e6:.0f} MB"
    jobs = [(f"words of {megabytes(text)} of text", "words", [text], None),
            (f"filter 100,000 lines of JSON, {megabytes(lines)}", "filter", ["level", "error"], lines),
            (f"CSV to JSON, 100,000 rows, {megabytes(table)}", "csv2json", [], table)]
    print("| Program | " + " | ".join(chosen) + " |\n|---" + "|---" * len(chosen) + "|")
    for what, name, arguments, source in jobs:
        cells, answers = [], set()
        for language in chosen:
            command = job(language, name, *arguments)
            output = subprocess.run(command, stdin=open(source or os.devnull), stdout=subprocess.PIPE, check=True).stdout
            # The same work everywhere: the same counts, or as many lines. (JSON can be written in several ways.)
            answers.add(output if name == "words" else output.count(b"\n"))
            results = measure(command, source, runs=options.runs)
            cells.append(f"{min(s for s, _ in results) * 1000:.0f} ms, {max(m for _, m in results):.0f} MB")
        print(f"| {what} | " + " | ".join(cells) + " |", flush=True)
        if len(answers) != 1:
            sys.exit(f"{name}: the programs do not agree")


def servers(folder, chosen):
    base, rows = "http://127.0.0.1:18596", {}
    with open(f"{folder}/add.lua", "w") as f:
        f.write('wrk.method = "POST"\nwrk.headers["Content-Type"] = "application/json"\nwrk.body = [==[{"text":"One more note"}]==]\n')
    for language in chosen:
        file = f"{folder}/{language.replace('#', 's')}.db"
        command = (languages[language] or []) + ["serve", "18596", file] if languages[language] else [root + "/templates/service/bin/plus-service"]
        with served(command, {"PORT": "18596", "DATABASE": file}, base + "/notes?limit=1") as pid:
            for i in range(1000):
                post(base + "/notes", {"text": f"Note {i}, with some words in it, and \"quotes\"."})
            for what, path, script in [("one note", "/notes/500", None), ("20 notes", "/notes?limit=20", None), ("add a note", "/notes", f"{folder}/add.lua")]:
                wrk = ["wrk", "-t2", "-c64", f"-d{options.seconds}s", "--latency"] + (["-s", script] if script else [])
                output = subprocess.run(wrk + [base + path], capture_output=True, text=True, check=True).stdout
                wrong = re.search(r"Non-2xx or 3xx responses: (\d+)", output)
                rate, late = float(re.search(r"Requests/sec:\s+([\d.]+)", output)[1]), re.search(r"^\s*99%\s+(\S+)", output, re.M)[1]
                rows.setdefault(what, []).append(f"{rate:,.0f}/s, {late}" + (f", {wrong[1]} failed" if wrong else ""))
    print("\n| 64 connections, 99% within | " + " | ".join(chosen) + " |\n|---" + "|---" * len(chosen) + "|")
    for what, cells in rows.items():
        print(f"| {what} | " + " | ".join(cells) + " |")


if __name__ == "__main__":
    if options.build:
        build()
    chosen = [name for name in languages if not options.only or name in options.only.split(",")]
    print(machine() + "\n")
    with tempfile.TemporaryDirectory() as folder:
        maker = multiprocessing.Process(target=make_inputs, args=(folder,))
        maker.start(); maker.join()
        if "programs" in options.parts: programs(folder, chosen)
        if "servers" in options.parts: servers(folder, chosen)
