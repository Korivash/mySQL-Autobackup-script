# Resolves the path to mysqldump.exe / mariadb-dump.exe, installing a
# portable MariaDB client via Chocolatey as a last resort if AutoInstall
# is enabled. Prints ONLY the resolved exe path to stdout on success
# (so backup.bat can capture it with a plain `for /f`); everything else
# is progress/diagnostic detail written to -LogFile and to stderr.
param(
    [string]$MysqldumpPath = "mysqldump",
    [string]$LogFile,
    [string]$AutoInstall = "1"
)

function Write-Log {
    param([string]$Message)
    $line = "[{0}] {1}" -f (Get-Date -Format "ddd MM/dd/yyyy HH:mm:ss.ff"), $Message
    if ($LogFile) { Add-Content -Path $LogFile -Value $line }
    [Console]::Error.WriteLine($line)
}

$candidate = $MysqldumpPath.Trim('"')

if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
    Write-Log "Found mysqldump via MYSQLDUMP_PATH: $candidate"
    Write-Output $candidate
    exit 0
}
if ($candidate -and $candidate -ne "mysqldump") {
    Write-Log "MYSQLDUMP_PATH ($candidate) does not exist, searching elsewhere..."
}

foreach ($name in @("mysqldump.exe", "mariadb-dump.exe")) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) {
        Write-Log "Found $name on PATH: $($cmd.Source)"
        Write-Output $cmd.Source
        exit 0
    }
}

Write-Log "mysqldump not found via config or PATH, searching common install locations..."
$searchRoots = @(
    "$Env:ProgramFiles\MariaDB*",
    "${Env:ProgramFiles(x86)}\MariaDB*",
    "$Env:ProgramFiles\MySQL\MySQL Server*",
    "$Env:ProgramData\chocolatey\lib\mariadb.portable\tools"
)
foreach ($root in $searchRoots) {
    $dirs = Get-Item -Path $root -ErrorAction SilentlyContinue
    foreach ($dir in $dirs) {
        $found = Get-ChildItem -Path $dir.FullName -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq "mysqldump.exe" -or $_.Name -eq "mariadb-dump.exe" } |
            Select-Object -First 1
        if ($found) {
            Write-Log "Found mysqldump at $($found.FullName)"
            Write-Output $found.FullName
            exit 0
        }
    }
}

if ($AutoInstall -ne "1") {
    Write-Log "MYSQLDUMP_AUTOINSTALL is disabled, not attempting to install mysqldump."
    exit 1
}

Write-Log "Attempting to auto-install mysqldump via Chocolatey (mariadb.portable)..."
$choco = Get-Command choco -ErrorAction SilentlyContinue
if (-not $choco) {
    Write-Log "Chocolatey not found, attempting to install it..."
    try {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        $installOutput = Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1')) 2>&1 | Out-String
        if ($LogFile) { Add-Content -Path $LogFile -Value $installOutput }
        $Env:Path = "$Env:Path;$Env:ProgramData\chocolatey\bin"
        $choco = Get-Command choco -ErrorAction SilentlyContinue
    } catch {
        Write-Log "ERROR installing Chocolatey: $($_.Exception.Message)"
    }
    if (-not $choco) {
        Write-Log "ERROR: Failed to install Chocolatey. Auto-install of mysqldump aborted (is this an elevated/Administrator shell, and is there internet access?)."
        exit 1
    }
    Write-Log "Chocolatey installed successfully."
}

Write-Log "Running: choco install mariadb.portable -y"
$chocoOutput = & $choco.Source install mariadb.portable -y --no-progress 2>&1 | Out-String
if ($LogFile) { Add-Content -Path $LogFile -Value $chocoOutput }
if ($LASTEXITCODE -ne 0) {
    Write-Log "ERROR: choco install mariadb.portable failed (exit $LASTEXITCODE). See log above for the Chocolatey output."
    exit 1
}

$found = Get-ChildItem -Path "$Env:ProgramData\chocolatey\lib\mariadb.portable\tools" -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -eq "mysqldump.exe" -or $_.Name -eq "mariadb-dump.exe" } |
    Select-Object -First 1
if (-not $found) {
    Write-Log "ERROR: mariadb.portable installed but mysqldump/mariadb-dump.exe could not be located under $Env:ProgramData\chocolatey\lib\mariadb.portable\tools."
    exit 1
}

Write-Log "Installed mysqldump successfully: $($found.FullName)"
Write-Output $found.FullName
exit 0
