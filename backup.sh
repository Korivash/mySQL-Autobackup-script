#!/usr/bin/env bash
set -uo pipefail
umask 077

SCRIPT_DIR=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
part=''

say() {
    printf '%s\n' "$*"
    { printf '[%(%Y-%m-%d %H:%M:%S)T] %s\n' -1 "$*" >>"$SCRIPT_DIR/backup_log.txt"; } 2>/dev/null
}
stop() {
    local code=$1
    shift
    say "$*"
    exit "$code"
}
setup_error() { stop 2 "ERROR: $*"; }
failed() { stop 1 "BACKUP FAILED: $* Old backups were left alone."; }
trap '[[ -z $part ]] || rm -f -- "${part:?}" "${part:?}.gz"' EXIT
trap 'failed "it was interrupted."' INT TERM HUP

cd -- "$SCRIPT_DIR" || exit 2
say "===== Backup run started ====="

[[ -r config.sh ]] || setup_error "config.sh not found. Copy config.example.sh to config.sh and edit your settings first."
# shellcheck source=config.example.sh
source ./config.sh || setup_error "config.sh has a mistake in it, see above."

: "${DB_HOST:=localhost}" "${DB_PORT:=}" "${DB_NAME:=}" "${LOGIN_FILE:=$SCRIPT_DIR/login.cnf}"
: "${BACKUP_DIR:=$SCRIPT_DIR/backup files}" "${RETENTION_DAYS:=0}" "${COMPRESS:=0}" "${MYSQLDUMP_PATH:=}"

[[ $RETENTION_DAYS =~ ^[0-9]{1,5}$ ]] || setup_error "RETENTION_DAYS has to be a whole number, not '$RETENTION_DAYS'."
[[ $DB_NAME != */* && $DB_NAME != -* && $DB_NAME != *$'\n'* ]] || setup_error "DB_NAME '$DB_NAME' cannot be used in a file name."

[[ -r $LOGIN_FILE ]] || setup_error "cannot read $LOGIN_FILE. Copy login.example.cnf to login.cnf and fill in your login."
rights=$(stat -Lc %a -- "$LOGIN_FILE")
[[ $rights == *00 ]] || setup_error "other users can get at $LOGIN_FILE (rights $rights). Run: chmod 600 \"$LOGIN_FILE\""

find_dump() {
    local name
    if [[ -n $MYSQLDUMP_PATH ]]; then
        command -v -- "$MYSQLDUMP_PATH" && return
        say "MYSQLDUMP_PATH ($MYSQLDUMP_PATH) does not exist, searching elsewhere..." >&2
    fi
    for name in mariadb-dump mysqldump /usr/local/mysql/bin/mysqldump /opt/*/bin/mariadb-dump /opt/*/bin/mysqldump; do
        command -v -- "$name" && return
    done
    return 1
}
dump=$(find_dump) || setup_error "mysqldump/mariadb-dump could not be found. Install the package mariadb-client or mysql-client, or set MYSQLDUMP_PATH in config.sh."
say "Using $dump"

mkdir -p -- "$BACKUP_DIR" 2>/dev/null
folder=$(cd -- "$BACKUP_DIR" 2>/dev/null && pwd) || setup_error "could not create or open the backup folder $BACKUP_DIR"
[[ -w $folder ]] || setup_error "no right to write into the backup folder $folder"

if command -v flock >/dev/null; then
    exec {lock}<"$folder"
    flock -n "$lock" || stop 3 "Another backup into this folder is still running, so this one stops."
fi

printf -v stamp '%(%Y-%m-%d_%H-%M-%S)T' -1
printf -v now '%(%s)T' -1
prefix=${DB_NAME:-all_databases}
outfile=$folder/${prefix}_$stamp.sql
[[ ! -e $outfile && ! -e $outfile.gz ]] || failed "$outfile already exists."

options=(--defaults-file="$LOGIN_FILE" --host="$DB_HOST")
[[ -z $DB_PORT ]] || options+=(--port="$DB_PORT")
options+=(--single-transaction --routines --triggers --events --comments)
# With GTIDs in it, a dump cannot be restored on the server it came from.
if "$dump" --no-defaults --help 2>/dev/null | grep -- --set-gtid-purged >/dev/null; then options+=(--set-gtid-purged=OFF); fi
if [[ -n $DB_NAME ]]; then options+=(--databases "$DB_NAME"); else options+=(--all-databases); fi

say "Backing up to $outfile"
part=$outfile.part
messages=$("$dump" "${options[@]}" 2>&1 >"$part")
result=$?
[[ -z $messages ]] || say "$messages"
((result == 0)) || failed "${dump##*/} ended with code $result."
[[ -s $part ]] || failed "the dump is empty."
tail -c 300 -- "$part" | grep -aq '^-- Dump completed' || failed "the dump stops in the middle."
sync -- "$part" || failed "the disk did not take the whole file."

if [[ $COMPRESS == 1 ]]; then
    if gzip -c -- "$part" >"$part.gz" && gzip -t -- "$part.gz" && sync -- "$part.gz"; then
        mv -- "$part.gz" "$outfile.gz" || failed "could not write $outfile.gz."
        rm -f -- "${part:?}"
        outfile+=.gz
    else
        rm -f -- "${part:?}.gz"
        say "WARNING: gzip failed, keeping the plain .sql file."
    fi
fi
if [[ -e $part ]]; then
    mv -- "$part" "$outfile" || failed "could not write $outfile."
fi
part=''

if ((10#$RETENTION_DAYS > 0)); then
    oldest=$((now - 10#$RETENTION_DAYS * 86400))
    for old in "$folder/${prefix}_"*; do
        [[ ${old#"$folder/${prefix}_"} =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}\.sql(\.gz|\.part|\.part\.gz)?$ ]] || continue
        [[ -f $old && ! -L $old && $old != "$outfile" ]] || continue
        (($(stat -c %Y -- "$old") < oldest)) || continue
        if rm -f -- "${old:?}"; then say "Deleted ${old##*/}"; else say "WARNING: could not delete $old"; fi
    done
fi

say "Backup finished: $outfile ($(du -h -- "$outfile" | cut -f1))"
exit 0
