#!/bin/sh
set -eu
root=$(mktemp -d)
export BACKUP_DIR="$root" COMPOSE_ROOT="$PWD" PATH="$root:$PATH"
printf '#!/bin/sh\nexit 0\n' > "$root/mountpoint"
cat > "$root/docker" <<'MOCK'
#!/bin/sh
case "$*" in
  *pg_dump*) echo fixture; exit "$DUMP" ;;
  *pg_restore*) grep -q fixture && exit "$RESTORE" ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$root/docker" "$root/mountpoint"
test "$(command -v docker)" = "$root/docker"
if DUMP=1 RESTORE=0 sh deploy/backup.sh; then exit 1; fi
if DUMP=0 RESTORE=1 sh deploy/backup.sh; then exit 1; fi
DUMP=0 RESTORE=0 sh deploy/backup.sh
test "$(find "$root" -name db.dump | wc -l)" -eq 1
echo 'Backup tests passed'
