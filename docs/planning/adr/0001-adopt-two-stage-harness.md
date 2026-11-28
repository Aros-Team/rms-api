# 0001 — Adopt the two-stage harness

- Status: accepted
- Date: 2026-11-28
- Deciders: project owner

## Context

The previous harness was a single shell script that ran every gate on every
invocation, with typed activities and an agent reviewer. It had no foundation
documents, no story model and no mechanical protection against writing code
before the design existed.

## Decision

Adopt the two-stage harness:

- **PLANNING** produces the foundation (`docs/planning/**`, C4 diagrams,
  sequences, ADRs, `BACKLOG.md`) and locks code and tests.
- **DEVELOPMENT** derives activities just-in-time from one selected story,
  schedules parallel batches from `dependsOn` + `touches`, and closes with the
  user's approval.
- The stage lives in `.harness/state.json` (tracked) and is one-way.
- The engine stays in bash (`scripts/harness.sh`), because the repository's
  tooling is already shell + Gradle and no extra runtime should be required.
- A plugin (`.opencode/plugins/harness-guard.js`) enforces the planning lock,
  batch claims and `touches` at edit time.
- Review is the user's: there is no reviewer role.

## Consequences

- Code cannot appear before the foundation; the plugin rejects it.
- Activities are not pre-generated; the backlog stays coarse.
- Every activity starts with documentation and its tests.
- A batch of N activities must run with N executors.
- The old `harness/harness.sh` and `implementation-reviewer.md` are retired.
