#!/usr/bin/env bash
# harness.sh — two-stage verification harness for the RMS API.
#
#   PLANNING     docs/planning/**, BACKLOG.md. No code, no tests.
#   DEVELOPMENT  stories -> activities -> tasks. Code, tests, docs generator.
#
# Usage:  ./scripts/harness.sh [command]
#
# Exit codes: 0 green, 1 failed, 3 green but awaiting user approval.
#
# The engine is bash on purpose: this repo's tooling already is (gradlew,
# harness scripts), and a shell harness has no runtime to install.

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# shellcheck source=harness-lib.sh
source "$ROOT/scripts/harness-lib.sh"

HARNESS_DIR="$ROOT/.harness"
STATE_PATH="$HARNESS_DIR/state.json"
SCHEDULE_PATH="$HARNESS_DIR/schedule.json"
APPROVALS_PATH="$HARNESS_DIR/approvals.json"
CLAIMS_DIR="$HARNESS_DIR/claims"
LAST_STORY_PATH="$HARNESS_DIR/last-story.json"

# ─── CONFIG ────────────────────────────────────────────────────────────────
# Gates are gradle tasks. Set a gate to "" to skip it (docsgen is mandatory in
# PLANNING, so leaving it empty keeps the stage locked).
GATE_FORMAT="./gradlew spotlessCheck --configuration-cache"
GATE_LINT="./gradlew checkstyleMain checkstyleTest --configuration-cache"
GATE_TYPE="./gradlew compileJava compileTestJava --configuration-cache"
GATE_TEST_FULL="./gradlew test --configuration-cache"
GATE_BUILD="./gradlew assemble --configuration-cache"
GATE_DOCSGEN="./gradlew dokkaGenerate"
GATE_CONTRACT=""

# Changed files under these roots are code and select the targeted test path.
CODE_ROOTS="src/ scripts/"
TEST_ROOTS="src/test/"

# GATE: planning-docs — path:minimum-words.
PLANNING_DOCS=(
  "docs/planning/overview.md:80"
  "docs/planning/architecture.md:120"
  "docs/planning/stack.md:80"
  "docs/planning/structure.md:80"
  "docs/planning/contracts.md:60"
  "docs/planning/adr/README.md:30"
  "docs/planning/c4/context.puml:8"
  "docs/planning/c4/container.puml:8"
  "docs/planning/c4/component.puml:8"
  "docs/planning/sequences/order-lifecycle.puml:8"
  "docs/planning/sequences/preparation-flow.puml:8"
)
PLANNING_DIRS=(
  "docs/planning"
  "docs/planning/adr"
  "docs/planning/c4"
  "docs/planning/sequences"
)

# Development docs (the harness contract itself).
DOCS=(
  "AGENTS.md:60"
  "docs/harness/verification.md:80"
  "docs/harness/structure.md:60"
)

# Project structure rules.
REQUIRED_DIRS=("src/main/java" "src/test/java" "docs/planning" "docs/harness" "scripts")
BIGDECIMAL_BASELINE="docs/harness/bigdecimal-baseline.txt"
TEST_HEADER_BASELINE="docs/harness/test-header-baseline.txt"

STATE_PATHS="activities.json
BACKLOG.md
progress/
.harness/"

# ─── Output ────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; GREY='\033[0;90m'; CYAN='\033[0;36m'; NC='\033[0m'
EXIT=0
ok()   { printf "${GREEN}[OK]${NC}    %s\n" "$*"; }
warn() { printf "${YELLOW}[WARN]${NC}  %s\n" "$*"; }
skip() { printf "${GREY}[SKIP]${NC}  %s\n" "$*"; }
fail() { printf "${RED}[FAIL]${NC}  %s\n" "$*"; EXIT=1; }
info() { printf "${CYAN}[INFO]${NC}  %s\n" "$*"; }

blocked() {
  printf "${RED}[BLOCKED]${NC} %s\n" "$*"
  exit 1
}

# ─── CLI parsing ───────────────────────────────────────────────────────────
FLAG_STAGE=0; FLAG_PLANNING=0; FLAG_START_DEV=0; FLAG_APPROVED=0
FLAG_FAST=0; FLAG_CHANGED=0; FLAG_EXPLAIN=0; FLAG_HELP=0
VALUE_SCHEDULE=""; VALUE_CLAIM=""; VALUE_ACTIVITY=""; VALUE_STORY=""; VALUE_APPROVE=""; VALUE_BY=""
HAS_SCHEDULE=0

