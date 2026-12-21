#!/bin/sh
# Linux host only. BACKUP_DIR must be a dedicated encrypted mount.
set -eu
umask 077
case "${BACKUP_DIR:-}" in /*) ;; *) exit 1 ;; esac
mountpoint -q -- "$BACKUP_DIR"
cd "$BACKUP_DIR"
dir=$(mktemp -d "sonlokma-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX")
db() {
  docker compose -p sonlokma-production -f "$COMPOSE_ROOT/docker-compose.yml" \
    -f "$COMPOSE_ROOT/docker-compose.staging.yml" -f "$COMPOSE_ROOT/docker-compose.production.yml" \
    --env-file /dev/null exec -T db "$@"
}
db pg_dump -U sonlokma -d sonlokma --format=custom > "$dir/db.partial"
test -s "$dir/db.partial"
db pg_restore --list < "$dir/db.partial" > /dev/null
mv "$dir/db.partial" "$dir/db.dump"
echo "Backup catalog verified"
