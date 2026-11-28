# Git Tracking Contract

> What belongs in git and what must never be committed.

## Tracked

| Path | Why |
| ---- | --- |
| `src/`, `build.gradle`, `settings.gradle`, `gradle/`, `gradlew*` | source and build |
| `src/main/resources/db/migration/` | Flyway history |
| `BACKLOG.md` | user stories, owned by the user |
| `.harness/state.json` | the stage is a project decision |
| `docs/planning/**` | foundation |
| `docs/harness/**` | harness contract |
| `docs/domains/**`, `docs/contracts/**`, `docs/plans/**` | references and pending plans |
| `AGENTS.md` | agent entry point |
| `.opencode/agent/*`, `.opencode/plugins/*` | roles and guard |
| `opencode.json` | shared permissions |
| `scripts/**` | harness engine, logic, self-test, bootstrap |
| `activities.schema.json` | activity schema |
| `progress/history.md` | durable session record |
| `progress/explore/.gitkeep` | research notes folder |
| `Taskfile.yml`, `compose.yml`, `Dockerfile` | developer entry points |
| `.env.example` | config contract, never real secrets |

## Ignored

| Path | Why |
| ---- | --- |
| `activities.json` | local plan of the selected story |
| `progress/current.md`, `progress/explore/*` | live session state |
| `.harness/schedule.json`, `.harness/claims/**`, `.harness/approvals.json`, `.harness/last-story.json` | runtime state |
| `build/`, `.gradle/` | build output (including Dokka) |
| `.env` | secrets |
| `uploads/`, `bin/`, `*.log` | runtime artifacts |

## Verify

```bash
git check-ignore -v activities.json .harness/schedule.json progress/current.md
git ls-files .harness/ docs/planning/ progress/
git status --ignored --short | head -40
```

## Rules

- Never commit a secret to make the harness green. A credential in git is a
  release blocker.
- Never commit generated documentation (`build/dokka/`).
- `.harness/state.json` is the only file inside `.harness/` that is tracked: it
  records the stage, not the session.
- If a state file appears in `git status`, the `.gitignore` is wrong; fix the
  rule, not the file.