argv=("$@")
i=0
while [ "$i" -lt "${#argv[@]}" ]; do
  arg="${argv[$i]}"
  case "$arg" in
    --help) FLAG_HELP=1 ;;
    --stage) FLAG_STAGE=1 ;;
    --planning) FLAG_PLANNING=1 ;;
    --start-dev) FLAG_START_DEV=1 ;;
    --user-approved) FLAG_APPROVED=1 ;;
    --fast) FLAG_FAST=1 ;;
    --changed) FLAG_CHANGED=1 ;;
    --explain) FLAG_EXPLAIN=1 ;;
    --schedule|--schedule=*) HAS_SCHEDULE=1; VALUE_SCHEDULE="${arg#--schedule=}"; [ "$VALUE_SCHEDULE" = "$arg" ] && VALUE_SCHEDULE="" ;;
    --claim|--claim=*) VALUE_CLAIM="${arg#--claim=}"; [ "$VALUE_CLAIM" = "$arg" ] && VALUE_CLAIM="" ;;
    --activity|--activity=*) VALUE_ACTIVITY="${arg#--activity=}"; [ "$VALUE_ACTIVITY" = "$arg" ] && VALUE_ACTIVITY="" ;;
    --story|--story=*) VALUE_STORY="${arg#--story=}"; [ "$VALUE_STORY" = "$arg" ] && VALUE_STORY="" ;;
    --approve-story|--approve-story=*) VALUE_APPROVE="${arg#--approve-story=}"; [ "$VALUE_APPROVE" = "$arg" ] && VALUE_APPROVE="" ;;
    --by|--by=*) VALUE_BY="${arg#--by=}"; [ "$VALUE_BY" = "$arg" ] && VALUE_BY="" ;;
    --*) warn "Unknown flag $arg ignored." ;;
  esac
  case "$arg" in
    --schedule|--claim|--activity|--story|--approve-story|--by)
      next="${argv[$((i + 1))]:-}"
      if [ -n "$next" ] && [ "${next#--}" = "$next" ]; then
        case "$arg" in
          --schedule) VALUE_SCHEDULE="$next" ;;
          --claim) VALUE_CLAIM="$next" ;;
          --activity) VALUE_ACTIVITY="$next" ;;
          --story) VALUE_STORY="$next" ;;
          --approve-story) VALUE_APPROVE="$next" ;;
          --by) VALUE_BY="$next" ;;
        esac
        i=$((i + 1))
      fi
      ;;
  esac
  i=$((i + 1))
done

print_help() {
  cat <<'EOF'
Usage: ./scripts/harness.sh [command]

  (default)                 Stage-aware: planning gates | iteration gates
  --stage                   Print stage, backlog and schedule summary
  --planning                Planning gates (planning stage only)
  --start-dev               PLANNING -> DEVELOPMENT (requires --user-approved)
  --schedule [US-x]         Compute batches and write .harness/schedule.json
  --claim ACT-x             Register an executor claim for the current batch
  --activity ACT-x          Activity gates + touches diff check
  --story US-x              Story gates (full) + approval check
  --approve-story US-x      Record user approval (requires --by <name>)
  --fast                    Changed format/lint + structure
  --changed                 Iteration gates from the working tree
  --explain                 Print the gate set and run nothing
  --help                    Show this help

The stage is exclusive and one-way. Development cannot return to planning.
EOF
}

if [ "$FLAG_HELP" -eq 1 ]; then print_help; exit 0; fi

# ─── State, backlog, activities ─────────────────────────────────────────────
load_stage() {
  STAGE="planning"
  if [ ! -f "$STATE_PATH" ]; then
    warn "No .harness/state.json; assuming PLANNING. Run scripts/build-harness.sh."
    return
  fi
  local stage
  stage="$(jq -r '.stage // empty' "$STATE_PATH" 2>/dev/null)"
  case "$stage" in
    planning | development) STAGE="$stage" ;;
    *) fail "invalid stage \"$stage\" in .harness/state.json"; exit 1 ;;
  esac
}

save_state() {
  mkdir -p "$HARNESS_DIR"
  jq -n --arg stage "$1" --arg at "$2" --arg by "$3" \
    '{stage: $stage, startedAt: $at, approvedBy: $by, previousStage: "planning"}' > "$STATE_PATH"
}

load_backlog() {
  if [ ! -f BACKLOG.md ]; then
    fail "backlog: BACKLOG.md is missing"
    return 1
  fi
  backlog_stories BACKLOG.md
}

backlog_gate() {
  local stories errors count
  if ! stories="$(load_backlog)"; then return 1; fi
  errors="$(backlog_errors BACKLOG.md)"
  if [ -n "$errors" ]; then
    while IFS= read -r line; do fail "backlog: $line"; done <<< "$errors"
  fi
  count="$(printf '%s\n' "$stories" | grep -c '^US-' || true)"
  if [ "${count:-0}" -eq 0 ]; then
    fail "backlog: no user stories (add at least one ## US-001 heading)"
  fi
  if [ -z "$errors" ] && [ "${count:-0}" -gt 0 ]; then
    ok "backlog ($count stories)"
  fi
}

load_activities() {
  if [ ! -f activities.json ]; then
    warn "activities.json missing; create it from docs/harness/activities.schema.json."
    echo '[]'
    return
  fi
  jq -c 'if type == "array" then . else (.activities // []) end' activities.json
}

story_ids_json() {
  load_backlog | cut -f1 | jq -R -s -c 'split("\n") | map(select(length > 0))'
}

validate_plan() {
  local activities="$1" ids errors
  ids="$(story_ids_json)"
  errors="$(activities_validate "$activities" "$ids")"
  if [ -n "$errors" ]; then
    while IFS= read -r line; do fail "activities.json: $line"; done <<< "$errors"
  fi
  if activity_cycle "$activities" >/dev/null; then
    fail "activities.json: dependency cycle: $(activity_cycle "$activities")"
  fi
  if [ -z "$errors" ] && ! activity_cycle "$activities" >/dev/null; then
    ok "activities.json valid ($(jq 'length' <<< "$activities") activities)"
  fi
  [ -z "$errors" ] && ! activity_cycle "$activities" >/dev/null
}

