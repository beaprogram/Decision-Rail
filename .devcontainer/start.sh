#!/usr/bin/env bash
# Starts the demo stack and waits until it answers. Safe to run again.
#   bash .devcontainer/start.sh          start, wait, then print how to sign in
#   bash .devcontainer/start.sh --info   only print how to sign in
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
health_url=http://localhost:8080/actuator/health
time_limit=${START_TIMEOUT_SECONDS:-300}
compose=(docker compose -f compose.yaml -f .devcontainer/compose.codespaces.yaml)

healthy() { curl --fail --silent --max-time 3 "$health_url" >/dev/null 2>&1; }

fail() {
  printf '\nDecisionRail did not start: %s\n\n' "$1" >&2
  "${compose[@]}" ps --all >&2 || true
  "${compose[@]}" logs --tail 60 >&2 || true
  printf '\nTo try again: bash .devcontainer/start.sh\n' >&2
  exit 1
}

console_url() {
  if [[ -n "${CODESPACE_NAME:-}" && -n "${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-}" ]]; then
    printf 'https://%s-8080.%s/dashboard/' "$CODESPACE_NAME" "$GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN"
  else
    printf 'http://localhost:8080/dashboard/'
  fi
}

print_info() {
  cat <<INFO

DecisionRail is running. All money is synthetic.

  Console    $(console_url)
  Username   demo-merchant
  Password   run: grep '^MERCHANT_DEMO_PASSWORD=' .env | cut -d= -f2

  Kafka outage demo   ./scripts/async-demo.sh
  Short tour          .devcontainer/TOUR.md

INFO
}

case "${1:-}" in
  "") ;;
  --info)
    healthy || fail "the application does not answer"
    print_info
    exit 0
    ;;
  *) printf 'Usage: bash .devcontainer/start.sh [--info]\n' >&2; exit 2 ;;
esac

deadline=$((SECONDS + time_limit))
docker_deadline=$((SECONDS + 60))

# After a restart, the Docker daemon can still be starting.
until docker info >/dev/null 2>&1; do
  if (( SECONDS >= docker_deadline )); then
    printf '\nDocker did not start. Its log:\n\n' >&2
    tail -n 40 /tmp/dockerd.log >&2 || true
    exit 1
  fi
  sleep 1
done

# Keeps an existing .env: a new password would not match the database that already exists.
./scripts/prepare-local-env.sh

"${compose[@]}" up --detach || fail "Docker Compose reported an error"

until healthy; do
  (( SECONDS < deadline )) || fail "no healthy answer within $time_limit seconds"
  sleep 2
done
print_info
