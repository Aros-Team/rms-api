# Harness Architecture

> How the verification layer is built. The product architecture lives in
> `docs/planning/architecture.md`.

## Components

| Piece | File | Responsibility |
| ----- | ---- | -------------- |
| Engine | `scripts/harness.sh` | stage, gates, commands, exit codes |
| Logic | `scripts/harness-lib.sh` | backlog parsing, activity validation, batching, touches |
| Self-test | `scripts/harness-lib.spec.sh` | pure-logic assertions, < 1 s |
| Bootstrap | `scripts/build-harness.sh` | creates missing state/backlog/progress |
| Guard | `.opencode/plugins/harness-guard.js` | planning lock, batch claims, `touches` at edit time |
| State | `.harness/state.json` | the stage (tracked) |
| Local state | `activities.json`, `progress/current.md`, `.harness/{schedule,claims,approvals}` | ignored |

The engine is **bash + jq + git + gradle**: the repo already runs bash for its
tooling and has `jq` available. No Node runtime is required for verification.

## Flow

```
harness.sh
  load_stage()            .harness/state.json -> planning | development
  planning  -> structure, backlog, docs, puml, docsgen-config, self-test
  development
     --schedule  -> plan_batches()  -> .harness/schedule.json
     --claim     -> claim_errors()  -> .harness/claims/ACT-x.json
     --activity  -> dev gates + touches diff check + release claim
     --story     -> full gates + approvals.json -> exit 3 until approved
```

## Gate mapping

| Gate | Command |
| ---- | ------- |
| format | `./gradlew spotlessCheck --configuration-cache` |
| lint | `./gradlew checkstyleMain checkstyleTest --configuration-cache` |
| type | `./gradlew compileJava compileTestJava --configuration-cache` |
| test (full) | `./gradlew test --configuration-cache` |
| test (targeted) | `./gradlew test --tests <class> ...` |
| build | `./gradlew assemble --configuration-cache` |
| docsgen | `./gradlew dokkaHtml --configuration-cache` |
| structure | bash rules in `run_structure` |
| touches | `git diff` against the batch's `touches` |

Optional gates (`contract`, `docblocks`) are empty: the project has no separate
contract runner and Checkstyle already enforces Javadoc.

## Why bash and not a framework

- No extra runtime to bootstrap on CI or a fresh clone.
- The gates are Gradle invocations; a shell dispatcher is the thinnest wrapper.
- The scheduling/validation logic is isolated in `harness-lib.sh` and covered by
  a pure self-test, so it stays testable without the repo.

## Performance

- `--fast` runs two Gradle tasks and the self-test.
- Tests are targeted from changed files; migrations and build files force the
  full suite.
- Gradle uses `--configuration-cache`.
- One docsgen run per activity close, not per save.
