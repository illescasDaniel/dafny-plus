# For coding agents

Verified Dafny packages (`packages/`), examples and templates. [README.md](README.md) says what they are for, [PLAN.md](PLAN.md) has the
design rules (section 3.2) and what was learned.

- Write programs or packages: read the skills [dafny-plus](.claude/skills/dafny-plus/SKILL.md),
  [dafny-proofs](.claude/skills/dafny-proofs/SKILL.md) and [dafny-externs](.claude/skills/dafny-externs/SKILL.md) first.
- No `assume`. `{:axiom}` only on externs, and each is listed in [DOC-005](docs/proofs-and-trust.md).
- Before a commit: `scripts/check.sh`. It skips what did not change.
- Code in a README that says `<!-- from FILE -->` is a copy: `scripts/check-docs.py` tells when the file has changed.

## Docs

Project docs are in `docs/`; start at [docs/INDEX.md](docs/INDEX.md) (generated, one line per doc). Cite docs by ID (`DOC-005`).
Code at HEAD wins over a doc. Before changing code, find the docs that cover it
(`python3 .claude/skills/docs-1/scripts/docs_index.py covers <file>`) and update them in the same change, then run
`docs_index.py write` and `check`. Full protocol: the `docs-1` skill. READMEs: the `create-repo-skill` skill.
