#!/usr/bin/env bash
# Needs a throwaway MySQL or MariaDB server: it creates and drops the databases shop and shop_old there.
# ROOT_LOGIN: option file of an admin. SMALL_DISK: a folder on a disk of less than 1 MB.
# shellcheck disable=SC2016
set -uo pipefail
: "${ROOT_LOGIN:?}" "${SMALL_DISK:?}"

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/backup test XXXX") || exit 1
trap 'rm -rf "${work:?}"' EXIT
cp "$repo/backup.sh" "$work"
box="$work/my backups"
secret="p&a!s^s w%r\$d#'x"
quote="'"
bad=0

client=$(command -v mariadb || command -v mysql)
real=$(command -v mariadb-dump || command -v mysqldump)
sql() { "$client" --defaults-file="$ROOT_LOGIN" --default-character-set=utf8mb4 -N "$@"; }
is() {
    if [[ $2 == "$3" ]]; then echo "ok    $1"; return; fi
    printf 'FAIL  %s\n      wanted: %s\n      got:    %s\n' "$1" "$3" "$2"
    bad=$((bad + 1))
}
login() { (umask 077; printf '[client]\nuser = backup_test\npassword = "%s"\n' "$1" >"$work/login.cnf"); }
settings() { printf '%s\n' "DB_NAME='shop'" 'BACKUP_DIR="$SCRIPT_DIR/my backups"' 'RETENTION_DAYS=7' "$@" >"$work/config.sh"; }
run() {
    settings "$@"
    output=$("$work/backup.sh" 2>&1)
    code=$?
}
show() { printf '%s\n' "$output" | while IFS= read -r line; do echo "      | $line"; done; }
files() { find "$box" -type f -printf '%f\n' | sort; }
empty_box() { find "${box:?}" -type f -delete; }
stand_in() { printf '#!/bin/sh\n%s\n' "$1" >"$work/stand-in"; chmod +x "$work/stand-in"; }

echo "server: $(sql -e 'SELECT VERSION()')   dump: $("$real" --version)"
sql <<SQL || exit 1
DROP DATABASE IF EXISTS shop; DROP DATABASE IF EXISTS shop_old; DROP USER IF EXISTS backup_test;
CREATE DATABASE shop_old; CREATE TABLE shop_old.note (id INT); INSERT INTO shop_old.note VALUES (7);
CREATE DATABASE shop CHARACTER SET utf8mb4;
USE shop;
CREATE TABLE fruit (id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(80), price DECIMAL(6,2), picture BLOB, bought DATETIME NULL) ENGINE=InnoDB;
CREATE TABLE log (id INT AUTO_INCREMENT PRIMARY KEY, what TEXT) ENGINE=InnoDB;
CREATE VIEW cheap AS SELECT name FROM fruit WHERE price < 1;
CREATE TRIGGER remember AFTER INSERT ON fruit FOR EACH ROW INSERT INTO log (what) VALUES (NEW.name);
CREATE PROCEDURE total() SELECT SUM(price) FROM fruit;
CREATE EVENT tidy ON SCHEDULE EVERY 1 DAY DO DELETE FROM log WHERE id < 0;
INSERT INTO fruit (name, price, picture, bought) VALUES ('Äpfel 🍎', 0.50, X'00FF1A27225C0A0D', '2026-12-24 18:00:00'), ('it''s "pear"\\\\', 1.20, NULL, NULL), ('', 0, '', NULL);
INSERT INTO log (what) SELECT REPEAT(HEX(id), 40000) FROM fruit;
INSERT INTO log (what) SELECT what FROM log; INSERT INTO log (what) SELECT what FROM log; INSERT INTO log (what) SELECT what FROM log;
CREATE USER backup_test IDENTIFIED BY '${secret//$quote/$quote$quote}';
GRANT SELECT, SHOW VIEW, TRIGGER, EVENT, LOCK TABLES, PROCESS ON *.* TO backup_test;
SQL
sql -e 'GRANT SHOW_ROUTINE ON *.* TO backup_test' 2>/dev/null || sql -e 'GRANT SHOW CREATE ROUTINE ON *.* TO backup_test' 2>/dev/null
[[ $(sql -e "SHOW VARIABLES LIKE 'gtid_mode'") != *ON ]] || sql -e 'GRANT FLUSH_TABLES ON *.* TO backup_test'

fingerprint() {
    sql -e "SELECT id, HEX(name), price, HEX(picture), bought FROM shop.fruit ORDER BY id; SELECT id, SHA2(what, 256) FROM shop.log ORDER BY id; SELECT HEX(name) FROM shop.cheap;
        SHOW CREATE TABLE shop.fruit; SHOW CREATE TABLE shop.log; SHOW CREATE VIEW shop.cheap; CALL shop.total();
        SELECT trigger_name, action_statement FROM information_schema.triggers WHERE trigger_schema='shop';
        SELECT routine_name, routine_definition FROM information_schema.routines WHERE routine_schema='shop';
        SELECT event_name, event_definition, status FROM information_schema.events WHERE event_schema='shop';"
}
before=$(fingerprint) || exit 1

