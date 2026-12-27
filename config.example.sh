# shellcheck shell=bash disable=SC2034
# Copy this file to config.sh and edit the copy. The user and the password go into login.cnf.

DB_HOST='localhost'
# Leave empty to use the socket or port your database normally uses.
DB_PORT=''

# Leave empty to back up every database on the server.
DB_NAME='your_database_name'

BACKUP_DIR="$SCRIPT_DIR/backup files"

# Backups older than this many days are deleted. 0 keeps everything.
RETENTION_DAYS=7

# 1 = compress each backup with gzip
COMPRESS=0

# Only needed if it is not found by itself, for example /opt/mariadb/bin/mariadb-dump
MYSQLDUMP_PATH=''
