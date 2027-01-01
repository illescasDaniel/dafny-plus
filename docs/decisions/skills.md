---
id: DOC-017
title: One short skill with guides, and not one for each package
summary: How the skills for coding agents are divided, which four forms were tried with fresh agents on four tasks, what they cost, and how the skills are kept right
type: decision
status: current
updated: 2026-12-31
verified: 2027-01-01 98b11f2
covers: [.claude/skills/dafny-plus, .claude/skills/dafny-proofs, .claude/skills/dafny-externs, scripts/check-docs.py, scripts/new-project.sh, scripts/pack-linux.sh]
related: [DOC-001, DOC-007]
supersedes:
superseded_by:
---

# One short skill with guides, and not one for each package

There are 21 packages. A coding agent has to find the right one and use it as it is, and not as it remembers something similar.

## Choice

- **`dafny-plus`**, 12 KB: where things are, a table from what one needs to the module that has it, the shape of a program, which checks are enough, and mistakes with their messages. It leads to
  the `.md` of a module for everything else.
- **Guides next to it**, 1 to 5 KB, for a service, a page and a desktop program. They are read by who makes one.
- **`dafny-proofs` and `dafny-externs`** stay skills of their own. They are of use without these packages, and most programs need neither.
- **What a module does is said once, in its `.md`.** People read the same text, and a check that compiles its examples keeps it right.

## What was tried

Four forms, each with four tasks and a new agent for each: a report from a large log with rules in YAML, a service for lending books, a page that shares costs, and a watcher of prices in a shop
that keeps them in Redis. The agents (a mid-sized model) knew only the task and had the packages as a user has them. Hidden programs then tried 17 to 44 things for each task, and looked whether everything is proved, without
axioms.

Thousands of tokens, calls of tools, and minutes, one agent for each:

| Form | Log | Books | Costs | Prices | `build` |
|---|---|---|---|---|---|
| no skill | 149, 28, 62 | stopped after 100 min, while `lem build` ran | 160, 41, 67 | 177, 29, 40 | slow |
| the three skills as they were, 18 KB in one file | 139, 23, 37 | 185, 49, 77 | 155, 27, 24 | 157, 23, 25 | slow |
| one skill for each package | 145, 19, 10 | 175, 21, 18 | 144, 20, 8 | 154, 19, 6 | fast |
| one short skill with guides | 126, 16, 14 | 183, 26, 25 | 141, 20, 11 | 138, 19, 9 | fast |
| the same with what these runs taught: today's | 137, 19, 9 | 163, 17, 10 | 132, 15, 4 | 162, 22, 11 | fast |

Every program that was finished passed all hidden checks and was proved, without axioms.

- **All forms led to right programs.** Even without a skill the agents found the documents of the modules, and these are what matters. So a skill should be short and point to them.
- **The forms with a skill cost about the same.** The same form took 138 and 162 thousand tokens for the same task: that is more than between the forms. The choice does not rest on these numbers.
- **One for each package** says everything twice, there and in the `.md`, and somebody has to keep both right. The descriptions of 21 more skills are always in view, 6 KB instead of 1, also in projects that use two packages.
  The agents read these skills and then the `.md` files too, and called them "module lists only".
- **Several skills by kind of program** were not measured. The text is that of the guides, but its descriptions would always be in view.
- **The tool cost more than the text.** `dafny-plus build` and `lem build` proved the packages again, 10 to 20 minutes each, and ran out of memory with others beside them. Now `build` proves what you wrote, and takes a minute or two: that is most of the difference in time.
- One run for each form and task, by one model, with others at work on the machine: the times are rough, and only the step from slow to fast is certain.

## Kept right

- `scripts/check-docs.py` looks whether the modules, packages and files that the skills name are there, and whether they name each package.
- What agents get wrong goes into the table of mistakes with its message, or better into the tool or the package: the fast `build`, and pages that use `Result.GetOr`, came from these runs.
- `new-project.sh` copies the three skills, with the guides, into each new project, and the archive of a release has them.