login "$secret"
run
show
is 'a backup works, with a user that can only read' "$code" 0
first=$(files)
is 'the file name has the date' "$(grep -cE '^shop_[0-9]{4}(-[0-9]{2}){2}_[0-9]{2}(-[0-9]{2}){2}\.sql$' <<<"$first")" 1
is 'only you can read the backup' "$(stat -c %a "$box/$first")" 600
sql -e 'DROP DATABASE shop'
is 'the shop is gone' "$(sql -e "SHOW DATABASES LIKE 'shop'")" ''
sql <"$box/$first"
is 'restored: rows, pictures, view, trigger, procedure and event are the same' "$(fingerprint)" "$before"

sleep 1
run 'COMPRESS=1'
packed=$(files | grep 'gz$')
is 'gzip works and leaves no plain copy' "$code/$(files | wc -l)" 0/2
sql -e 'DROP DATABASE shop'
gzip -dc "$box/$packed" | sql
is 'restored from the gzip file: the same' "$(fingerprint)" "$before"

sleep 1
run "DB_NAME=''"
all=$(files | grep '^all_databases_')
is 'an empty DB_NAME takes every database' "$code/$(grep -acE '^CREATE DATABASE .*`(shop|shop_old)`' "$box/$all")" 0/2

stand_in "tr '\\0' '\\n' </proc/\$\$/cmdline >'$work/seen'; env >>'$work/seen'; exec '$real' \"\$@\""
sleep 1
run "MYSQLDUMP_PATH='$work/stand-in'"
is 'MYSQLDUMP_PATH is used' "$code/$(grep -c -- '--single-transaction' "$work/seen")" 0/1
is 'the password is not in the process list or the environment' "$(grep -cF "$secret" "$work/seen")" 0

empty_box
kept=(holiday.sql shop_2026-01-03.sql shop_copy_2026-01-01_03-00-00.sql shop_old_2026-01-01_03-00-00.sql)
for name in "${kept[@]}" shop_2026-01-01_03-00-00.sql shop_2026-01-02_03-00-00.sql.gz; do touch -d '30 days ago' "$box/$name"; done
touch -d '3 days ago' "$box/shop_2026-01-04_03-00-00.sql"
everything=$(files)

unharmed() {
    is "$1: exit code $2" "$code" "$2"
    is "$1: every old backup is still there, nothing new" "$(files)" "$everything"
}
login 'wrong'
run
show
unharmed 'wrong password' 1
is 'the reason is in the log' "$(grep -c 'Access denied' "$work/backup_log.txt")" 1
login "$secret"
run "DB_NAME='no_such_shop'"
unharmed 'unknown database' 1
run "DB_HOST='127.0.0.1'" 'DB_PORT=1'
unharmed 'no server there' 1
stand_in 'echo "-- half a dump"; echo "Lost connection" >&2; exit 2'
run "MYSQLDUMP_PATH='$work/stand-in'"
unharmed 'the dump breaks' 1
stand_in "'$real' \"\$@\" | head -c 3000; exit 0"
run "MYSQLDUMP_PATH='$work/stand-in'"
unharmed 'the dump is cut off but claims to be fine' 1
stand_in 'exit 0'
run "MYSQLDUMP_PATH='$work/stand-in'"
unharmed 'the dump is empty but claims to be fine' 1

stand_in 'echo $$ >"$0.pid"; echo "-- half"; exec sleep 30'
settings "MYSQLDUMP_PATH='$work/stand-in'"
"$work/backup.sh" >/dev/null 2>&1 &
running=$!
until [[ -s $work/stand-in.pid ]]; do sleep 0.2; done
if command -v flock >/dev/null; then
    "$work/backup.sh" >/dev/null 2>&1
    is 'a second run at the same time stops' "$?" 3
fi
kill "$running" "$(cat "$work/stand-in.pid")"
wait "$running"
code=$?
unharmed 'stopped in the middle' 1

touch -d '30 days ago' "$SMALL_DISK/shop_2026-01-01_03-00-00.sql"
run "BACKUP_DIR='$SMALL_DISK'"
show
is 'full disk: exit code 1' "$code" 1
is 'full disk: the old backup is still there, nothing new' "$(ls -A "$SMALL_DISK")" 'shop_2026-01-01_03-00-00.sql'
run "BACKUP_DIR='/proc/nowhere'"
is 'a folder that cannot be made: exit code 2' "$code" 2
chmod 644 "$work/login.cnf"
run
is 'a login file others can read is refused' "$code" 2
chmod 600 "$work/login.cnf"
run "RETENTION_DAYS='a week'"
is 'a wrong number of days is refused' "$code" 2

run
show
is 'the next good backup works' "$code" 0
new=$(comm -13 <(printf '%s\n' "$everything") <(files))
is 'now the two old ones are gone, and only those' "$(files | grep -vxF "$new")" "$(printf '%s\n' "${kept[@]}" shop_2026-01-04_03-00-00.sql | sort)"
mv "$work/config.sh" "$work/config.off"
"$work/backup.sh" >/dev/null 2>&1
is 'no config.sh: exit code 2' "$?" 2
is 'the password is not in the log' "$(grep -cF "$secret" "$work/backup_log.txt")" 0

sql -e 'DROP DATABASE shop; DROP DATABASE shop_old; DROP USER backup_test'
echo "$bad failed"
exit $((bad > 0))
