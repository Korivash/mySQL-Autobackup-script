@echo off
setlocal enabledelayedexpansion
set SCRIPT_DIR=%~dp0
set LOGFILE=%SCRIPT_DIR%backup_log.txt

echo [%date% %time%] ===== Backup run started ===== >> "%LOGFILE%"

:: ---------------------------------------------------------------
:: Load configuration
:: ---------------------------------------------------------------
if not exist "%SCRIPT_DIR%config.bat" (
    echo ERROR: config.bat not found.
    echo Copy config.example.bat to config.bat and edit your settings first.
    echo [%date% %time%] ERROR: config.bat not found. >> "%LOGFILE%"
    exit /b 1
)
call "%SCRIPT_DIR%config.bat"
echo [%date% %time%] Config loaded from config.bat >> "%LOGFILE%"

if not defined MYSQLDUMP_PATH set MYSQLDUMP_PATH=mysqldump
if not defined MYSQLDUMP_AUTOINSTALL set MYSQLDUMP_AUTOINSTALL=1
if not defined BACKUP_DIR set BACKUP_DIR=%SCRIPT_DIR%backup files
if not defined RETENTION_DAYS set RETENTION_DAYS=0

if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

echo [%date% %time%] DB_HOST=%DB_HOST% DB_PORT=%DB_PORT% DB_USER=%DB_USER% DB_NAME=%DB_NAME% >> "%LOGFILE%"

:: ---------------------------------------------------------------
:: Resolve mysqldump.exe / mariadb-dump.exe, installing it via
:: Chocolatey if it can't be found anywhere (see resolve-mysqldump.ps1).
:: The heavy lifting is done in PowerShell rather than batch: cmd.exe's
:: parser has known bugs with CALL/GOTO inside nested () blocks that
:: caused earlier versions of this script to run steps out of order,
:: so keep this file's own control flow as flat as the original.
:: ---------------------------------------------------------------
set "MYSQLDUMP_PATH_CLEAN=%MYSQLDUMP_PATH:"=%"
echo Resolving mysqldump...
set MYSQLDUMP_EXE=
for /f "delims=" %%P in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%resolve-mysqldump.ps1" -MysqldumpPath "%MYSQLDUMP_PATH_CLEAN%" -AutoInstall %MYSQLDUMP_AUTOINSTALL% -LogFile "%LOGFILE%"') do set MYSQLDUMP_EXE=%%P

if "%MYSQLDUMP_EXE%"=="" (
    echo ERROR: mysqldump/mariadb-dump could not be found or installed.
    echo See "%LOGFILE%" for details, or set MYSQLDUMP_PATH in config.bat manually.
    echo [%date% %time%] ERROR: mysqldump/mariadb-dump could not be found or installed. >> "%LOGFILE%"
    exit /b 1
)
echo Using mysqldump: %MYSQLDUMP_EXE%
echo [%date% %time%] Using mysqldump: %MYSQLDUMP_EXE% >> "%LOGFILE%"

:: ---------------------------------------------------------------
:: Build a sortable timestamp: YYYY-MM-DD_HH-MM-SS
:: ---------------------------------------------------------------
for /f "skip=1" %%x in ('wmic os get localdatetime') do if not defined RAWDATETIME set RAWDATETIME=%%x
set TIMESTAMP=%RAWDATETIME:~0,4%-%RAWDATETIME:~4,2%-%RAWDATETIME:~6,2%_%RAWDATETIME:~8,2%-%RAWDATETIME:~10,2%-%RAWDATETIME:~12,2%

:: ---------------------------------------------------------------
:: Run the dump
:: Password is passed via MYSQL_PWD so it doesn't show up in the
:: process command line (visible via tasklist / ps).
:: stderr is captured separately so real errors end up in the log.
:: ---------------------------------------------------------------
set MYSQL_PWD=%DB_PASSWORD%
set "DUMP_STDERR=%TEMP%\backup_stderr_%RANDOM%.txt"

if "%DB_NAME%"=="" (
    set OUTFILE=%BACKUP_DIR%\all_databases_%TIMESTAMP%.sql
    echo Backing up ALL databases to "!OUTFILE!" ...
    echo [%date% %time%] Backing up ALL databases to !OUTFILE! ... >> "%LOGFILE%"
    "%MYSQLDUMP_EXE%" -h %DB_HOST% -P %DB_PORT% -u %DB_USER% --all-databases --routines --triggers --events > "!OUTFILE!" 2>"!DUMP_STDERR!"
) else (
    set OUTFILE=%BACKUP_DIR%\%DB_NAME%_%TIMESTAMP%.sql
    echo Backing up database "%DB_NAME%" to "!OUTFILE!" ...
    echo [%date% %time%] Backing up database %DB_NAME% to !OUTFILE! ... >> "%LOGFILE%"
    "%MYSQLDUMP_EXE%" -h %DB_HOST% -P %DB_PORT% -u %DB_USER% --databases %DB_NAME% --routines --triggers --events > "!OUTFILE!" 2>"!DUMP_STDERR!"
)

set DUMP_RESULT=%errorlevel%
set MYSQL_PWD=

if exist "!DUMP_STDERR!" (
    for %%A in ("!DUMP_STDERR!") do if %%~zA gtr 0 (
        echo [%date% %time%] mysqldump output: >> "%LOGFILE%"
        type "!DUMP_STDERR!" >> "%LOGFILE%"
    )
    del "!DUMP_STDERR!" 2>nul
)

if not %DUMP_RESULT%==0 (
    echo BACKUP FAILED - check DB_HOST/DB_USER/DB_PASSWORD and MYSQLDUMP_PATH in config.bat.
    echo [%date% %time%] BACKUP FAILED - mysqldump exit code %DUMP_RESULT% >> "%LOGFILE%"
    exit /b 1
)

echo Backup completed successfully.
echo [%date% %time%] Backup completed successfully. >> "%LOGFILE%"

:: ---------------------------------------------------------------
:: Optional compression
:: ---------------------------------------------------------------
if "%COMPRESS%"=="1" (
    if exist %SEVENZIP_PATH% (
        %SEVENZIP_PATH% a -tzip "!OUTFILE!.zip" "!OUTFILE!" >nul
        if exist "!OUTFILE!.zip" (
            del "!OUTFILE!"
            set OUTFILE=!OUTFILE!.zip
            echo Compressed to "!OUTFILE!"
            echo [%date% %time%] Compressed to !OUTFILE! >> "%LOGFILE%"
        )
    ) else (
        echo WARNING: 7-Zip not found at %SEVENZIP_PATH%, skipping compression.
        echo [%date% %time%] WARNING: 7-Zip not found at %SEVENZIP_PATH%, skipping compression. >> "%LOGFILE%"
    )
)

:: ---------------------------------------------------------------
:: Delete backups older than RETENTION_DAYS
:: ---------------------------------------------------------------
if not "%RETENTION_DAYS%"=="0" (
    echo Removing backups older than %RETENTION_DAYS% days...
    echo [%date% %time%] Removing backups older than %RETENTION_DAYS% days... >> "%LOGFILE%"
    forfiles /p "%BACKUP_DIR%" /m *.sql* /d -%RETENTION_DAYS% /c "cmd /c del @path" 2>nul
)

echo [%date% %time%] OK !OUTFILE! >> "%LOGFILE%"
echo [%date% %time%] ===== Backup run finished ===== >> "%LOGFILE%"
endlocal
