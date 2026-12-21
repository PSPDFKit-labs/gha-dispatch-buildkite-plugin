#!/usr/bin/env bash
# Runs hooks/post-command against a fake curl that plays GitHub, once per expected outcome.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "${stubs}"' EXIT

cat >"${stubs}/curl" <<'EOF'
#!/usr/bin/env bash
args="$*"
echo "$args" >>"$CURL_LOG"
case "$args" in
  *"/dispatches"*) ;;
  *"/runs?event="*) printf '{"workflow_runs":[%s]}' "$RUNS" ;;
  *"/runs/42/jobs"*) echo '{"jobs":[{"name":"publish","steps":[{"name":"npm publish","conclusion":"failure"}]}]}' ;;
  *"/runs/42/cancel"*) echo '{}' ;;
  *"/runs/42"*) printf '{"status":"completed","conclusion":"%s"}' "$CONCLUSION" ;;
esac
EOF
printf '#!/bin/sh\ncat >/dev/null\n' >"${stubs}/buildkite-agent"
chmod +x "${stubs}/curl" "${stubs}/buildkite-agent"

export PATH="${stubs}:${PATH}" CURL_LOG="${stubs}/curl.log" POLL_SECONDS=0
export BUILDKITE_JOB_ID=job-123 GITHUB_ACCESS_TOKEN=t
echo '{"sha256":"abc"}' >"${stubs}/inputs.json"
export BUILDKITE_PLUGIN_CONFIGURATION="{\"repository\":\"o/r\",\"workflow\":\"w.yml\",\"inputs\":{\"package\":\"p\",\"dry_run\":true},\"inputs-file\":\"${stubs}/inputs.json\"}"
one_run='{"id":42,"display_title":"publish (job-123)"}'

check() {
  local name="$1" want="$2" got=0
  : >"${CURL_LOG}"
  "${root}/hooks/post-command" >"${stubs}/out" 2>&1 || got=$?
  if [[ "${got}" != "${want}" ]]; then
    cat "${stubs}/out"
    echo "FAIL ${name}: exit ${got}, want ${want}"
    exit 1
  fi
  echo "ok ${name}"
}

RUNS="${one_run}" CONCLUSION=success check "succeeds when the run succeeds" 0
grep -q '"inputs":{"package":"p","dry_run":"true","sha256":"abc","buildkite_job":"job-123"}' "${CURL_LOG}" ||
  { echo "FAIL dispatch inputs: $(grep dispatches "${CURL_LOG}")"; exit 1; }
echo "ok sends merged inputs as strings"
RUNS="${one_run}" CONCLUSION=failure check "fails when the run fails" 1
grep -q 'npm publish: failure' "${stubs}/out" || { echo "FAIL names the failed step"; exit 1; }
echo "ok names the failed step"
RUNS="${one_run},{\"id\":43,\"display_title\":\"x job-123\"}" CONCLUSION=success check "refuses two matching runs" 1
BUILDKITE_COMMAND_EXIT_STATUS=1 RUNS="" CONCLUSION=success check "skips after a failed command" 0
[[ ! -s "${CURL_LOG}" ]] || { echo "FAIL called GitHub after a failed command"; exit 1; }
GITHUB_ACCESS_TOKEN="" RUNS="" CONCLUSION=success check "fails without a token" 1
mv "${stubs}/inputs.json" "${stubs}/inputs.moved"
RUNS="" CONCLUSION=success check "skips without the inputs file" 0
[[ ! -s "${CURL_LOG}" ]] || { echo "FAIL called GitHub without the inputs file"; exit 1; }
