# 0002: a standalone contract is one file on the base ref

Proposed 16 Nov 2026, ahead of SK-24. Written by the coordinator; accepted when SK-24 merges.

## Context
The gate's strongest checks need to know what a change was meant to be: which files it may
touch (`boundary`) and which commands prove it (`accept`). Today that lives in one place, a
task entry in `docs/plan/wps.json`, next to a brief, a board claim and a workspace. A
repository that only wants its agents' pull requests judged has none of those, and SK-23's
standalone mode therefore drops both checks.

A reviewer who reads a diff after the fact, human or model, is guessing at intent. The
alternative is to fix the definition of done before the work starts, somewhere the worker
cannot reach.

## Decision
A contract is a JSON file at `.skein/contracts/<id>.json`, read **from the base ref**, never
from the working tree. Merging it to the base branch is the approval. Its keys:

| key | required | what |
|---|---|---|
| `version` | no | absent or `1`; a greater number fails the `contract` check |
| `id` | yes | equals the file name without `.json`; `[A-Za-z0-9][A-Za-z0-9._-]*` |
| `title` | no | one line, shown in the job summary |
| `owned` | yes | non-empty list of globs the change may touch |
| `accept` | yes | non-empty list of commands that must exit 0 |
| `revises` | no | globs of existing test files the change may rewrite (SK-25) |
| `mutation` | no | `{ "min": 0..1, "max": whole number }`, defaults `0.5` and `20`; `max: 0` turns the check off (SK-26) |
| `source` | no | where the work was asked for, an issue URL for instance |

`owned`, `accept` and `id` mean what they mean in a plan task, so a plan task can be turned
into a contract by copying those fields. Unknown keys are ignored.

A pull request finds its contract by `--contract <id>`, or else by its branch name, with the
rule the plan already uses for tasks (`lib/gate.mjs:121-124`). A branch that names no contract
is judged by the contract-free checks only, and the result line then carries no `contract`
entry: that absence is how a caller tells "passed, a human still reads it" from "passed
against an approved contract".

No contract can grant `.skein/**`. A change to the rules or to a contract is its own pull
request, with no contract, read by a person.

The `SKEIN_GATE_RESULT` line keeps its shape. With a contract in force `task=` carries the
contract id and `checks=` gains `contract`, `boundary`, `accept`, and later `oracle` and
`mutation`.

## Consequences
Approval moves from the diff to the contract: a person reads some twenty lines before the work
instead of the whole change after it. The cost is that a contract has to be written and merged
first, which is one more pull request per piece of work until something drafts it from the
issue.

The branch name is chosen by whoever opens the pull request, so a worker can pick which
approved contract judges it. It cannot widen one, and the job summary names the contract used.

Plan tasks are untouched. A repository that runs the full kit keeps its plan; contracts are
for repositories that do not.
