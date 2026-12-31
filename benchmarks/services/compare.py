#!/usr/bin/env python3
"""Times tokens, mail and jobs next to Node and Python, and prints tables for docs/benchmarks.md.

  benchmarks/services/compare.py             all of it, about two minutes
  benchmarks/services/compare.py tokens      only this: tokens, mail or jobs
  benchmarks/services/compare.py --build     builds the program first, and gets the libraries of the others (npm, pip)

Jobs are done on SQLite, and on the servers in PLUS_TEST_POSTGRES and PLUS_TEST_MYSQL: see packages/plus-postgres/README.md. Only give it servers for tests.
"""
import os, socketserver, subprocess, sys, tempfile, threading

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
ours, node, python = [here + "/bin/services"], ["node", here + "/peers/node/peer.mjs"], [sys.executable, here + "/peers/peer.py"]
environment = dict(os.environ, PYTHONPATH=here + "/peers/bin/python")

if "--build" in sys.argv:
    subprocess.run([root + "/scripts/dafny-plus.sh", "build", here, "--", "--no-verify"], check=True)
    subprocess.run(["npm", "ci", "--no-audit", "--no-fund"], cwd=here + "/peers/node", check=True)
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "--upgrade", "--target", here + "/peers/bin/python", "pyjwt[crypto]"], check=True)

parts = [a for a in sys.argv[1:] if a in ("tokens", "mail", "jobs")] or ["tokens", "mail", "jobs"]


class Sink(socketserver.StreamRequestHandler):
    """A mail server that takes everything and keeps nothing."""
    def handle(self):
        say = lambda text: self.wfile.write(text.encode() + b"\r\n")
        say("220 here")
        while line := self.rfile.readline():
            if line.upper().startswith(b"DATA"):
                say("354 go on")
                while self.rfile.readline() != b".\r\n": pass
            say("250 yes")
            if line.upper().startswith(b"QUIT"): return


def best(command, highest):
    """The best of three for each number."""
    runs = []
    for _ in range(3):
        run = subprocess.run(command, capture_output=True, text=True, env=environment)
        if run.returncode: sys.exit(f"{command} failed: {run.stdout}{run.stderr}")
        runs.append([int(n) for n in run.stdout.split()])
    return [(max if highest else min)(numbers) for numbers in zip(*runs)]


def table(head, rows): print(f"| {head} |\n|---|" + "---|" * head.count("|") + "\n" + "\n".join("| " + " | ".join(row) + " |" for row in rows) + "\n", flush=True)


microseconds = lambda numbers: [f"{n / 1000:,.0f}" if n >= 99_500 else f"{n / 1000:,.1f}" for n in numbers]
if "tokens" in parts:
    table("µs | HS256 check | sign | ES256 check | sign | RS256 (3072 bits) check | sign",
          [[name, *microseconds(best(command + ["tokens"], False))] for name, command in [("plus-crypto", ours), ("Node, jsonwebtoken", node), ("Python, PyJWT", python)]])

if "mail" in parts:
    with socketserver.ThreadingTCPServer(("127.0.0.1", 0), Sink) as sink:
        threading.Thread(target=sink.serve_forever, daemon=True).start()
        port = str(sink.server_address[1])
        table("ms | 500 messages | one with 10 MB",
              [[name, *(f"{n:,}" for n in best(command + ["mail", port], False))] for name, command in [("plus-mail", ours), ("Node, nodemailer", node), ("Python, smtplib", python)]])
        sink.shutdown()

if "jobs" in parts:
    with tempfile.TemporaryDirectory() as folder:
        postgres, mysql = os.environ.get("PLUS_TEST_POSTGRES"), os.environ.get("PLUS_TEST_MYSQL")
        jobs = [("plus-db, SQLite", ours + ["jobs", folder + "/jobs.db"])]
        if postgres: jobs += [("plus-db, PostgreSQL", ours + ["jobs", postgres]), ("graphile-worker, PostgreSQL", node + ["graphile-worker", postgres]), ("pg-boss, PostgreSQL, batches of 1, 100, 500", node + ["pg-boss", postgres])]
        if mysql: jobs += [("plus-db, MySQL", ours + ["jobs", mysql])]
        table("jobs in a second | 1 at once | 4 | 16", [[name, *(f"{n:,}" for n in best(command, True))] for name, command in jobs])
