# Runs backup.bat against a stand-in for mysqldump, so no database is needed.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$work = Join-Path $env:TEMP "backup test $(Get-Random)"
New-Item -ItemType Directory $work | Out-Null
Copy-Item "$repo\backup.bat", "$repo\resolve-mysqldump.ps1" $work

Add-Type -OutputType ConsoleApplication -OutputAssembly "$work\fake dump.exe" -TypeDefinition @'
using System;
class Fake {
    static int Main(string[] args) {
        if (Array.IndexOf(args, "broken") >= 0) { Console.WriteLine("-- half a dump"); Console.Error.WriteLine("Access denied"); return 2; }
        Console.WriteLine("-- password: " + Environment.GetEnvironmentVariable("MYSQL_PWD"));
        Console.WriteLine("-- args: " + string.Join("|", args));
        return 0;
    }
}
'@

$script:failed = 0
function Check($name, $ok) {
    if ($ok) { "ok    $name" } else { "FAIL  $name"; $script:failed++ }
}
function Run($database, $extra = '') {
    @"
@echo off
set "DB_USER=root"
set "DB_PASSWORD=p&a!s^s w%%rd"
set "DB_NAME=$database"
set "BACKUP_DIR=%~dp0my backups"
set "RETENTION_DAYS=7"
set "MYSQLDUMP_AUTOINSTALL=0"
set "MYSQLDUMP_PATH=%~dp0fake dump.exe"
$extra
"@ | Set-Content -Encoding ascii "$work\config.bat"
    cmd /c "`"$work\backup.bat`"" | Out-Null
    $LASTEXITCODE
}

$code = Run 'shop'
$first = Get-ChildItem "$work\my backups\*.sql"
Check 'a backup is written' ($code -eq 0 -and $first.Count -eq 1)
Check 'the file name has the date' ($first.Name -match '^shop_\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d\.sql$')
$text = Get-Content -Raw $first.FullName
Check 'special characters in the password survive' ($text.Contains('p&a!s^s w%rd'))
Check 'only the wanted database is dumped' ($text.Contains('--databases|shop'))

$first.LastWriteTime = (Get-Date).AddDays(-30)
$code = Run 'broken'
$left = Get-ChildItem "$work\my backups"
Check 'a failed dump returns an error' ($code -ne 0)
Check 'a failed dump leaves no file and deletes no old backup' ($left.Count -eq 1 -and $left.Name -eq $first.Name)

$code = Run ''
$left = Get-ChildItem "$work\my backups"
Check 'an empty DB_NAME dumps everything' ($code -eq 0 -and $left.Name -like 'all_databases_*')
Check 'old backups are removed after a good one' (@($left).Count -eq 1)

if (Test-Path "$env:ProgramFiles\7-Zip\7z.exe") {
    $code = Run 'zipped' 'set "COMPRESS=1"'
    Check 'backups can be zipped' ($code -eq 0 -and (Test-Path "$work\my backups\zipped_*.sql.zip") -and -not (Test-Path "$work\my backups\zipped_*.sql"))
}

$log = Get-Content -Raw "$work\backup_log.txt"
Check 'the password is not in the log' (-not $log.Contains('p&a!s'))

Remove-Item -Recurse -Force $work
exit $script:failed
