#!/usr/bin/env python3
"""Times Redis, MongoDB and S3 next to the libraries of Node and Python, and prints tables for docs/benchmarks.md.

  benchmarks/connectors/compare.py            all of it, about a minute
  benchmarks/connectors/compare.py redis      only this: redis, mongo or s3
  benchmarks/connectors/compare.py --build    builds the program first, and gets the libraries of the others (npm, pip)

The servers are those in PLUS_TEST_REDIS, PLUS_TEST_MONGO and PLUS_TEST_S3, as for the tests of the packages. Only give it servers for tests.
"""
import os, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
ours, node, python = [here + "/bin/connectors"], ["node", here + "/peers/node/peer.mjs"], [sys.executable, here + "/peers/peer.py"]
environment = dict(os.environ, PYTHONPATH=here + "/peers/bin/python")

if "--build" in sys.argv:
    subprocess.run([root + "/scripts/dafny-plus.sh", "build", here, "--", "--no-verify"], check=True)
    subprocess.run(["npm", "ci", "--no-audit", "--no-fund"], cwd=here + "/peers/node", check=True)
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "--upgrade", "--target", here + "/peers/bin/python", "redis", "pymongo", "boto3"], check=True)

parts = [a for a in sys.argv[1:] if a in ("redis", "mongo", "s3")] or ["redis", "mongo", "s3"]


def best(command):
    """The best of three for each number."""
    runs = []
    for _ in range(3):
        run = subprocess.run(command, capture_output=True, text=True, env=environment)
        if run.returncode: sys.exit(f"{command} failed: {run.stdout}{run.stderr}")
        runs.append([int(n) for n in run.stdout.split()])
    return [f"{min(numbers):,}" for numbers in zip(*runs)]


def table(part, head, names, *more):
    address = os.environ.get("PLUS_TEST_" + part.upper())
    if part not in parts or not address: return
    print(f"| ms, {head} |\n|---|" + "---|" * head.count("|"))
    for name, command in zip(names, [ours, node, python]):
        print("| " + " | ".join([name, *best(command + [part, *address.split(), *more])]) + " |", flush=True)
    print()


table("redis", "Redis | 5,000 SET and GET, one after the other | 40,000 of each by 16 at once | 100,000 SET in one journey", ["plus-redis", "Node, ioredis", "Python, redis-py"])
table("mongo", "MongoDB | 100,000 documents in | all of them out | 5,000 by their id", ["plus-mongo", "Node, mongodb", "Python, PyMongo"])
with tempfile.TemporaryDirectory() as folder:
    with open(folder + "/large", "wb") as file: file.write(os.urandom(1_000_000) * 100)
    table("s3", "S3 | 300 PUT and GET of 10 kB | 1,600 of each by 16 at once | a file of 100 MB there | and back", ["plus-s3", "Node, @aws-sdk/client-s3", "Python, boto3"], folder)
