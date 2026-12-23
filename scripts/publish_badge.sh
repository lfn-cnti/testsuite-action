#!/usr/bin/env bash
# Publishes the badge `cnti-testsuite evidence` wrote (cnti-badge.svg, and
# cnti-badge.json in shields.io endpoint format) to an orphan branch of the
# repository using the job's GITHUB_TOKEN. Only runs on the default branch so a
# pull request never overwrites the badge. Never fails the job.
# BADGE_DRY_RUN=1 copies the two files to the current directory instead of pushing.
# BADGE_NAME puts the badge in <BADGE_NAME>/ on the branch and keeps the rest of
# it, so several CNFs of one repository can share the branch.
set -uo pipefail

# Only a completed run has a verdict worth publishing: 0 (objective met) or 1
# (not met). An errored run (2), a usage error (64) or no exit code at all
# leaves the previous badge in place.
case "${RUN_EXIT_CODE:-}" in
  0|1) ;;
  *) echo "Badge not published: the run did not complete with a verdict (exit code '${RUN_EXIT_CODE:-none}')"; exit 0 ;;
esac

if [[ ! -f "${BADGE_SOURCE_DIR:-}/cnti-badge.svg" || ! -f "${BADGE_SOURCE_DIR:-}/cnti-badge.json" ]]; then
  echo "::warning::Badge not published: no badge in '${BADGE_SOURCE_DIR:-}' (cnti-testsuite evidence did not run)"
  exit 0
fi
label=$(jq -r '.label + " " + .message' "$BADGE_SOURCE_DIR/cnti-badge.json")
if [[ -n "${BADGE_NAME:-}" && ( ! "$BADGE_NAME" =~ ^[A-Za-z0-9._-]+$ || "$BADGE_NAME" == "." || "$BADGE_NAME" == ".." || "$BADGE_NAME" == ".git" ) ]]; then
  echo "::warning::Badge not published: badge_name '${BADGE_NAME}' may hold only letters, digits, '.', '_' and '-'"
  exit 0
fi

if [[ "${BADGE_DRY_RUN:-}" == "1" ]]; then
  cp "$BADGE_SOURCE_DIR/cnti-badge.svg" "$BADGE_SOURCE_DIR/cnti-badge.json" .
  echo "Dry run: copied cnti-badge.svg and cnti-badge.json (${label})"
  exit 0
fi

# The action's branch step decides (scripts/default_branch.sh).
if [[ "${ON_DEFAULT_BRANCH:-}" != "true" ]]; then
  echo "Badge not published: ${GITHUB_REF_NAME:-?} is not the default branch (${DEFAULT_BRANCH:-unknown})"
  exit 0
fi

work=$(mktemp -d)
cp "$BADGE_SOURCE_DIR/cnti-badge.svg" "$BADGE_SOURCE_DIR/cnti-badge.json" "$work"/
remote="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY}.git"
remote="${remote/https:\/\//https://x-access-token:${GH_TOKEN}@}"
raw="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY}/raw/${BADGE_BRANCH}"

# Why a push failed, from git's output: the server's messages (a protected
# branch says "Protected branch update failed" and the rule that refused it)
# and the rejected ref, on one line, without the token.
push_error() {
  local out=${1//${GH_TOKEN:-x-no-token-x}/***} reason
  reason=$(sed -n -e 's/^remote: *//p' -e 's/^ *! \[\(remote \)\{0,1\}rejected\]/rejected:/p' <<<"$out" | sed '/^[[:space:]]*$/d' | paste -sd ' ' -)
  [[ -n "$reason" ]] || reason=$(sed '/^[[:space:]]*$/d' <<<"$out" | tail -n 1)
  printf '%s' "${reason:-no message from git}"
}
# What to suggest for that failure.
push_hint() {
  case "$1" in
    *"Protected branch"*|*"protected branch"*|*"rule violations"*)
      echo "the branch '${BADGE_BRANCH}' is protected; exclude it from the branch protection rule or ruleset, as workflows cannot pass its required checks or force-push to it" ;;
    *403*|*"Permission to"*|*"denied to"*|*"Write access"*)
      echo "does the job have 'permissions: contents: write'?" ;;
    *) echo "see git's message" ;;
  esac
}

if [[ -z "${BADGE_NAME:-}" ]]; then
  cd "$work"
  git init -q -b "$BADGE_BRANCH"
  git config user.name "github-actions[bot]"
  git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
  git add cnti-badge.svg cnti-badge.json
  git commit -q -m "CNTi badge: ${label}"
  # The branch holds nothing but the current badge: one commit, replaced on every publish.
  if out=$(git push -q --force "$remote" "HEAD:refs/heads/${BADGE_BRANCH}" 2>&1); then
    echo "Badge published to branch ${BADGE_BRANCH}: ${label}"
    echo "Embed: ![${label}](${raw}/cnti-badge.svg)"
  else
    reason=$(push_error "$out")
    echo "::warning::Could not push the badge branch '${BADGE_BRANCH}': ${reason} - $(push_hint "$reason")"
  fi
  exit 0
fi

# A named badge: the branch's current content, with <BADGE_NAME>/ replaced,
# as one new commit, so the branch stays a single commit however many CNFs
# publish to it. Jobs of the same push may publish at the same time: the push
# only replaces the tip it started from, and a rejected push starts over from
# the new tip.
published=""
for attempt in 1 2 3 4 5; do
  tree="$work/branch-$attempt"
  git init -q -b "$BADGE_BRANCH" "$tree"
  cd "$tree" || break
  git config user.name "github-actions[bot]"
  git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
  tip=""
  if git fetch -q --depth 1 "$remote" "refs/heads/${BADGE_BRANCH}" 2>/dev/null; then
    tip=$(git rev-parse FETCH_HEAD)
    git read-tree "$tip" && git checkout-index -a -f
  fi
  rm -rf "./${BADGE_NAME}"
  mkdir -p "./${BADGE_NAME}"
  cp "$work/cnti-badge.svg" "$work/cnti-badge.json" "./${BADGE_NAME}/"
  git add -A
  git commit -q -m "CNTi badge ${BADGE_NAME}: ${label}"
  # An empty expectation means the branch must not exist yet.
  if out=$(git push -q --force-with-lease="refs/heads/${BADGE_BRANCH}:${tip}" "$remote" "HEAD:refs/heads/${BADGE_BRANCH}" 2>&1); then
    published=1
    break
  fi
  reason=$(push_error "$out")
  # Only a branch that moved since the fetch is a race worth retrying; a push
  # refused at the same tip (a protected branch, no write access) fails again.
  # ls-remote tells an absent branch (no line) from a failed lookup (an error),
  # which retries as before.
  if heads=$(git ls-remote "$remote" "refs/heads/${BADGE_BRANCH}" 2>/dev/null) && [[ "${heads%%[[:space:]]*}" == "$tip" ]]; then
    break
  fi
  echo "Badge branch ${BADGE_BRANCH} moved while publishing (attempt ${attempt}); retrying from its new tip"
  sleep $(( attempt * 2 + RANDOM % 3 ))
done
if [[ -n "$published" ]]; then
  echo "Badge published to branch ${BADGE_BRANCH} as ${BADGE_NAME}: ${label}"
  echo "Embed: ![${label}](${raw}/${BADGE_NAME}/cnti-badge.svg)"
else
  echo "::warning::Could not push the badge to '${BADGE_BRANCH}/${BADGE_NAME}': ${reason:-no attempt} - $(push_hint "${reason:-}")"
fi
