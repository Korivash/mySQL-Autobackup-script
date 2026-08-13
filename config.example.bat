@echo off
:: ============================================================
:: MariaDB Backup - Configuration Template
:: ============================================================
:: 1. Copy this file and rename the copy to "config.bat"
:: 2. Edit the values below for your database
:: 3. Never commit your real config.bat to GitHub (it holds
::    your password) - it is already excluded via .gitignore
:: ============================================================

:: --- Connection settings ---
set DB_HOST=localhost
set DB_PORT=3306
set DB_USER=root
set DB_PASSWORD=yourpassword

:: Name of the database to back up.
:: Leave blank (set DB_NAME=) to back up ALL databases on the server.
set DB_NAME=your_database_name

:: --- Backup settings ---
:: Folder where .sql backup files are saved
set BACKUP_DIR=%~dp0backup files

:: How many days of backups to keep. Set to 0 to keep everything.
set RETENTION_DAYS=7

:: Set to 1 to zip each backup with 7-Zip, or 0 to leave as plain .sql
set COMPRESS=0
set SEVENZIP_PATH="C:\Program Files\7-Zip\7z.exe"

:: --- Tool paths ---
:: If mysqldump.exe / mariadb-dump.exe is on your PATH, leave this as is.
:: Otherwise point it at the full path, e.g.:
:: set MYSQLDUMP_PATH="C:\Program Files\MariaDB 11.4\bin\mysqldump.exe"
set MYSQLDUMP_PATH=mysqldump

:: If mysqldump/mariadb-dump can't be found (bad MYSQLDUMP_PATH, not on
:: PATH, not in a common MariaDB/MySQL install folder), the script will
:: try to install a portable MariaDB client via Chocolatey (bootstrapping
:: Chocolatey itself if needed). Set to 0 to disable and fail instead.
:: Requires an elevated (Administrator) shell and internet access.
set MYSQLDUMP_AUTOINSTALL=1
