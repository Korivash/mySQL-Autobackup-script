@echo off
rem Copy this file to config.bat and edit the copy. config.bat is ignored by git.
rem Keep the quotes: they protect passwords with characters like & or !
rem A percent sign in a password has to be written twice: %%

set "DB_HOST=localhost"
set "DB_PORT=3306"
set "DB_USER=root"
set "DB_PASSWORD=yourpassword"

rem Leave empty to back up every database on the server.
set "DB_NAME=your_database_name"

set "BACKUP_DIR=%~dp0backup files"

rem Backups older than this many days are deleted. 0 keeps everything.
set "RETENTION_DAYS=7"

rem 1 = zip each backup with 7-Zip
set "COMPRESS=0"
set "SEVENZIP_PATH=C:\Program Files\7-Zip\7z.exe"

rem Only needed if mysqldump is not found by itself, for example:
rem set "MYSQLDUMP_PATH=C:\Program Files\MariaDB 11.8\bin\mariadb-dump.exe"
set "MYSQLDUMP_PATH=mysqldump"

rem 1 = if mysqldump is missing, install Chocolatey and its mariadb.portable package.
rem Needs an Administrator window and internet access.
set "MYSQLDUMP_AUTOINSTALL=1"
