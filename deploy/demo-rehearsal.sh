#!/bin/sh
# Only for an isolated demo rehearsal with synthetic fixtures.
set -eu
[ "${DEMO_REHEARSAL:-}" = synthetic-only ]
node deploy/demo-preflight.mjs
umask 077
dc() {
  docker compose -p sonlokma-demo -f docker-compose.yml -f docker-compose.staging.yml \
    -f docker-compose.demo.yml --env-file /dev/null "$@"
}
db() { dc exec -T db "$@"; }
check() { db psql -X -U sonlokma -d "$1" -Atqc "select count(*) from _prisma_migrations"; }
copy="restore_check_$$"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
sentinels() {
  db psql -X -v ON_ERROR_STOP=1 -U sonlokma -d "$1" -Atqc 'SELECT
    (SELECT count(*) FROM "User"), (SELECT count(*) FROM "Business"),
    (SELECT count(*) FROM "Package"), (SELECT count(*) FROM "Order"),
    (SELECT count(*) FROM "SuspendedMeal"), (SELECT count(*) FROM "PickupNotification")'
}
expected=$(sentinels sonlokma_demo)
before=$(check sonlokma_demo)
[ "$before" -gt 0 ]
db pg_dump -U sonlokma -Fc sonlokma_demo > "$tmp"
db createdb -U sonlokma "$copy"
trap 'rm -f "$tmp"; db dropdb -U sonlokma "$copy"' EXIT
db pg_restore -U sonlokma --exit-on-error -d "$copy" < "$tmp"
[ "$(check "$copy")" = "$before" ]
[ "$(sentinels "$copy")" = "$expected" ]
dc restart backend
curl --fail --silent --retry 12 --retry-connrefused --retry-delay 2 \
  "http://127.0.0.1:$BACKEND_PORT/health" > /dev/null
[ "$(check sonlokma_demo)" = "$before" ]

[ "$(sentinels sonlokma_demo)" = "$expected" ]