resolve_story() {
  local ref="$1" stories id status
  stories="$(load_backlog)" || return 1
  if [ -n "$ref" ]; then
    id="$ref"
  else
    id="$(printf '%s\n' "$stories" | awk -F'\t' '$2 == "active" { print $1; exit }')"
    if [ -z "$id" ]; then
      fail "no active story; set one story to \"- status: active\""
      return 1
    fi
  fi
  if ! printf '%s\n' "$stories" | cut -f1 | grep -qx "$id"; then
    fail "story $id not found in BACKLOG.md"
    return 1
  fi
  STORY_ID="$id"
  STORY_STATUS="$(printf '%s\n' "$stories" | awk -F'\t' -v id="$id" '$1 == id { print $2; exit }')"
  return 0
}

append_history() {
  mkdir -p progress
  [ -f progress/history.md ] || printf '# Session History\n\n---\n' > progress/history.md
  printf '\n%s\n' "$1" >> progress/history.md
}

# ─── Gate execution ────────────────────────────────────────────────────────
run_gate() {
  local label="$1" command="$2" output status
  if [ -z "$command" ]; then
    skip "$label: not configured"
    return 0
  fi
  output="$(mktemp)"
  # shellcheck disable=SC2086
  eval "$command" > "$output" 2>&1
  status=$?
  if [ "$status" -eq 0 ]; then
    ok "$label"
    rm -f "$output"
    return 0
  fi
  fail "$label"
  tail -n 120 "$output"
  rm -f "$output"
  return 1
}

run_changed_gates() {
  local mode="$1" files changed_code=0 file
  files="$(changed_files)"
  if [ -z "$files" ]; then
    skip "format/lint: no changed files"
    return 0
  fi
  while IFS= read -r file; do
    case " $CODE_ROOTS " in
      *" ${file%%/*}/ "*) changed_code=1 ;;
    esac
  done <<< "$files"

  if [ "$changed_code" -eq 1 ] || [ "$mode" = "all" ]; then
    run_gate "format" "$GATE_FORMAT"
    run_gate "lint" "$GATE_LINT"
  else
    skip "format/lint: no code files changed"
  fi
}

