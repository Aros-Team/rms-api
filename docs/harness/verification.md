# Verification

> How RMS API decides that work is correct. The harness is the executable
> source of truth; this document explains the policy.

---

## 0. The stage decides what can run

`.harness/state.json` holds the stage. It is one-way.

| Stage | Exists for | Cannot do |
| ----- | ---------- | --------- |
| `planning` | foundation, contracts, diagrams, backlog | code, tests, build, implementation |
| `development` | stories -> activities -> tasks | return to planning |

A development command in `planning` exits with `[BLOCKED]`. It is not silently
skipped: the agent must not believe it verified something it did not.

The plugin (`.opencode/plugins/harness-guard.js`) blocks source edits while in
planning, and blocks edits outside a claimed activity's `touches` during a
batch.

---

## 1. Planning gates

| Gate | Proves |
| ---- | ------ |
| `planning-structure` | `docs/planning/{adr,c4,sequences}` exist |
| `backlog` | `BACKLOG.md` parses; statuses valid; max 1 active |
| `planning-docs` | foundation docs exist, have content and no `{{placeholders}}` |
| `puml` | every diagram has balanced `@startuml`/`@enduml` and is not empty |
| `docsgen-config` | a documentation generator is configured (Dokka) |
| `harness self-test` | `scripts/harness-lib.spec.sh` is green |

Running `--start-dev` re-runs them; a red foundation cannot enter development.

---

## 2. Development gates

| Gate | Proves | Step |
| ---- | ------ | ---- |
| `harness self-test` | scheduling/backlog logic unchanged | every step |
| `format` | Spotless is stable | iteration, activity, story |
| `lint` | Checkstyle main + test pass (including Javadoc rules) | iteration, activity, story |
| `type` | `compileJava` + `compileTestJava` succeed | iteration, activity, story |
| `structure` | hexagonal rules, required dirs, BigDecimal baseline, test headers | every step |
| `docs` | harness docs exist and are not placeholders | iteration, activity, story |
| `test` | targeted classes (activity) or the full suite (story) | iteration, activity, story |
| `build` | `assemble` produces the artifact | story |
| `docsgen` | `dokkaHtml` runs | activity, story |
| `touches` | no changed file falls outside the batch's `touches` | activity |

Javadoc is the docblock rule: Checkstyle requires type/method Javadoc and the
structure gate requires a `Tests for {@link ...}` header on every `*Test.java`.
Without those rules the documentation policy is a lie.

### Cost model

Gradle cannot lint a single file for Spotless/Checkstyle, so "changed" gates run
the project-wide task with `--configuration-cache`. Tests are the exception: the
harness maps a changed `Foo.java` to `FooTest.java` and runs
`./gradlew test --tests aros...FooTest`. A migration or build-file change forces
the full suite.

---

## 3. Steps and commands

| Command | Step | Runs |
| ------- | ---- | ---- |
| `./scripts/harness.sh --planning` | planning | planning gates |
| `./scripts/harness.sh --fast` | iteration | format/lint + structure + self-test |
| `./scripts/harness.sh` | iteration | format/lint + affected type + targeted tests + structure + docs |
| `./scripts/harness.sh --activity ACT-xx` | activity | iteration + docsgen + `touches` |
| `./scripts/harness.sh --story US-xxx` | story | all gates + build + full tests + docsgen + approval |
| `./scripts/harness.sh --explain` | — | prints the gate set, runs nothing |

Exit codes:

- `0` green.
- `1` failed.
- `3` story gates green but **user approval is missing**. This is the human
  boundary, not an error to bypass.

---

## 4. The story boundary

1. All activities of the story are `done`.
2. The story is `- status: awaiting-approval` in `BACKLOG.md`.
3. `--story` runs the full gate. If it exits `3`, present the evidence and ask.
4. On approval: `--approve-story US-xxx --by <name>`, then `--story` again.
5. Mark `done`; archive to `progress/history.md`; clear `activities.json`.

An agent can never approve. There is no reviewer role to outsource it to.

---

## 5. Parallelism

`--schedule` turns `dependsOn` + `touches` into batches:

- A batch is a set of pending activities whose dependencies are done and whose
  `touches` do not overlap.
- Activities inside a batch run in parallel, one executor each.
- Batches run sequentially.

Rules:

- A batch of N requires N executors launched in one message.
- Each executor claims before editing (`--claim`). The plugin blocks edits until
  all N claims exist, so serial execution cannot silently pass.
- Activity verification is serial, after the executor returns.
- Missing `touches` means the activity runs alone.

---

## 6. Documentation as a system

- Planning docs are hand written and **stay editable** in development.
- In-code Javadoc is the source of truth for what the code does.
- Dokka (`./gradlew dokkaHtml`) produces the readable docs from the Javadoc;
  output goes to `build/dokka/` and is never committed.
- A decision change writes an ADR and updates the affected planning doc or
  diagram in the same activity.

---

## 7. Costs and anti-patterns

- `--fast` is the edit loop. Do not run `--story` after every edit.
- At most two story-level runs per story: one for evidence, one to confirm after
  approval. A third needs a reason.
- Do not run gates while an executor is editing.
- Do not run `docsgen` on every save; activity and story close are enough.
- A false green is worse than a false red: when a gate is not configured, the
  harness says `[SKIP]`; it does not pretend.

---

## 8. Acceptance for this harness

- [ ] `--planning` is green on the foundation.
- [ ] `--activity` in planning exits non-zero with `[BLOCKED]`.
- [ ] `--start-dev` without `--user-approved` fails.
- [ ] `--schedule` prints parallel batches for independent activities.
- [ ] `--claim` rejects an activity outside the current batch.
- [ ] `--activity` fails when a file outside `touches` changed.
- [ ] `--story` exits `3` without approval.
- [ ] `--story` passes after `--approve-story`.
- [ ] The plugin denies source edits in planning.
- [ ] The plugin denies edits until the batch is fully claimed.
- [ ] `bash scripts/harness-lib.spec.sh` is green in under one second.
