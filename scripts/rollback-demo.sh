#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 3 ]]; then
    echo "Usage: $0 ghcr.io/owner/repo v1.2.0 v1.2.1" >&2
    exit 2
fi

cd "$(dirname "$0")/.."
image=$1
previous=$2
candidate=$3
semver='^v(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$'
if [[ ! $image =~ ^ghcr[.]io/[a-z0-9._/-]+$ || ! $previous =~ $semver || ! $candidate =~ $semver || $previous == "$candidate" ]]; then
    echo "Provide a GHCR image name and two different SemVer release tags." >&2
    exit 2
fi

export COMPOSE_PROJECT_NAME="seed-rollback-$(python3 -c 'import secrets; print(secrets.token_hex(6))')"
export POSTGRES_PASSWORD="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
export APP_HOST=127.0.0.1 APP_PORT=0
export APP_IMAGE="$image:$previous"

cleanup() {
    result=$?
    if [[ $result != 0 ]]; then
        docker compose logs --no-color --tail=80 >&2 || true
    fi
    docker compose down --volumes
}
trap cleanup EXIT

check_release() {
    local tag=$1
    local address
    address=$(docker compose port app 8000)
    curl --fail --silent --show-error --max-time 10 "http://$address/health" >/dev/null
    curl --fail --silent --show-error --max-time 10 "http://$address/ready" >/dev/null
    curl --fail --silent --show-error --max-time 10 "http://$address/version" |
        python3 -c 'import json, sys; sys.exit(0 if json.load(sys.stdin)["version"] == sys.argv[1] else "Unexpected app version")' "${tag#v}"
}

switch_app() {
    APP_IMAGE="$image:$1"
    docker compose pull app
    docker compose up --detach --no-deps --no-build --pull never --wait --wait-timeout 120 app
    check_release "$1"
}

sql() {
    docker compose exec -T db psql -X -U appuser -d appdb -v ON_ERROR_STOP=1 -Atc "$1"
}

docker compose pull app db
docker compose up --detach --no-build --pull never --wait --wait-timeout 120
check_release "$previous"
sql "CREATE TABLE rollback_probe (value text NOT NULL);" >/dev/null
sql "INSERT INTO rollback_probe (value) VALUES ('release-marker');" >/dev/null
echo "Baseline $previous is healthy."

switch_app "$candidate"
[[ $(sql "SELECT value FROM rollback_probe;") == release-marker ]]
echo "Candidate $candidate is healthy and can use the existing database."

switch_app "$previous"
[[ $(sql "SELECT value FROM rollback_probe;") == release-marker ]]
echo "Rollback to $previous succeeded. Readiness is healthy and the marker survived."

if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
    printf '| Step | Tag | Readiness | PostgreSQL marker |\n|---|---|---|---|\n' >> "$GITHUB_STEP_SUMMARY"
    printf '| Baseline | %s | OK | Written |\n| Rollout | %s | OK | Preserved |\n| Rollback | %s | OK | Preserved |\n' "$previous" "$candidate" "$previous" >> "$GITHUB_STEP_SUMMARY"
fi
