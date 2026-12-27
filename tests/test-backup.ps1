# Runs backup.bat against a stand-in for mysqldump, so no database is needed.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$work = Join-Path $env:TEMP "backup test $(Get-Random)"
New-Item -ItemType Directory $work | Out-Null
Copy-Item "$repo\backup.bat", "$repo\*.ps1" $work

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
set "BACKUP_DIR=%~dp0my backups\"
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
$left = @(Get-ChildItem "$work\my backups")
Check 'an empty DB_NAME dumps everything' ($code -eq 0 -and @($left.Name -like 'all_databases_*').Count -eq 1)
Check 'backups of another database stay' ($left.Count -eq 2 -and $left.Name -contains $first.Name)

$foreign = 'holiday.sql', 'shop.sql', 'shop_2026-01-03.sql', 'shop_20260301_030000.sql', 'shop_copy_2026-01-01_03-00-00.sql', 'shop_old_2026-01-01_03-00-00.sql.zip', 'shop_2026-01-01_03-00-00.sql.bak', 'my shop_2026-01-01_03-00-00.sql'
$own = 'shop_2026-01-01_03-00-00.sql', 'shop_2026-01-02_03-00-00.sql.zip'
$young = 'shop_2026-01-04_03-00-00.sql'
foreach ($name in $foreign + $own + $young) { Set-Content "$work\my backups\$name" 'x'; (Get-Item "$work\my backups\$name").LastWriteTime = (Get-Date).AddDays(-30) }
(Get-Item "$work\my backups\$young").LastWriteTime = (Get-Date).AddDays(-3)
$code = Run 'broken'
$names = (Get-ChildItem "$work\my backups").Name
Check 'a failed dump deletes nothing' ($code -ne 0 -and -not ($own | Where-Object { $names -notcontains $_ }))
$code = Run 'shop'
$names = (Get-ChildItem "$work\my backups").Name
Check 'old backups are removed after a good one' ($code -eq 0 -and -not (($own + $first.Name) | Where-Object { $names -contains $_ }))
Check 'files with other names are never deleted' (-not ($foreign | Where-Object { $names -notcontains $_ }))
Check 'younger backups stay' ($names -contains $young)
Check 'the log names what was deleted' ((Get-Content -Raw "$work\backup_log.txt").Contains('Deleted shop_2026-01-01_03-00-00.sql'))

if (Test-Path "$env:ProgramFiles\7-Zip\7z.exe") {
    $code = Run 'zipped' 'set "COMPRESS=1"'
    Check 'backups can be zipped' ($code -eq 0 -and (Test-Path "$work\my backups\zipped_*.sql.zip") -and -not (Test-Path "$work\my backups\zipped_*.sql"))
}

$log = Get-Content -Raw "$work\backup_log.txt"
Check 'the password is not in the log' (-not $log.Contains('p&a!s'))

Remove-Item -Recurse -Force $work
exit $script:failed
