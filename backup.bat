@echo off
rem Delayed expansion stays off: with it on, a password containing "!" loses characters.
setlocal DisableDelayedExpansion
set "SCRIPT_DIR=%~dp0"
set "LOGFILE=%SCRIPT_DIR%backup_log.txt"
set "PS=powershell -NoProfile -ExecutionPolicy Bypass"

call :log "===== Backup run started ====="

if not exist "%SCRIPT_DIR%config.bat" (
    echo Copy config.example.bat to config.bat and edit your settings first.
    call :log "ERROR: config.bat not found."
    exit /b 1
)
call "%SCRIPT_DIR%config.bat"

if not defined DB_HOST set "DB_HOST=localhost"
if not defined DB_PORT set "DB_PORT=3306"
if not defined MYSQLDUMP_PATH set "MYSQLDUMP_PATH=mysqldump"
if not defined MYSQLDUMP_AUTOINSTALL set "MYSQLDUMP_AUTOINSTALL=0"
if not defined BACKUP_DIR set "BACKUP_DIR=%SCRIPT_DIR%backup files"
if not defined RETENTION_DAYS set "RETENTION_DAYS=0"
if not defined SEVENZIP_PATH set "SEVENZIP_PATH=%ProgramFiles%\7-Zip\7z.exe"
set "MYSQLDUMP_PATH=%MYSQLDUMP_PATH:"=%"
set "SEVENZIP_PATH=%SEVENZIP_PATH:"=%"
set "BACKUP_DIR=%BACKUP_DIR:"=%"

if not exist "%BACKUP_DIR%\" mkdir "%BACKUP_DIR%"
if not exist "%BACKUP_DIR%\" (
    call :log "ERROR: could not create the backup folder %BACKUP_DIR%"
    exit /b 1
)

set "MYSQLDUMP_EXE="
for /f "delims=" %%P in ('%PS% -File "%SCRIPT_DIR%resolve-mysqldump.ps1" -MysqldumpPath "%MYSQLDUMP_PATH%" -AutoInstall "%MYSQLDUMP_AUTOINSTALL%" -LogFile "%LOGFILE%"') do set "MYSQLDUMP_EXE=%%P"
if not defined MYSQLDUMP_EXE (
    call :log "ERROR: mysqldump/mariadb-dump could not be found. Set MYSQLDUMP_PATH in config.bat."
    exit /b 1
)
call :log "Using %MYSQLDUMP_EXE%"

set "TIMESTAMP="
for /f %%T in ('%PS% -Command "Get-Date -Format yyyy-MM-dd_HH-mm-ss"') do set "TIMESTAMP=%%T"
if not defined TIMESTAMP (
    call :log "ERROR: could not read the date from PowerShell."
    exit /b 1
)

if defined DB_NAME (
    set "PREFIX=%DB_NAME%"
    set DUMP_TARGET=--databases "%DB_NAME%"
) else (
    set "PREFIX=all_databases"
    set "DUMP_TARGET=--all-databases"
)
set "OUTFILE=%BACKUP_DIR%\%PREFIX%_%TIMESTAMP%.sql"
call :log "Backing up to %OUTFILE%"

rem With GTIDs in it, a dump cannot be restored on the server it came from.
set "GTID_OPTION="
"%MYSQLDUMP_EXE%" --no-defaults --help 2>nul | findstr /c:"--set-gtid-purged" >nul && set "GTID_OPTION=--set-gtid-purged=OFF"

set "DUMP_STDERR=%TEMP%\backup_stderr_%RANDOM%%RANDOM%.txt"
set "MYSQL_PWD=%DB_PASSWORD%"
"%MYSQLDUMP_EXE%" -h "%DB_HOST%" -P "%DB_PORT%" -u "%DB_USER%" --single-transaction --routines --triggers --events %GTID_OPTION% %DUMP_TARGET% > "%OUTFILE%.part" 2> "%DUMP_STDERR%"
set "DUMP_RESULT=%ERRORLEVEL%"
set "MYSQL_PWD="

for %%A in ("%DUMP_STDERR%") do if %%~zA gtr 0 (
    type "%DUMP_STDERR%"
    type "%DUMP_STDERR%" >> "%LOGFILE%"
)
del "%DUMP_STDERR%" 2>nul

set "DUMP_SIZE=0"
for %%A in ("%OUTFILE%.part") do set "DUMP_SIZE=%%~zA"
if "%DUMP_SIZE%"=="0" set "DUMP_RESULT=empty file"
if not "%DUMP_RESULT%"=="0" (
    del "%OUTFILE%.part" 2>nul
    call :log "BACKUP FAILED (mysqldump result: %DUMP_RESULT%). Old backups were left alone."
    exit /b 1
)
move /y "%OUTFILE%.part" "%OUTFILE%" >nul
if errorlevel 1 (
    call :log "BACKUP FAILED: could not write %OUTFILE%"
    exit /b 1
)

if not "%COMPRESS%"=="1" goto cleanup
if not exist "%SEVENZIP_PATH%" (
    call :log "WARNING: 7-Zip not found at %SEVENZIP_PATH%, keeping the plain .sql file."
    goto cleanup
)
"%SEVENZIP_PATH%" a -tzip "%OUTFILE%.zip" "%OUTFILE%" >nul
if errorlevel 1 (
    del "%OUTFILE%.zip" 2>nul
    call :log "WARNING: 7-Zip failed, keeping the plain .sql file."
    goto cleanup
)
del "%OUTFILE%"
set "OUTFILE=%OUTFILE%.zip"

:cleanup
if not "%RETENTION_DAYS%"=="0" (
    for /f "delims=" %%D in ('%PS% -File "%SCRIPT_DIR%remove-old-backups.ps1" -Folder "%BACKUP_DIR%\." -Name "%PREFIX%" -Days "%RETENTION_DAYS%" -Keep "%PREFIX%_%TIMESTAMP%"') do call :log "%%D"
)

call :log "Backup finished: %OUTFILE%"
exit /b 0

:log
echo %~1
>> "%LOGFILE%" echo [%date% %time%] %~1
exit /b 0
