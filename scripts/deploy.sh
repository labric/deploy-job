#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

for command in curl jq; do
  command -v "$command" >/dev/null || fail "Required command not found: $command"
done

[[ -n "${LABRIC_API_KEY:-}" ]] || fail 'LABRIC_API_KEY is required.'
# Match the API's whitespace trimming before lookup and creation.
JOB_NAME=$(jq -nr --arg name "${JOB_NAME:-}" '$name | gsub("^\\s+|\\s+$"; "")')
[[ -n "$JOB_NAME" ]] || fail 'JOB_NAME is required.'
[[ -n "${SCRIPT_PATH:-}" ]] || fail 'SCRIPT_PATH is required.'
[[ -f "$SCRIPT_PATH" && -r "$SCRIPT_PATH" ]] || fail 'SCRIPT_PATH must be a readable file.'
[[ "$LABRIC_API_KEY" != *$'\n'* && "$LABRIC_API_KEY" != *$'\r'* ]] || fail 'Invalid API key.'

BASE_URL=${BASE_URL:-https://platform.labric.co/api}
while [[ "$BASE_URL" == */ ]]; do BASE_URL=${BASE_URL%/}; done
# Accept a host, optional port, and path, without query strings or fragments.
readonly URL_PATTERN='^https?://([^[:space:]/?#@:]+|\[[0-9a-fA-F:]+\])(:[0-9]+)?(/[^[:space:]?#]*)?$'
[[ "$BASE_URL" =~ $URL_PATTERN ]] || fail 'BASE_URL must be an HTTP or HTTPS URL with a host and no whitespace, query, or fragment.'
readonly JOBS_URL="$BASE_URL/v1/jobs"

# Bound connection setup and the entire API request so stalled deployments fail.
readonly CONNECT_TIMEOUT=10
readonly REQUEST_TIMEOUT=120
readonly UUID_PATTERN='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'

work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT
payload="$work_dir/payload.json"
response="$work_dir/response.json"

request() {
  local status
  status=$(curl --disable --silent --show-error \
    --proto '=http,https' \
    --connect-timeout "$CONNECT_TIMEOUT" \
    --max-time "$REQUEST_TIMEOUT" \
    --header "Authorization: Bearer $LABRIC_API_KEY" \
    --header 'Content-Type: application/json' \
    --output "$response" --write-out '%{http_code}' "$@") || fail 'Labric API request failed.'

  if [[ "$status" != 2?? ]]; then
    printf 'Labric API returned HTTP %s:\n' "$status" >&2
    cat "$response" >&2
    printf '\n' >&2
    exit 1
  fi
}

# Read the file directly to preserve trailing newlines and avoid shell argument limits.
# Empty settings are left out so the job keeps its current values.
jq -n --rawfile code "$SCRIPT_PATH" \
  --arg description "${JOB_DESCRIPTION:-}" \
  --arg category "${JOB_CATEGORY:-}" \
  --arg network_access "${JOB_NETWORK_ACCESS:-}" \
  --arg allowed_domains "${JOB_ALLOWED_DOMAINS:-}" \
  --arg sandbox_size "${JOB_SANDBOX_SIZE:-}" \
  '{code: $code}
    + ({description: $description, category: $category, network_access: $network_access,
        sandbox_size: $sandbox_size}
      | with_entries(select(.value != "")))
    + ([$allowed_domains | splits("[,\\s]+") | select(. != "")]
      | if length > 0 then {network_allowed_domains: .} else {} end)' \
  > "$payload"

request --get --data-urlencode "name=$JOB_NAME" "$JOBS_URL"
count=$(jq -er 'if type == "array" then length else error("Expected a job list") end' "$response") \
  || fail 'Invalid job lookup response.'

case "$count" in
  0)
    # Names are unique across archived jobs too, which the first lookup omits.
    request --get --data-urlencode "name=$JOB_NAME" --data-urlencode 'archived=true' "$JOBS_URL"
    jq -e 'type == "array" and length == 0' "$response" >/dev/null \
      || fail 'An archived job already has this name. Restore or rename it in Labric, then deploy again.'
    jq --arg name "$JOB_NAME" '. + {name: $name}' "$payload" > "$work_dir/create.json"
    request --request POST --data-binary "@$work_dir/create.json" "$JOBS_URL"
    ;;
  1)
    jq -e --arg name "$JOB_NAME" '.[0].name == $name' "$response" >/dev/null \
      || fail 'Job lookup returned a different name; deployment stopped.'
    job_id=$(jq -er '.[0].id | select(type == "string")' "$response") \
      || fail 'Job lookup returned no job ID.'
    [[ "$job_id" =~ $UUID_PATTERN ]] || fail 'Job lookup returned an invalid job ID.'
    request --request PATCH --data-binary "@$payload" "$JOBS_URL/$job_id"
    ;;
  *)
    fail 'Multiple jobs matched the name; deployment stopped.'
    ;;
esac

job_id=$(jq -er '.id | select(type == "string")' "$response") \
  || fail 'Deployment response contained no job ID.'
[[ "$job_id" =~ $UUID_PATTERN ]] || fail 'Deployment response contained an invalid job ID.'
job_url="${BASE_URL%/api}/jobs/$job_id"
printf 'Deployed job %s\nView job: %s\n' "$job_id" "$job_url"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  printf 'job-id=%s\njob-url=%s\n' "$job_id" "$job_url" >> "$GITHUB_OUTPUT"
fi
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  printf 'Deployed [View job in Labric](%s).\n' "$job_url" >> "$GITHUB_STEP_SUMMARY"
fi
