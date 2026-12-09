#!/usr/bin/env bash
# Decides once, after the run, whether this run publishes: the badge
# (badge_branch, gist_badge_id), the signatures (attest, evidence_oci_ref) and
# the bundle (evidence_repository). The ref must be one that publishes (the
# default branch, or a tag with publish_tags: default_branch.sh decides that as
# publish_ref), and the run must have reached a verdict that is published:
# exit code 0, or 1 unless publish_only_on_success. An errored or aborted run
# (any other exit code, or none) never publishes.
# Writes publish (true or false) and reason (why not, for the log) to GITHUB_OUTPUT.
#
# Environment: PUBLISH_REF, DEFAULT_BRANCH, RUN_EXIT_CODE, PUBLISH_TAGS,
# PUBLISH_ONLY_ON_SUCCESS, GITHUB_REF, GITHUB_REF_NAME, GITHUB_OUTPUT.
set -uo pipefail

publish=false reason=""
if [[ "${PUBLISH_REF:-}" != true ]]; then
  if [[ "${GITHUB_REF:-}" == refs/tags/* ]]; then
    reason="${GITHUB_REF_NAME:-?} is a tag, and publish_tags is not true"
  else
    reason="${GITHUB_REF_NAME:-?} is not the default branch (${DEFAULT_BRANCH:-unknown})"
  fi
else
  case "${RUN_EXIT_CODE:-}" in
    0) publish=true ;;
    1)
      if [[ "${PUBLISH_ONLY_ON_SUCCESS:-false}" == true ]]; then
        reason="the run did not meet its objective (exit code 1), and publish_only_on_success is true"
      else
        publish=true
      fi
      ;;
    *) reason="the run did not complete with a verdict (exit code '${RUN_EXIT_CODE:-none}')" ;;
  esac
fi

echo "publish=$publish" >> "$GITHUB_OUTPUT"
echo "reason=$reason" >> "$GITHUB_OUTPUT"
if [[ "$publish" == true ]]; then
  echo "This run publishes (${GITHUB_REF_NAME:-?}, exit code ${RUN_EXIT_CODE})"
else
  echo "This run publishes nothing: $reason"
fi
