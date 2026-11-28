#!/usr/bin/env bash
# harness-lib.sh — pure decision logic for the two-stage harness.
#
# Sourced by scripts/harness.sh and scripts/harness-lib.spec.sh.
# No side effects, no cd, no writes: every function takes input and prints
# output so it can be tested in isolation.

# Normalize a repo-relative path: backslashes to slashes, strip a leading "./".
norm_path() {
  printf '%s' "${1//\\//}" | sed -e 's#^\./##'
}

# Turn a `touches` pattern into a path prefix ("src/a/**" -> "src/a").
split_pattern() {
  printf '%s' "$1" \
    | sed -e 's#\\#/#g' -e 's#/*$##' -e 's#/\*\*$##' -e 's#\**$##' -e 's#/*$##'
}

# touches_overlap PATTERNS_A PATTERNS_B (newline separated) -> exit 0 when they overlap.
touches_overlap() {
  local a b pa pb
  while IFS= read -r pa; do
    [ -n "$pa" ] || continue
    a="$(split_pattern "$pa")"
    if [ -z "$a" ]; then return 0; fi
    while IFS= read -r pb; do
      [ -n "$pb" ] || continue
      b="$(split_pattern "$pb")"
      if [ -z "$b" ]; then return 0; fi
      if [ "$a" = "$b" ] || [ "${a#"$b"/}" != "$a" ] || [ "${b#"$a"/}" != "$b" ]; then
        return 0
      fi
    done <<< "$2"
  done <<< "$1"
  return 1
}

# path_matches_touches FILE PATTERNS (newline separated) -> exit 0 when inside.
path_matches_touches() {
  local file prefix pattern
  file="$(norm_path "$1")"
  [ -n "$2" ] || return 0
  while IFS= read -r pattern; do
    [ -n "$pattern" ] || continue
    prefix="$(split_pattern "$pattern")"
    if [ -z "$prefix" ]; then return 0; fi
    if [ "$file" = "$prefix" ] || [ "${file#"$prefix"/}" != "$file" ]; then
      return 0
    fi
  done <<< "$2"
  return 1
}

