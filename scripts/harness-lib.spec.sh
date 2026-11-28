#!/usr/bin/env bash
# harness-lib.spec.sh — pure-logic self-test for scripts/harness-lib.sh.
# Runs in under a second; no gradle, no network, no repository state.

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=harness-lib.sh
source "$HERE/harness-lib.sh"

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
    printf '[OK]    %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf '[FAIL]  %s\n        expected: %s\n        actual:   %s\n' "$label" "$expected" "$actual"
  fi
}

assert_ok() {
  local label="$1"
  shift
  if "$@"; then
    PASS=$((PASS + 1))
    printf '[OK]    %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf '[FAIL]  %s (expected success)\n' "$label"
  fi
}

assert_fails() {
  local label="$1"
  shift
  if "$@"; then
    FAIL=$((FAIL + 1))
    printf '[FAIL]  %s (expected failure)\n' "$label"
  else
    PASS=$((PASS + 1))
    printf '[OK]    %s\n' "$label"
  fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ── BACKLOG parsing ────────────────────────────────────────────────────────
cat > "$WORK/BACKLOG.md" <<'EOF'
# Backlog

## Status legend

- status: pending

## US-001 — Log in
- status: active
- value: users want in
- acceptance:
  - token issued

## US-002 — Log out
- status: pending
EOF

STORIES="$(backlog_stories "$WORK/BACKLOG.md")"
assert_eq "backlog: two stories" "2" "$(printf '%s\n' "$STORIES" | wc -l | tr -d ' ')"
assert_eq "backlog: first id" "US-001" "$(printf '%s\n' "$STORIES" | head -n1 | cut -f1)"
assert_eq "backlog: first status" "active" "$(printf '%s\n' "$STORIES" | head -n1 | cut -f2)"
assert_eq "backlog: first title" "Log in" "$(printf '%s\n' "$STORIES" | head -n1 | cut -f3)"
assert_eq "backlog: legend is not a story" "2" "$(printf '%s\n' "$STORIES" | grep -c '^US-')"
assert_eq "backlog: no errors" "" "$(backlog_errors "$WORK/BACKLOG.md")"

cat > "$WORK/BAD.md" <<'EOF'
## US-001 — Missing status
- value: x

## US-002 — Bad status
- status: shipped
EOF
assert_eq "backlog: errors reported" "2" "$(backlog_errors "$WORK/BAD.md" | wc -l | tr -d ' ')"

# ── touches ────────────────────────────────────────────────────────────────
assert_ok "touches: parent and child overlap" touches_overlap "src/auth/" "src/auth/http/"
assert_ok "touches: glob overlaps base" touches_overlap "src/**" "src/a/"
assert_fails "touches: siblings are disjoint" touches_overlap "src/auth/" "src/user/"
assert_ok "touches: exact file matches" path_matches_touches "src/a/B.java" "src/a/"
assert_fails "touches: outside prefix rejected" path_matches_touches "src/b/B.java" "src/a/"
assert_ok "touches: empty pattern means everything" path_matches_touches "README.md" ""

# ── activities ─────────────────────────────────────────────────────────────
ACTIVITIES='[
  {"id":"ACT-01","storyId":"US-001","name":"model","status":"pending","dependsOn":[],"touches":["src/auth/"],"tasks":[{"id":"T-01","description":"doc","status":"pending"}]},
  {"id":"ACT-02","storyId":"US-001","name":"http","status":"pending","dependsOn":[],"touches":["src/http/"],"tasks":[{"id":"T-01","description":"doc","status":"pending"}]},
  {"id":"ACT-03","storyId":"US-001","name":"tests","status":"pending","dependsOn":["ACT-01"],"touches":["src/test/"],"tasks":[{"id":"T-01","description":"doc","status":"pending"}]}
]'
STORY_IDS='["US-001","US-002"]'
assert_eq "activities: valid plan" "" "$(activities_validate "$ACTIVITIES" "$STORY_IDS")"

BAD_ACTIVITY='[{"id":"ACT-01","storyId":"US-999","name":"x","status":"nope","tasks":[]}]'
ERRS="$(activities_validate "$BAD_ACTIVITY" "$STORY_IDS")"
assert_eq "activities: four problems found" "4" "$(printf '%s\n' "$ERRS" | wc -l | tr -d ' ')"

CYCLE='[
  {"id":"A","storyId":"US-001","name":"a","status":"pending","dependsOn":["B"],"touches":["a/"],"tasks":[{"id":"t","description":"d","status":"pending"}]},
  {"id":"B","storyId":"US-001","name":"b","status":"pending","dependsOn":["A"],"touches":["b/"],"tasks":[{"id":"t","description":"d","status":"pending"}]}
]'
assert_ok "activities: cycle detected" activity_cycle "$CYCLE"
assert_fails "activities: acyclic plan passes" activity_cycle "$ACTIVITIES"

# ── scheduling ─────────────────────────────────────────────────────────────
SCHEDULE="$(plan_batches "$ACTIVITIES" "US-001")"
assert_eq "schedule: two batches" "2" "$(jq '.batches | length' <<< "$SCHEDULE")"
assert_eq "schedule: batch 1 is parallel" "ACT-01 ACT-02" "$(jq -r '.batches[0] | join(" ")' <<< "$SCHEDULE")"
assert_eq "schedule: batch 2 waits" "ACT-03" "$(jq -r '.batches[1] | join(" ")' <<< "$SCHEDULE")"

OVERLAP='[
  {"id":"A","storyId":"US-001","name":"a","status":"pending","dependsOn":[],"touches":["src/shared/"],"tasks":[{"id":"t","description":"d","status":"pending"}]},
  {"id":"B","storyId":"US-001","name":"b","status":"pending","dependsOn":[],"touches":["src/shared/x/"],"tasks":[{"id":"t","description":"d","status":"pending"}]}
]'
assert_eq "schedule: overlapping touches serialize" "2" "$(plan_batches "$OVERLAP" "US-001" | jq '.batches | length')"

assert_eq "schedule: unknown story is empty" "0" "$(plan_batches "$ACTIVITIES" "US-404" | jq '.batches | length')"
assert_fails "claim: out-of-batch activity rejected" \
  bash -c "source '$HERE/harness-lib.sh'; [ -z \"\$(claim_errors '$ACTIVITIES' ACT-03 '$SCHEDULE')\" ]"
assert_ok "claim: in-batch activity accepted" \
  bash -c "source '$HERE/harness-lib.sh'; [ -z \"\$(claim_errors '$ACTIVITIES' ACT-01 '$SCHEDULE')\" ]"

# ── modes ──────────────────────────────────────────────────────────────────
assert_eq "mode: fast skips tests" "yes" "$(mode_for_step fast | tr ',' '\n' | grep '^test=' | cut -d= -f2 | sed 's/skip/yes/')"
assert_ok "mode: story builds" bash -c "source '$HERE/harness-lib.sh'; mode_for_step story | grep -q 'build=production'"
assert_ok "mode: activity checks touches" bash -c "source '$HERE/harness-lib.sh'; mode_for_step activity | grep -q 'touches=yes'"

echo
if [ "$FAIL" -eq 0 ]; then
  printf '[OK]    harness self-test: %d assertions\n' "$PASS"
  exit 0
fi
printf '[FAIL]  harness self-test: %d passed, %d failed\n' "$PASS" "$FAIL"
exit 1