run_type_gate() {
  local mode="$1" files file
  if [ "$mode" = "skip" ]; then skip "type: skipped"; return 0; fi
  if [ "$mode" = "all" ]; then run_gate "type" "$GATE_TYPE"; return 0; fi
  files="$(changed_files)"
  if [ -z "$files" ]; then skip "type: no changed files"; return 0; fi
  while IFS= read -r file; do
    case "$file" in
      src/main/java/* | src/test/java/*) run_gate "type (affected)" "$GATE_TYPE"; return 0 ;;
    esac
  done <<< "$files"
  skip "type: no java sources affected"
}

# Map changed files to test classes; prints the gradle --tests flags.
targeted_test_command() {
  local files="$1" file rel candidate class flags="" found=0
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    case "$file" in
      src/test/java/*.java)
        class="$(printf '%s' "$file" | sed -e 's#^src/test/java/##' -e 's#\.java$##' -e 's#/#.#g')"
        flags+=" --tests $class"
        found=1
        ;;
      src/main/java/*.java)
        rel="$(printf '%s' "$file" | sed -e 's#^src/main/java/##' -e 's#\.java$##')"
        candidate="src/test/java/${rel}Test.java"
        if [ -f "$candidate" ]; then
          class="$(printf '%s' "$candidate" | sed -e 's#^src/test/java/##' -e 's#\.java$##' -e 's#/#.#g')"
          flags+=" --tests $class"
          found=1
        fi
        ;;
    esac
  done <<< "$files"
  if [ "$found" -eq 0 ]; then
    return 1
  fi
  printf '%s' "$flags"
}

run_test_gate() {
  local mode="$1" files flags
  case "$mode" in
    skip) skip "test: skipped"; return 0 ;;
    all) run_gate "test" "$GATE_TEST_FULL"; return 0 ;;
  esac
  files="$(changed_files)"
  if [ -z "$files" ]; then
    warn "test: no changed files; using fallback"
    run_gate "test (fallback)" "$GATE_TEST_FULL"
    return 0
  fi
  # Migrations and build config affect everything.
  if printf '%s\n' "$files" | grep -qE '^(src/main/resources/|build\.gradle|settings\.gradle|gradle/)'; then
    warn "test: build or migration change; running the full suite"
    run_gate "test (full)" "$GATE_TEST_FULL"
    return 0
  fi
  flags="$(targeted_test_command "$files")" || {
    warn "test: no sibling spec matched; using fallback"
    run_gate "test (fallback)" "$GATE_TEST_FULL"
    return 0
  }
  # shellcheck disable=SC2086
  run_gate "test (targeted)" "./gradlew test $flags --configuration-cache"
}

# ─── Structure and project rules ───────────────────────────────────────────
baseline_contains() {
  local baseline="$1" file="$2"
  [ -f "$baseline" ] && grep -Fqx "$file" "$baseline"
}

check_domain_framework_imports() {
  local files violations=0 file
  files="$(find src/main/java -type d -name domain 2>/dev/null)"
  while IFS= read -r dir; do
    [ -n "$dir" ] || continue
    while IFS= read -r file; do
      case "$file" in
        */common/money/*) continue ;;
      esac
      if grep -qE '^import (org\.springframework|jakarta\.persistence)' "$file" 2>/dev/null; then
        fail "structure: $file imports a framework inside domain/"
        violations=$((violations + 1))
      fi
    done < <(find "$dir" -name '*.java' 2>/dev/null)
  done <<< "$files"
  [ "$violations" -eq 0 ] && ok "structure: domain/ has no Spring/JPA imports"
  return 0
}

check_bigdecimal_imports() {
  local file violations=0 dir
  while IFS= read -r dir; do
    [ -n "$dir" ] || continue
    while IFS= read -r file; do
      [ -n "$file" ] || continue
      case "$file" in
        */common/money/*) continue ;;
      esac
      if baseline_contains "$BIGDECIMAL_BASELINE" "$file"; then continue; fi
      fail "structure: $file imports java.math.BigDecimal outside common/money/ (see $BIGDECIMAL_BASELINE)"
      violations=$((violations + 1))
    done < <(grep -rl '^import java.math.BigDecimal' "$dir" 2>/dev/null || true)
  done < <(find src/main/java -type d -name domain 2>/dev/null)
  [ "$violations" -eq 0 ] && ok "structure: no new BigDecimal imports in domain/"
  return 0
}

check_test_headers() {
  local file violations=0
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    if baseline_contains "$TEST_HEADER_BASELINE" "$file"; then continue; fi
    if ! grep -qE '(Tests|Unit tests|Test) for \{@' "$file" 2>/dev/null; then
      fail "structure: $file is missing its Javadoc test header (see docs/testing.md section 3)"
      violations=$((violations + 1))
    fi
    if [ "$(grep -cE '(Tests|Unit tests|Test) for \{@' "$file" 2>/dev/null || true)" -gt 1 ]; then
      fail "structure: $file has duplicate Javadoc test headers"
      violations=$((violations + 1))
    fi
  done < <(find src/test/java -name '*Test.java' 2>/dev/null)
  [ "$violations" -eq 0 ] && ok "structure: test headers consistent"
  return 0
}

run_structure() {
  local dir failed=0
  for dir in "${REQUIRED_DIRS[@]}"; do
    if [ ! -d "$dir" ]; then
      fail "structure: missing required directory $dir"
      failed=1
    fi
  done
  [ "$failed" -eq 0 ] && ok "structure: required directories present"
  check_domain_framework_imports
  check_bigdecimal_imports
  check_test_headers
}

run_docs_gate() {
  local entry path min words failed=0
  for entry in "${DOCS[@]}"; do
    path="${entry%%:*}"
    min="${entry##*:}"
    if [ ! -f "$path" ]; then
      fail "docs: missing $path"
      failed=1
      continue
    fi
    words="$(wc -w < "$path" | tr -d ' ')"
    if [ "$words" -lt "$min" ]; then
      fail "docs: $path looks like a placeholder ($words words, minimum $min)"
      failed=1
    fi
  done
  [ "$failed" -eq 0 ] && ok "docs (${#DOCS[@]} files)"
  return 0
}

# ─── Change detection ──────────────────────────────────────────────────────
CHANGED_CACHE=""
changed_files() {
  if [ -n "$CHANGED_CACHE" ]; then printf '%s\n' "$CHANGED_CACHE"; return; fi
  CHANGED_CACHE="$(
    {
      git diff --name-only HEAD 2>/dev/null
      git diff --cached --name-only 2>/dev/null
      git ls-files --others --exclude-standard 2>/dev/null
    } | sed '/^$/d' | sort -u
  )"
  printf '%s\n' "$CHANGED_CACHE"
}

is_state_path() {
  local file="$1" prefix
  while IFS= read -r prefix; do
    [ -n "$prefix" ] || continue
    case "$file" in
      "$prefix"*|"$prefix") return 0 ;;
    esac
    case "$file" in
      "$prefix"/*) return 0 ;;
    esac
  done <<< "$STATE_PATHS"
  return 1
}

run_touches_check() {
  local allowed="$1" label="$2" files offenders=""
  files="$(changed_files)"
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    is_state_path "$file" && continue
    path_matches_touches "$file" "$allowed" || offenders+="$file"$'\n'
  done <<< "$files"
  if [ -n "$offenders" ]; then
    fail "touches: $label changed files outside the batch scope:"
    printf '  %s\n' $offenders
  else
    ok "touches ($label stayed inside the declared prefixes)"
  fi
}

# ─── Planning gates ────────────────────────────────────────────────────────
planning_structure_gate() {
  local dir failed=0
  for dir in "${PLANNING_DIRS[@]}"; do
    if [ ! -d "$dir" ]; then
      fail "planning structure: missing $dir"
      failed=1
    fi
  done
  [ "$failed" -eq 0 ] && ok "planning structure"
}

planning_docs_gate() {
  local entry path min words failed=0
  for entry in "${PLANNING_DOCS[@]}"; do
    path="${entry%%:*}"
    min="${entry##*:}"
    if [ ! -f "$path" ]; then
      fail "planning docs: missing $path"
      failed=1
      continue
    fi
    if grep -q '{{[A-Z_]*}}' "$path"; then
      fail "planning docs: $path still contains a template placeholder"
      failed=1
      continue
    fi
    words="$(wc -w < "$path" | tr -d ' ')"
    if [ "$words" -lt "$min" ]; then
      fail "planning docs: $path looks like a placeholder ($words words, minimum $min)"
      failed=1
    fi
  done
  [ "$failed" -eq 0 ] && ok "planning docs (${#PLANNING_DOCS[@]} files)"
}

puml_gate() {
  local files count=0 failed=0 file start end
  files="$(find docs/planning -name '*.puml' 2>/dev/null)"
  if [ -z "$files" ]; then
    fail "puml: no diagrams under docs/planning (C4 and sequences are required)"
    return 1
  fi
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    count=$((count + 1))
    start="$(grep -c '@startuml' "$file" || true)"
    end="$(grep -c '@enduml' "$file" || true)"
    if [ "${start:-0}" -eq 0 ] || [ "$start" != "$end" ]; then
      fail "puml: $file has unbalanced @startuml/@enduml ($start/$end)"
      failed=1
    fi
    if grep -qE '@startuml[[:space:]]*$' "$file" && grep -qE '^[[:space:]]*@enduml' "$file" && [ "$(grep -vcE '^[[:space:]]*$|@startuml|@enduml' "$file")" -eq 0 ]; then
      fail "puml: $file is empty"
      failed=1
    fi
  done <<< "$files"
  [ "$failed" -eq 0 ] && ok "puml ($count diagrams)"
}

docsgen_config_gate() {
  if [ -z "$GATE_DOCSGEN" ]; then
    fail "docsgen: no documentation generator configured; set GATE_DOCSGEN before leaving PLANNING"
    return 1
  fi
  ok "docsgen: generator configured (Dokka)"
}

self_test_gate() {
  if [ ! -f scripts/harness-lib.spec.sh ]; then
    warn "harness self-test: scripts/harness-lib.spec.sh missing"
    return 1
  fi
  run_gate "harness self-test" "bash scripts/harness-lib.spec.sh"
}

run_planning_gates() {
  info "stage=planning — foundation only; code, tests and gates are locked."
  planning_structure_gate
  backlog_gate
  planning_docs_gate
  puml_gate
  docsgen_config_gate
  self_test_gate
}

# ─── Development gates ─────────────────────────────────────────────────────
load_mode() {
  local pairs
  pairs="$(mode_for_step "$1")"
  MODE_STEP=""; MODE_FORMAT=""; MODE_LINT=""; MODE_TYPE=""; MODE_BUILD=""; MODE_TEST=""
  MODE_CONTRACT=""; MODE_STRUCTURE=""; MODE_DOCS=""; MODE_DOCSGEN=""; MODE_TOUCHES=""
  local IFS=','
  for pair in $pairs; do
    case "${pair%%=*}" in
      step) MODE_STEP="${pair#*=}" ;;
      format) MODE_FORMAT="${pair#*=}" ;;
      lint) MODE_LINT="${pair#*=}" ;;
      type) MODE_TYPE="${pair#*=}" ;;
      build) MODE_BUILD="${pair#*=}" ;;
      test) MODE_TEST="${pair#*=}" ;;
      contract) MODE_CONTRACT="${pair#*=}" ;;
      structure) MODE_STRUCTURE="${pair#*=}" ;;
      docs) MODE_DOCS="${pair#*=}" ;;
      docsgen) MODE_DOCSGEN="${pair#*=}" ;;
      touches) MODE_TOUCHES="${pair#*=}" ;;
    esac
  done
}

run_dev_gates() {
  local step="$1"
  load_mode "$step"

  self_test_gate

  if [ "$MODE_FORMAT" = "all" ] || [ "$MODE_LINT" = "all" ]; then
    run_gate "format" "$GATE_FORMAT"
    run_gate "lint" "$GATE_LINT"
  else
    run_changed_gates "$MODE_FORMAT"
  fi

  run_type_gate "$MODE_TYPE"

  if [ "$MODE_STRUCTURE" != "skip" ]; then run_structure; fi
  if [ "$MODE_DOCS" != "skip" ]; then run_docs_gate; fi

  run_test_gate "$MODE_TEST"

  if [ "$MODE_BUILD" != "skip" ]; then run_gate "build" "$GATE_BUILD"; fi
  if [ "$MODE_CONTRACT" != "skip" ] && [ -n "$GATE_CONTRACT" ]; then run_gate "contract" "$GATE_CONTRACT"; fi
  if [ "$MODE_DOCSGEN" = "yes" ]; then run_gate "docsgen" "$GATE_DOCSGEN"; fi
}

# ─── Claims ────────────────────────────────────────────────────────────────
clear_claims() {
  [ -d "$CLAIMS_DIR" ] || return 0
  find "$CLAIMS_DIR" -name '*.json' -delete 2>/dev/null || true
}

release_claim() {
  rm -f "$CLAIMS_DIR/$1.json"
}

write_claim() {
  local activity="$1" batch_json="$2" id touches
  mkdir -p "$CLAIMS_DIR"
  jq -n --arg id "$activity" --argjson batch "$batch_json" \
    --argjson touches "$(jq -c --arg id "$activity" '.[] | select(.id == $id) | .touches' <<< "$ACTIVITIES")" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{activityId: $id, batch: $batch, batchSize: ($batch | length), touches: $touches, at: $at}' \
    > "$CLAIMS_DIR/$activity.json"
}

read_claims() {
  [ -d "$CLAIMS_DIR" ] || { echo '[]'; return; }
  local out="[]" file
  for file in "$CLAIMS_DIR"/*.json; do
    [ -f "$file" ] || continue
    out="$(jq -c --slurpfile claim "$file" '. + $claim' <<< "$out")"
  done
  printf '%s\n' "$out"
}

# ─── Commands ──────────────────────────────────────────────────────────────
command_stage() {
  echo "stage: $STAGE"
  if [ -f BACKLOG.md ]; then
    local stories counts
    stories="$(backlog_stories BACKLOG.md)"
    counts="$(printf '%s\n' "$stories" | awk -F'\t' '{ c[$2]++ } END { for (k in c) printf "%s=%d ", k, c[k] }')"
    printf 'stories: %s (%s)\n' "$(printf '%s\n' "$stories" | grep -c '^US-' || true)" "${counts:-none}"
    printf 'active story: %s\n' "$(printf '%s\n' "$stories" | awk -F'\t' '$2 == "active" { print $1 " — " $3; exit }')"
  fi
  if [ "$STAGE" = "development" ]; then
    ACTIVITIES="$(load_activities)"
    if ( resolve_story "" >/dev/null 2>&1 ); then
      local schedule
      schedule="$(plan_batches "$ACTIVITIES" "$STORY_ID")"
      printf 'next batch: %s\n' "$(jq -r '.batches[0] // [] | join(", ")' <<< "$schedule")"
      local blocked
      blocked="$(jq -r '[.blocked[].id] | join(", ")' <<< "$schedule")"
      [ -n "$blocked" ] && printf 'blocked: %s\n' "$blocked"
    fi
    printf 'claims: %s\n' "$(read_claims | jq -r '[.[].activityId] | join(", ")')"
  fi
}

command_schedule() {
  [ "$STAGE" = "development" ] || blocked "--schedule is blocked: stage=$STAGE. Only PLANNING gates run until --start-dev."
  resolve_story "$VALUE_SCHEDULE" || exit 1
  if [ "$STORY_STATUS" != "active" ]; then
    fail "story $STORY_ID is $STORY_STATUS; only an active story is scheduled"
    exit 1
  fi
  ACTIVITIES="$(load_activities)"
  validate_plan "$ACTIVITIES" || exit 1
  local payload
  payload="$(plan_batches "$ACTIVITIES" "$STORY_ID")"
  clear_claims
  mkdir -p "$HARNESS_DIR"
  jq -n --arg story "$STORY_ID" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson plan "$payload" \
    '{storyId: $story, generatedAt: $at, batches: $plan.batches, blocked: $plan.blocked}' \
    > "$SCHEDULE_PATH"

  local count
  count="$(jq '.batches | length' <<< "$payload")"
  if [ "$count" -eq 0 ]; then info "no pending batches: the story is complete"; fi
  local b
  for ((b = 0; b < count; b++)); do
    local ids size label
    ids="$(jq -r --argjson i "$b" '.batches[$i] | join(" | ")' <<< "$payload")"
    size="$(jq --argjson i "$b" '.batches[$i] | length' <<< "$payload")"
    label="serial  "; [ "$size" -gt 1 ] && label="parallel"
    printf 'batch %d  %s  %s\n' "$((b + 1))" "$label" "$ids"
  done
  jq -r '.blocked[] | "\(.id) is blocked; missing: \(.missing | join(", "))"' <<< "$payload" | while read -r line; do warn "$line"; done
  local first
  first="$(jq '.batches[0] // [] | length' <<< "$payload")"
  if [ "$first" -gt 1 ]; then
    info "batch 1 has $first independent activities: launch $first task-executor subagents in ONE message."
  fi
  [ "$EXIT" -eq 0 ] || exit 1
}

command_claim() {
  [ "$STAGE" = "development" ] || blocked "--claim is blocked: stage=$STAGE."
  if [ -z "$VALUE_CLAIM" ]; then fail "--claim requires an activity id (example: --claim ACT-01)"; exit 1; fi
  resolve_story "" || exit 1
  ACTIVITIES="$(load_activities)"
  validate_plan "$ACTIVITIES" || exit 1
  local activity
  activity="$(jq -c --arg id "$VALUE_CLAIM" '.[] | select(.id == $id)' <<< "$ACTIVITIES")"
  if [ -z "$activity" ]; then fail "activity $VALUE_CLAIM not found"; exit 1; fi
  local activity_story
  activity_story="$(jq -r '.storyId' <<< "$activity")"
  if [ "$activity_story" != "$STORY_ID" ]; then
    fail "activity $VALUE_CLAIM belongs to $activity_story, not the active story $STORY_ID"
    exit 1
  fi
  local schedule batch_json errors
  schedule="$(plan_batches "$ACTIVITIES" "$STORY_ID")"
  batch_json="$(jq -c --arg id "$VALUE_CLAIM" '[.batches[] | select(any(.[]; . == $id))][0] // []' <<< "$schedule")"
  errors="$(claim_errors "$ACTIVITIES" "$VALUE_CLAIM" "$schedule")"
  if [ -n "$errors" ]; then
    while IFS= read -r line; do fail "$line"; done <<< "$errors"
    exit 1
  fi
  write_claim "$VALUE_CLAIM" "$batch_json"
  local batch_ids claimed total
  batch_ids="$(jq -r 'join(", ")' <<< "$batch_json")"
  total="$(jq 'length' <<< "$batch_json")"
  claimed="$(read_claims | jq --argjson batch "$batch_json" '[.[] | select(.batch == $batch)] | length')"
  ok "claimed $VALUE_CLAIM — batch $batch_ids ($claimed/$total claimed)"
  if [ "$claimed" -lt "$total" ]; then
    info "batch incomplete: launch the remaining $((total - claimed)) task-executor subagent(s) before editing; the plugin blocks edits until the whole batch is claimed."
  fi
}

command_activity() {
  [ "$STAGE" = "development" ] || blocked "--activity is blocked: stage=$STAGE."
  if [ -z "$VALUE_ACTIVITY" ]; then fail "--activity requires an activity id (example: --activity ACT-01)"; exit 1; fi
  resolve_story "" || exit 1
  ACTIVITIES="$(load_activities)"
  validate_plan "$ACTIVITIES" || exit 1
  local activity
  activity="$(jq -c --arg id "$VALUE_ACTIVITY" '.[] | select(.id == $id)' <<< "$ACTIVITIES")"
  if [ -z "$activity" ]; then fail "activity $VALUE_ACTIVITY not found"; exit 1; fi
  local activity_story
  activity_story="$(jq -r '.storyId' <<< "$activity")"
  if [ "$activity_story" != "$STORY_ID" ]; then
    fail "$VALUE_ACTIVITY belongs to $activity_story, not the active story $STORY_ID"
    exit 1
  fi

  local claim batch_json batch_ids allowed
  claim="$(read_claims | jq -c --arg id "$VALUE_ACTIVITY" '[.[] | select(.activityId == $id)][0] // empty')"
  if [ -z "$claim" ]; then
    warn "$VALUE_ACTIVITY was not claimed with --claim; the plugin cannot verify the batch"
    batch_json="$(jq -c --arg id "$VALUE_ACTIVITY" -n '[$id]')"
  else
    batch_json="$(jq -c '.batch' <<< "$claim")"
  fi
  batch_ids="$(jq -r 'join(", ")' <<< "$batch_json")"
  allowed="$(jq -r --argjson batch "$batch_json" '[.[] | select(.id as $id | $batch | index($id)) | .touches[]] | join("\n")' <<< "$ACTIVITIES")"

  info "activity $VALUE_ACTIVITY — $(jq -r '.name' <<< "$activity") (batch $batch_ids)"
  if [ "$FLAG_EXPLAIN" -eq 1 ]; then
    echo "checks: $(mode_for_step activity)"
    exit 0
  fi
  run_dev_gates activity
  run_touches_check "$allowed" "$VALUE_ACTIVITY (batch $batch_ids)"
  if [ "$EXIT" -eq 0 ]; then
    release_claim "$VALUE_ACTIVITY"
    ok "activity $VALUE_ACTIVITY is green; mark its tasks and the activity done"
    info "verify the remaining batch members, then run --schedule again"
  fi
  exit "$EXIT"
}

command_story() {
  [ "$STAGE" = "development" ] || blocked "--story is blocked: stage=$STAGE."
  if [ -z "$VALUE_STORY" ]; then fail "--story requires a story id (example: --story US-001)"; exit 1; fi
  resolve_story "$VALUE_STORY" || exit 1
  ACTIVITIES="$(load_activities)"
  validate_plan "$ACTIVITIES" || exit 1

  if [ "$STORY_STATUS" != "awaiting-approval" ] && [ "$STORY_STATUS" != "active" ]; then
    fail "story $STORY_ID is $STORY_STATUS; it cannot be closed"
    exit 1
  fi
  local scoped_count pending
  scoped_count="$(jq --arg s "$STORY_ID" '[.[] | select(.storyId == $s)] | length' <<< "$ACTIVITIES")"
  if [ "$scoped_count" -eq 0 ]; then fail "story $STORY_ID has no activities"; exit 1; fi
  pending="$(jq -r --arg s "$STORY_ID" '[.[] | select(.storyId == $s) | select(.status != "done") | "\(.id) (\(.status))"] | join(", ")' <<< "$ACTIVITIES")"
  if [ -n "$pending" ]; then
    fail "story $STORY_ID still has open activities: $pending"
    exit 1
  fi

  info "story $STORY_ID — $(printf '%s\n' "$(load_backlog)" | awk -F'\t' -v id="$STORY_ID" '$1 == id { print $3 }')"
  if [ "$FLAG_EXPLAIN" -eq 1 ]; then
    echo "checks: $(mode_for_step story)"
    exit 0
  fi
  run_dev_gates story

  [ "$EXIT" -eq 0 ] || exit 1

  local approval
  approval="$(jq -r --arg id "$STORY_ID" '.stories[$id].by // empty' "$APPROVALS_PATH" 2>/dev/null || true)"
  if [ -z "$approval" ]; then
    printf "${YELLOW}[WAITING]${NC} gates are green. User approval is required: present the evidence, ask the user, then run \`--approve-story %s --by <name>\`.\n" "$STORY_ID"
    exit 3
  fi
  mkdir -p "$HARNESS_DIR"
  jq -n --arg id "$STORY_ID" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{storyId: $id, at: $at}' > "$LAST_STORY_PATH"
  ok "story $STORY_ID is green and approved by $approval; mark it done in BACKLOG.md"
  exit 0
}

command_approve_story() {
  [ "$STAGE" = "development" ] || blocked "--approve-story is blocked: stage=$STAGE."
  if [ -z "$VALUE_APPROVE" ]; then fail "--approve-story requires a story id (example: --approve-story US-001)"; exit 1; fi
  if [ -z "$VALUE_BY" ]; then fail "--approve-story requires --by <name> (record who approved)"; exit 1; fi
  resolve_story "$VALUE_APPROVE" || exit 1
  if [ "$STORY_STATUS" != "awaiting-approval" ]; then
    fail "story $STORY_ID is $STORY_STATUS; set \"- status: awaiting-approval\" in BACKLOG.md after the agent presents the evidence, then ask the user."
    exit 1
  fi
  mkdir -p "$HARNESS_DIR"
  [ -f "$APPROVALS_PATH" ] || echo '{"stories":{}}' > "$APPROVALS_PATH"
  local updated
  updated="$(jq --arg id "$STORY_ID" --arg by "$VALUE_BY" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '.stories[$id] = {by: $by, at: $at}' "$APPROVALS_PATH")"
  printf '%s\n' "$updated" > "$APPROVALS_PATH"
  append_history "## $STORY_ID — approved

- approved by: $VALUE_BY at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  ok "recorded user approval for $STORY_ID (by $VALUE_BY)"
  info "run \`--story $STORY_ID\` to confirm the full gate before marking it done."
}

command_start_dev() {
  if [ "$STAGE" = "development" ]; then
    fail "already in development; the transition is one-way and cannot repeat"
    exit 1
  fi
  if [ "$FLAG_APPROVED" -ne 1 ]; then
    fail "--start-dev requires --user-approved. Ask the user first: development locks out PLANNING, and implementation/tests become the focus."
    exit 1
  fi
  run_planning_gates
  if [ "$EXIT" -ne 0 ]; then
    fail "planning gates must be green before entering development"
    exit 1
  fi
  local now by
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  by="${VALUE_BY:-user}"
  save_state development "$now" "$by"
  append_history "## PLANNING -> DEVELOPMENT

- at: $now
- approved by: $by
- planning is closed: it cannot be re-entered."
  ok "stage=development. Planning artifacts stay editable, but the stage does not."
  info "next: pick a story, set it to \`status: active\`, then run --schedule"
}

# ─── Main ──────────────────────────────────────────────────────────────────
load_stage

if [ "$FLAG_STAGE" -eq 1 ]; then
  command_stage
  exit "$EXIT"
fi

if [ "$FLAG_START_DEV" -eq 1 ]; then
  command_start_dev
  exit "$EXIT"
fi

if [ "$STAGE" = "planning" ]; then
  if [ "$HAS_SCHEDULE" -eq 1 ] || [ -n "$VALUE_CLAIM" ] || [ -n "$VALUE_ACTIVITY" ] || [ -n "$VALUE_STORY" ] || [ -n "$VALUE_APPROVE" ] || [ "$FLAG_FAST" -eq 1 ] || [ "$FLAG_CHANGED" -eq 1 ]; then
    blocked "development commands are not available in stage=planning. Finish the foundation, ask the user, then run --start-dev --user-approved."
  fi
  if [ "$FLAG_EXPLAIN" -eq 1 ]; then
    echo "stage=planning"
    echo "checks: planning-structure, backlog, planning-docs, puml, docsgen-config, harness self-test"
    exit 0
  fi
  run_planning_gates
  if [ "$EXIT" -eq 0 ]; then
    info "planning is not the end state: ask the user for approval, then run \`--start-dev --user-approved --by <name>\`."
  fi
  exit "$EXIT"
fi

# stage === development
if [ "$FLAG_PLANNING" -eq 1 ]; then
  blocked "development cannot return to planning. Edit docs/planning/** in place if a decision changes; the stage stays development."
fi

if [ "$HAS_SCHEDULE" -eq 1 ]; then command_schedule; exit "$EXIT"; fi
if [ -n "$VALUE_CLAIM" ]; then command_claim; exit "$EXIT"; fi
if [ -n "$VALUE_APPROVE" ]; then command_approve_story; exit "$EXIT"; fi
if [ -n "$VALUE_ACTIVITY" ]; then command_activity; exit "$EXIT"; fi
if [ -n "$VALUE_STORY" ]; then command_story; exit "$EXIT"; fi

if [ "$FLAG_FAST" -eq 1 ]; then STEP="fast"; else STEP="iteration"; fi
if [ "$FLAG_EXPLAIN" -eq 1 ]; then
  echo "stage=development, step=$STEP"
  echo "checks: $(mode_for_step "$STEP")"
  exit 0
fi
info "stage=development, step=$STEP"
run_dev_gates "$STEP"
if [ "$EXIT" -eq 0 ]; then
  ok "green. Iterate with --fast; close an activity with --activity ACT-x."
else
  fail "red. Fix the code or the gate before advancing."
fi
exit "$EXIT"
