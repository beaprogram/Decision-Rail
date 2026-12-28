#!/usr/bin/env bash
# CI checks for the running demo. Prints no credentials.
#   check.sh             release commit, sign-in and sign-out, cookie flags, loopback ports
#   check.sh --restart   stops and starts the stack, then checks that .env and the payments are kept
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
base=http://localhost:8080
compose=(docker compose -f compose.yaml -f .devcontainer/compose.codespaces.yaml)
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok: %s\n' "$1"; }

payments() {
  "${compose[@]}" exec -T database psql --username decisionrail --dbname decisionrail -tAc 'SELECT count(*) FROM payments'
}

if [[ "${1:-}" == "--restart" ]]; then
  env_before=$(sha256sum .env); payments_before=$(payments)
  (( payments_before > 0 )) || fail "there is no payment to compare"
  "${compose[@]}" stop >/dev/null 2>&1
  bash .devcontainer/start.sh >/dev/null
  [[ "$(sha256sum .env)" == "$env_before" ]] || fail ".env changed"
  pass ".env kept"
  [[ "$(payments)" == "$payments_before" ]] || fail "payments were lost"
  pass "$payments_before payments kept"
  exit 0
fi

expected=$(sed -n 's/.*decision-rail:sha-\([0-9a-f]\{40\}\)$/\1/p' .devcontainer/compose.codespaces.yaml)
[[ -n "$expected" ]] || fail "the image is not pinned to a full commit"
info=$(curl --fail --silent "$base/actuator/info")
[[ "$info" == *"$expected"* ]] || fail "/actuator/info reports another commit"
pass "running release $expected"

# curl never sends a Secure cookie over plain HTTP, so the cookies are read from the headers and sent
# by hand. A browser reaches a codespace over HTTPS and does this itself.
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cookie() { sed -n "s/^[Ss]et-[Cc]ookie: $2=\([^;]*\);.*/\1/p" "$1" | tail -1; }
password=$(sed -n 's/^MERCHANT_DEMO_PASSWORD=//p' .env)

curl --silent --dump-header "$work/first" --output /dev/null "$base/ui/identity"
token=$(cookie "$work/first" XSRF-TOKEN)
[[ -n "$token" ]] || fail "no CSRF cookie"

status=$(printf '%s' "$password" | curl --silent --output /dev/null --write-out '%{http_code}' \
  --data-urlencode username=demo-merchant --data-urlencode password@- "$base/ui/session")
[[ "$status" == 403 ]] || fail "sign-in without a CSRF token returned $status"
pass "sign-in without a CSRF token is refused"

status=$(printf '%s' "$password" | curl --silent --dump-header "$work/login" --output /dev/null --write-out '%{http_code}' \
  --header "Cookie: XSRF-TOKEN=$token" --header "X-XSRF-TOKEN: $token" \
  --data-urlencode username=demo-merchant --data-urlencode password@- "$base/ui/session")
[[ "$status" == 200 ]] || fail "sign-in returned $status"
session=$(cookie "$work/login" JSESSIONID); token=$(cookie "$work/login" XSRF-TOKEN)
[[ -n "$session" && -n "$token" ]] || fail "sign-in did not set both cookies"
pass "sign-in works"
flags=$(grep -i '^set-cookie: JSESSIONID=[^;]' "$work/login" | tail -1 | tr '[:upper:]' '[:lower:]')
[[ "$flags" == *secure* && "$flags" == *httponly* && "$flags" == *samesite=lax* ]] || fail "the session cookie is not Secure, HttpOnly and SameSite=Lax"
pass "session cookie is Secure, HttpOnly and SameSite=Lax"

status=$(curl --silent --output /dev/null --write-out '%{http_code}' --request DELETE \
  --header "Cookie: JSESSIONID=$session; XSRF-TOKEN=$token" --header "X-XSRF-TOKEN: $token" "$base/ui/session")
[[ "$status" == 2* ]] || fail "sign-out returned $status"
status=$(curl --silent --output /dev/null --write-out '%{http_code}' --header "Cookie: JSESSIONID=$session" "$base/ui/accounts")
[[ "$status" == 401 ]] || fail "the old session still answers with $status"
pass "sign-out ends the session"

if "${compose[@]}" ps --format '{{.Ports}}' | grep -E '0\.0\.0\.0:|\[::\]:'; then fail "a port is open beyond loopback"; fi
pass "all ports are bound to loopback"
