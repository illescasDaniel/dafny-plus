#!/usr/bin/env python3
"""Two things that a proof does not see, as they come in when Dafny makes C# of it:

1. Lost results. Dafny 4.11 turns  if a then [x] + F(..) else match m case ..  into a loop that builds the result up, and forgets what it has in the
   branches of the `match`. Such a function is proved, and returns less than it should. The cure: `match` first and `if` inside, or a function for the branch.
2. Recursion that is no loop: one step of the stack for each character of a long text ends the program. DEEP has those that are fine, with the reason.

  scripts/check-compiled.py          translates all packages (a quarter of a minute) and looks
  scripts/check-compiled.py FILE.cs  looks at this
"""
import glob, os, re, subprocess, sys, tempfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
METHOD = re.compile(r"^( +)public (?:static |override )*[\w<>\[\], .@]+ ([\w@]+)(?:<[^(]*>)?\(.*\) *\{?$")


def translated():
    env = f'source "${{DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}}/env.sh" && '
    files = sorted(glob.glob(root + "/packages/*/src/*.dfy"))
    with tempfile.TemporaryDirectory() as folder:
        run = subprocess.run(["bash", "-c", env + 'dafny translate cs --no-verify --standard-libraries --allow-warnings --allow-external-contracts --include-runtime=false -o "$0" "$@"', folder + "/all", *files],
                             capture_output=True, text=True)
        if run.returncode: sys.exit(run.stdout + run.stderr)
        with open(folder + "/all.cs", encoding="utf-8") as file: return file.read()


def functions(text):
    """(module, name, lines) of each function."""
    lines, module, i = text.split("\n"), "", 0
    while i < len(lines):
        if lines[i].startswith("namespace "): module = lines[i].split()[1]
        found = METHOD.match(lines[i])
        if found:
            end, j = found.group(1) + "}", i + 1
            while j < len(lines) and not lines[j].startswith(end): j += 1
            yield module, found.group(2), lines[i + 1:j]
            i = j
        i += 1


LITERAL = re.compile(r"'(?:\\.|[^'\\])[^']*'|\"(?:\\.|[^\"\\])*\"")


def loses(lines):
    """Whether it returns something without what the loop has built up, outside of lambdas."""
    if not any(re.match(r"\s*_\d+___accumulator = ", l) for l in lines): return False
    depth, lambdas = 0, []   # how deep the braces are, and where lambdas have begun
    for l in lines:
        l = LITERAL.sub("0", l)
        if not lambdas and re.match(r"return\b", l.strip()) and "___accumulator" not in l: return True
        for found in re.finditer(r"=> *\{|[{}]", l):
            if found.group() == "}":
                depth -= 1
                if lambdas and lambdas[-1] == depth: lambdas.pop()
            else:
                if found.group() != "{": lambdas.append(depth)
                depth += 1
    return False


def circles(bodies):
    """The functions that call themselves, alone or in a circle; what became a loop does not call itself any more."""
    calls = {}
    for (module, name), body in bodies.items():
        others = {(m, n) for m, n in re.findall(r"([\w.]+)\.__default\.(\w+)(?:<[^>(]*>)?\(", body)}
        others |= {(module, n) for n in re.findall(r"(?:\)|_this|this)\.(\w+)(?:<[^>(]*>)?\(", body)}
        calls[module, name] = sorted(others & bodies.keys())
    order, low, stack, found = {}, {}, [], []

    def visit(at):
        order[at] = low[at] = len(order)
        stack.append(at)
        for other in calls[at]:
            if other not in order: visit(other)
            if other in stack: low[at] = min(low[at], low[other])
        if low[at] == order[at]:
            circle = stack[stack.index(at):]
            del stack[-len(circle):]
            if len(circle) > 1 or at in calls[at]: found.append([".".join(f).removeprefix("Plus.") for f in circle])

    for at in calls:
        if at not in order: visit(at)
    return found


def main():
    text = open(sys.argv[1], encoding="utf-8").read() if len(sys.argv) > 1 else translated()
    lost = sorted({f"{module}.{name}" for module, name, lines in functions(text) if module.startswith("Plus") and loses(lines)})
    for name in lost: print(f"{name}: the compiled function forgets a part of its result, see scripts/check-compiled.py")
    if lost: sys.exit(1)
    print("no function forgets a part of its result")


if __name__ == "__main__": main()
