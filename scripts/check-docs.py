#!/usr/bin/env python3
"""Checks the Markdown files: links and pictures lead somewhere, and code that says where it is from is still there.

The skills for coding agents name modules, packages and files of dafny-plus (`Plus.Text`, `LIB/packages/...`): these are there too, and
each package is named.

A block after `<!-- from examples/wc/src/Wc.dfy -->` must be in that file, line by line; indentation does not count. A line
`// ...` stands for lines that were left out, and can say what they are; `//     ` goes on with that. The programs in
examples/ are proved and run by scripts/check.sh, so the code in a README is too.
"""
import pathlib, re, subprocess, sys

root = pathlib.Path(__file__).resolve().parent.parent
listed = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "*.md"], cwd=root, capture_output=True, text=True, check=True)
files = [root / name for name in listed.stdout.splitlines() if (root / name).exists()]
wrong, codes, links = [], 0, 0


def lines_of(text):
    return [line.strip() for line in text.strip("\n").split("\n")]


def is_in(part, whole):
    return any(whole[i:i + len(part)] == part for i in range(len(whole) - len(part) + 1))


for file in files:
    name, text = file.relative_to(root), file.read_text(encoding="utf-8")
    for source, code in re.findall(r"^<!-- from (\S+) -->\n+```\w*\n(.*?)```", text, re.S | re.M):
        codes += 1
        if not (root / source).exists():
            wrong.append(f"{name}: {source} is not there")
            continue
        whole = lines_of((root / source).read_text(encoding="utf-8"))
        for part in re.split(r"^\s*// \.\.\.(?: .*)?$(?:\n\s*//     .*$)*", code, flags=re.M):
            part = lines_of(part)
            while part and not part[0]: part.pop(0)
            while part and not part[-1]: part.pop()
            if not is_in(part, whole):
                wrong.append(f"{name}: not in {source} any more: {part[0]}")
    if len(re.findall(r"^<!-- from ", text, re.M)) != len(re.findall(r"^<!-- from \S+ -->\n+```", text, re.M)):
        wrong.append(f"{name}: a `from` without code after it")
    # Skills that come from elsewhere have examples of links in them.
    prose = re.sub(r"```.*?```|`[^`\n]*`", "", text, flags=re.S)
    for link in re.findall(r"\]\(([^)\s]+)\)", prose) + re.findall(r'(?:src|href)="([^"]+)"', prose):
        if re.match(r"[a-z]+:|#", link):
            continue
        links += 1
        if not (file.parent / link.split("#")[0]).exists():
            wrong.append(f"{name}: leads nowhere: {link}")

packages = {path.name for path in (root / "packages").glob("plus-*") if path.is_dir()}
modules = set()
for package in packages:
    for source in (root / "packages" / package / "src").glob("*.dfy"):
        modules.update(re.findall(r"^\s*module (?:\{[^}]*\} )?(Plus\.[\w.]+)", source.read_text(encoding="utf-8"), re.M))
told = ""
for file in sorted((root / ".claude/skills").glob("dafny-*/**/*.md")):
    name, text = file.relative_to(root), file.read_text(encoding="utf-8")
    told += text
    for module in set(re.findall(r"`(Plus\.[A-Z]\w*(?:\.[A-Z]\w*)*)`", text)):
        # Plus.Zones.Load is a function in a module.
        if not any(module == known or module.startswith(known + ".") for known in modules) and not any(known.startswith(module + ".") for known in modules):
            wrong.append(f"{name}: there is no {module}")
    for path in set(re.findall(r"LIB/((?:packages|examples|templates|scripts|docs|tools)[\w./-]*)", text)):
        if "PACKAGE" not in path and not (root / path.rstrip(".")).exists():
            wrong.append(f"{name}: there is no {path}")
for package in sorted(packages):
    if not re.search(rf"{package}(?![\w-])", told) and f"Plus.{package[5:].capitalize()}`" not in told:
        wrong.append(f"the skills do not say what {package} is for")

# The tool takes these as proved: see Commands.Build.
released = re.search(r"const Released := \[(.*?)\]", (root / "tools/dafny-plus/src/Project.dfy").read_text(encoding="utf-8"), re.S)[1]
if set(re.findall(r'"([\w-]+)"', released)) != packages:
    wrong.append("tools/dafny-plus/src/Project.dfy: Released has other names than packages/")

print("\n".join(wrong) or f"{len(files)} documents: {links} links and {codes} pieces of code are right")
sys.exit(1 if wrong else 0)
