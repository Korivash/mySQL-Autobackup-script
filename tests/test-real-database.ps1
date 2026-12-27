# Starts a throwaway MySQL server in the temporary folder, backs it up with backup.bat, restores and compares.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$bin = Get-Item "$env:ProgramFiles\MySQL\MySQL Server*\bin" | Select-Object -Last 1 -ExpandProperty FullName
if (-not $bin) { 'MySQL server is not installed here'; exit 1 }
$work = Join-Path $env:TEMP "backup-real-$(Get-Random)"
New-Item -ItemType Directory $work | Out-Null
Copy-Item "$repo\backup.bat", "$repo\resolve-mysqldump.ps1" $work
$port = 33999
$failed = 0

function Sql($text) {
    $text | & "$bin\mysql.exe" --no-defaults -h 127.0.0.1 -P $port -u root -N
    if ($LASTEXITCODE) { throw 'mysql failed' }
}
function Fingerprint {
    (Sql 'SELECT id, HEX(name), price FROM shop.fruit ORDER BY id; CALL shop.total(); SHOW CREATE TABLE shop.fruit; SHOW CREATE VIEW shop.cheap;') -join "`n"
}
function Check($name, $ok) {
    if ($ok) { "ok    $name" } else { "FAIL  $name"; $script:failed++ }
}

& "$bin\mysqld.exe" --no-defaults --initialize-insecure "--datadir=$work\data"
$server = Start-Process "$bin\mysqld.exe" -ArgumentList '--no-defaults', "--datadir=$work\data", "--port=$port", '--bind-address=127.0.0.1', '--mysqlx=0' -PassThru -WindowStyle Hidden
try {
    $ErrorActionPreference = 'Continue'
    foreach ($try in 1..60) {
        & "$bin\mysqladmin.exe" --no-defaults -h 127.0.0.1 -P $port -u root ping *> $null
        if (-not $LASTEXITCODE) { break }
        Start-Sleep 1
    }
    Sql @'
CREATE DATABASE shop; USE shop;
CREATE TABLE fruit (id INT PRIMARY KEY, name VARCHAR(80) CHARACTER SET utf8mb4, price DECIMAL(6,2));
INSERT INTO fruit VALUES (1, X'C384706665C3BC', 0.50), (2, 'it''s "pear"', 1.20);
CREATE VIEW cheap AS SELECT name FROM fruit WHERE price < 1;
CREATE PROCEDURE total() SELECT SUM(price) FROM fruit;
CREATE USER backup IDENTIFIED BY 'p&a!s w%rd';
GRANT SELECT, SHOW VIEW, TRIGGER, EVENT, LOCK TABLES, PROCESS, SHOW_ROUTINE ON *.* TO backup;
'@
    $before = Fingerprint
    @"
@echo off
set "DB_HOST=127.0.0.1"
set "DB_PORT=$port"
set "DB_USER=backup"
set "DB_PASSWORD=p&a!s w%%rd"
set "DB_NAME=shop"
set "MYSQLDUMP_PATH=$bin\mysqldump.exe"
"@ | Set-Content -Encoding ascii "$work\config.bat"
    cmd /c "$work\backup.bat" | ForEach-Object { "      | $_" }
    $dump = @(Get-ChildItem "$work\backup files\shop_*.sql")
    Check 'a real database is backed up' ($dump.Count -eq 1)
    Sql 'DROP DATABASE shop;'
    cmd /c "`"$bin\mysql.exe`" --no-defaults -h 127.0.0.1 -P $port -u root < `"$($dump[0].FullName)`""
    Check 'restored: everything is the same' ($before -and (Fingerprint) -ceq $before)
} finally {
    Stop-Process -Id $server.Id -Force
}
exit $failed