# backlog_stories FILE -> one line per story: id<TAB>status<TAB>title
backlog_stories() {
  awk '
    /^[[:space:]]*```/ { fence = !fence; next }
    fence { next }
    /^##[[:space:]]+US-[0-9]+/ {
      line = $0
      sub(/^##[[:space:]]+/, "", line)
      split(line, parts, /[[:space:]]+/)
      id = parts[1]
      title = line
      sub(/^US-[0-9]+[[:space:]]*/, "", title)
      sub(/^[^[:alnum:]]+[[:space:]]*/, "", title)
      order[++count] = id
      ids[id] = id
      status[id] = ""
      titles[id] = title
      current = id
      next
    }
    /^##[[:space:]]+/ { current = ""; next }
    /^[[:space:]]*[-*][[:space:]]+status:[[:space:]]*/ {
      if (current == "" && count > 0) current = order[count]
      if (current == "") next
      value = $0
      sub(/^[^:]*:[[:space:]]*/, "", value)
      sub(/[[:space:]]+$/, "", value)
      if (status[current] == "") status[current] = value
      next
    }
    END {
      for (i = 1; i <= count; i++) {
        id = order[i]
        printf "%s\t%s\t%s\n", id, status[id], titles[id]
      }
    }
  ' "$1"
}

# backlog_errors FILE -> one line per problem.
backlog_errors() {
  local id status title valid active awaiting seen=""
  valid="pending active awaiting-approval done dropped"
  active=0
  awaiting=0
  while IFS=$'\t' read -r id status title; do
    [ -n "$id" ] || continue
    if printf '%s\n' "$seen" | grep -qx "$id"; then
      echo "$id: duplicate story id"
      continue
    fi
    seen="${seen}${id}"$'\n'
    if [ -z "$status" ]; then
      echo "$id: missing \"- status:\" line"
      continue
    fi
    case " $valid " in
      *" $status "*) ;;
      *) echo "$id: invalid status \"$status\" (expected pending, active, awaiting-approval, done, dropped)" ;;
    esac
    [ "$status" = "active" ] && active=$((active + 1))
    [ "$status" = "awaiting-approval" ] && awaiting=$((awaiting + 1))
  done < <(backlog_stories "$1")

  if [ "$active" -gt 1 ]; then
    echo "$active active stories (max 1)"
  fi
  if [ "$awaiting" -gt 1 ]; then
    echo "$awaiting stories await approval (max 1)"
  fi
}

# activities_validate JSON STORY_IDS_JSON -> one line per error.
activities_validate() {
  jq -r --argjson stories "$2" '
    def statuses: ["pending", "in_progress", "done", "blocked"];
    . as $acts
    | [
        ($acts | group_by(.id)[] | select(length > 1) | "activity \(.[0].id): duplicate id"),
        ($acts[] as $a
          | (["id", "storyId", "name", "status", "tasks"] | map(select(. as $f | ($a | has($f) | not))) | join(", ")) as $missing
          | (if $missing != "" then "activity \($a.id // "?"): missing required field \"\($missing)\"" else empty end),
            (if ($stories | index($a.storyId)) == null then "activity \($a.id): storyId \"\($a.storyId)\" does not exist in BACKLOG.md" else empty end),
            (if (statuses | index($a.status)) == null then "activity \($a.id): invalid status \"\($a.status)\"" else empty end),
            (if (($a.tasks // []) | length) == 0 then "activity \($a.id): needs at least one task" else empty end),
            (if (($a.touches // []) | length) == 0 then "activity \($a.id): \"touches\" is required (paths this activity may write)" else empty end),
            (if ($a | has("dependsOn")) and (($a.dependsOn | type) != "array") then "activity \($a.id): \"dependsOn\" must be an array" else empty end),
            ($a.tasks // [] | group_by(.id)[] | select(length > 1) | "task \($a.id)/\(.[0].id): duplicate id"),
            (($a.tasks // [])[] as $t
              | (if (["id", "description", "status"] | map(select(. as $f | ($t | has($f) | not))) | length) > 0
                 then "task \($a.id)/\($t.id // "?"): missing field \"id\", \"description\" or \"status\""
                 else empty end),
                (if (statuses | index($t.status)) == null then "task \($a.id)/\($t.id): invalid status \"\($t.status)\"" else empty end)),
            (($a.dependsOn // [])[] as $dep
              | ([$acts[] | select(.id == $dep)] | first) as $target
              | if $target == null then "activity \($a.id): dependsOn \"\($dep)\" does not exist"
                elif $target.storyId != $a.storyId then "activity \($a.id): dependsOn \"\($dep)\" belongs to \($target.storyId), not \($a.storyId)"
                elif $dep == $a.id then "activity \($a.id): depends on itself"
                else empty end))
      ] | .[]
  ' <<< "$1"
}

# activity_cycle JSON -> prints "A -> B -> A" when a dependency cycle exists.
activity_cycle() {
  local json="$1"
  local -a ids=() deps=()
  local -A colors=()
  mapfile -t ids < <(jq -r '.[].id' <<< "$json")
  local id
  for id in "${ids[@]}"; do
    deps+=("$(jq -r --arg id "$id" '.[] | select(.id == $id) | (.dependsOn // []) | join(" ")' <<< "$json")")
  done

  local -a stack=()
  local -A index_of=()

  # Recursive DFS using global arrays.
  _cycle_visit() {
    local node="$1" dep i result
    if [ "${colors[$node]:-}" = "done" ]; then return 0; fi
    if [ "${colors[$node]:-}" = "visiting" ]; then
      local start="${index_of[$node]:-0}"
      local out=""
      for ((i = start; i < ${#stack[@]}; i++)); do out+="${stack[$i]} -> "; done
      echo "${out}${node}"
      return 1
    fi
    colors[$node]="visiting"
    index_of[$node]=${#stack[@]}
    stack+=("$node")
    for i in "${!ids[@]}"; do
      if [ "${ids[$i]}" = "$node" ]; then
        for dep in ${deps[$i]}; do
          if ! _cycle_visit "$dep"; then return 1; fi
        done
      fi
    done
    unset "stack[$(( ${#stack[@]} - 1 ))]"
    colors[$node]="done"
    return 0
  }

  for id in "${ids[@]}"; do
    if ! _cycle_visit "$id"; then return 0; fi
  done
  return 1
}

# plan_batches JSON STORY_ID -> JSON {"batches":[["ACT-1"],...],"blocked":[...]}
plan_batches() {
  local json="$1" story="$2"
  local -a ids=() statuses=() deps=() touches=()
  local -A done_map=()
  local id status dep t raw

  mapfile -t ids < <(jq -r --arg s "$story" '.[] | select(.storyId == $s) | .id' <<< "$json")
  local i
  for i in "${!ids[@]}"; do
    id="${ids[$i]}"
    status="$(jq -r --arg id "$id" '.[] | select(.id == $id) | .status' <<< "$json")"
    deps[$i]="$(jq -r --arg id "$id" '.[] | select(.id == $id) | (.dependsOn // []) | join(" ")' <<< "$json")"
    touches[$i]="$(jq -r --arg id "$id" '.[] | select(.id == $id) | (.touches // []) | join("\n")' <<< "$json")"
    statuses[$i]="$status"
    if [ "$status" = "done" ]; then done_map[$id]=1; fi
  done

  local -a remaining=()
  for i in "${!ids[@]}"; do
    case "${statuses[$i]}" in
      done | blocked) ;;
      *) remaining+=("${ids[$i]}") ;;
    esac
  done

  local -a batches_json=()
  local guard=0
  while [ "${#remaining[@]}" -gt 0 ] && [ "$guard" -lt $(( ${#ids[@]} + 1 )) ]; do
    guard=$((guard + 1))
    local -a batch=() ready=()
    local j k ready_ok other overlap
    for j in "${!remaining[@]}"; do
      ready_ok=1
      for dep in ${deps[$(_index_of "${remaining[$j]}" "${ids[@]}")]}; do
        if [ -z "${done_map[$dep]:-}" ]; then ready_ok=0; break; fi
      done
      if [ "$ready_ok" -eq 1 ]; then ready+=("${remaining[$j]}"); fi
    done
    [ "${#ready[@]}" -gt 0 ] || break

    for other in "${ready[@]}"; do
      overlap=0
      for j in "${batch[@]}"; do
        local ta tb
        ta="${touches[$(_index_of "$other" "${ids[@]}")]}"
        tb="${touches[$(_index_of "$j" "${ids[@]}")]}"
        if touches_overlap "$ta" "$tb"; then overlap=1; break; fi
      done
      [ "$overlap" -eq 1 ] || batch+=("$other")
    done

    local batch_ids=""
    for other in "${batch[@]}"; do
      batch_ids+="$other "
      done_map[$other]=1
      for k in "${!remaining[@]}"; do
        if [ "${remaining[$k]}" = "$other" ]; then unset 'remaining[k]'; fi
      done
    done
    remaining=("${remaining[@]}")
    batches_json+=("$(printf '%s\n' $batch_ids | jq -R -s -c 'split("\n") | map(select(length > 0))')")
  done

  local blocked="[]"
  if [ "${#remaining[@]}" -gt 0 ]; then
    blocked="$(
      {
        for id in "${remaining[@]}"; do
          local idx dep missing=()
          idx="$(_index_of "$id" "${ids[@]}")"
          for dep in ${deps[$idx]}; do
            [ -n "${done_map[$dep]:-}" ] || missing+=("$dep")
          done
          if [ "${#missing[@]}" -eq 0 ]; then
            jq -c -n --arg id "$id" '{id: $id, missing: []}'
          else
            printf '%s\n' "${missing[@]}" \
              | jq -R -s -c --arg id "$id" '{id: $id, missing: split("\n") | map(select(length > 0))}'
          fi
        done
      } | jq -s -c .
    )"
  fi

  if [ "${#batches_json[@]}" -eq 0 ]; then
    printf '{"batches":[],"blocked":%s}\n' "$blocked"
  else
    printf '{"batches":[%s],"blocked":%s}\n' "$(IFS=,; echo "${batches_json[*]}")" "$blocked"
  fi
}

# First index of a value inside an array (bash arrays cannot be searched natively).
_index_of() {
  local needle="$1" i
  shift
  local -a haystack=("$@")
  for i in "${!haystack[@]}"; do
    if [ "${haystack[$i]}" = "$needle" ]; then echo "$i"; return 0; fi
  done
  echo "-1"
  return 1
}

# claim_errors JSON ACTIVITY_ID SCHEDULE_JSON -> one line per blocking reason.
claim_errors() {
  local json="$1" activity_id="$2" schedule="$3"
  jq -r --arg id "$activity_id" --argjson schedule "$schedule" '
    . as $acts
    | ([$acts[] | select(.id == $id)] | first) as $a
    | if $a == null then "activity not found"
      else
        (if $a.status == "done" then "\($id) is already done" else empty end),
        (if $a.status == "blocked" then "\($id) is blocked" else empty end),
        (($a.dependsOn // [])[] as $dep
          | ([$acts[] | select(.id == $dep)] | first) as $t
          | if ($t == null) or ($t.status != "done") then "\($id) is not ready: waiting on \($dep)" else empty end),
        ([$schedule.batches[] | select(any(.[]; . == $id))] | first) as $batch
        | if $batch == null then "\($id) is not in the current batch" else empty end
      end
  ' <<< "$json"
}

# mode_for_step STEP -> prints "format=...,lint=...,..." describing the gate set.
mode_for_step() {
  case "$1" in
    story) echo "step=story,format=all,lint=all,type=all,build=production,test=all,contract=skip,structure=yes,docs=yes,docsgen=yes,touches=no" ;;
    activity) echo "step=activity,format=changed,lint=changed,type=affected,build=skip,test=targeted,contract=skip,structure=yes,docs=yes,docsgen=yes,touches=yes" ;;
    fast) echo "step=fast,format=changed,lint=changed,type=skip,build=skip,test=skip,contract=skip,structure=yes,docs=skip,docsgen=no,touches=no" ;;
    *) echo "step=iteration,format=changed,lint=changed,type=affected,build=skip,test=targeted,contract=skip,structure=yes,docs=yes,docsgen=no,touches=no" ;;
  esac
}
