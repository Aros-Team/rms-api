#!/usr/bin/env bash
# build-harness.sh — idempotent bootstrap for the two-stage harness.
#
# Creates only what is missing: never overwrites a file that already exists.
# Run it after a fresh clone or when the harness reports missing base files.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

created=0
exists=0

announce_created() { printf 'Created %s\n' "$1"; created=$((created + 1)); }
announce_exists() { printf 'Exists   %s\n' "$1"; exists=$((exists + 1)); }

mkdir -p .harness progress docs/planning/adr docs/planning/c4 docs/planning/sequences docs/harness scripts

# ── state ──────────────────────────────────────────────────────────────────
if [ ! -f .harness/state.json ]; then
  printf '{\n  "stage": "planning",\n  "startedAt": null,\n  "approvedBy": null\n}\n' > .harness/state.json
  announce_created ".harness/state.json"
else
  announce_exists ".harness/state.json"
fi

# ── activities ─────────────────────────────────────────────────────────────
if [ ! -f activities.json ]; then
  printf '{\n  "$schema": "./docs/harness/activities.schema.json",\n  "activities": []\n}\n' > activities.json
  announce_created "activities.json"
else
  announce_exists "activities.json"
fi

# ── backlog ────────────────────────────────────────────────────────────────
if [ ! -f BACKLOG.md ]; then
  cat > BACKLOG.md <<'EOF'
# Backlog

## Status legend

| Status              | Meaning                                                 |
| ------------------- | ------------------------------------------------------- |
| `pending`           | Not selected. No activities exist for it.               |
| `active`            | The only story being worked on. Activities are derived. |
| `awaiting-approval` | Work is finished and waiting for the user's verdict.    |
| `done`              | User-approved and closed.                               |
| `dropped`           | Deliberately discarded; keep it for context.            |

Exactly one story may be `active` and one may be `awaiting-approval`.

---

## US-001 — First story

- status: pending
- value: what the user wants and why
- acceptance:
  - the observable outcome
- open questions:
EOF
  announce_created "BACKLOG.md"
else
  announce_exists "BACKLOG.md"
fi

# ── progress ───────────────────────────────────────────────────────────────
if [ ! -f progress/current.md ]; then
  cat > progress/current.md <<'EOF'
# Current Session

## Story
- ID:
- Status:

## Batch
- Current:
- Pending:

## Plan

## Notes

## Blockers

---
EOF
  announce_created "progress/current.md"
else
  announce_exists "progress/current.md"
fi

if [ ! -f progress/history.md ]; then
  printf '# Session History\n\n---\n' > progress/history.md
  announce_created "progress/history.md"
else
  announce_exists "progress/history.md"
fi

# ── planning tree ──────────────────────────────────────────────────────────
printf 'Ensure   docs/planning/{adr,c4,sequences}/\n'
printf 'Ensure   docs/harness/\n'
printf 'Ensure   scripts/\n'

echo
printf 'Harness bootstrap: %d created, %d already present.\n' "$created" "$exists"
echo "Next: ./scripts/harness.sh --planning"
