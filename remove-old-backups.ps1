# Prints the name of each backup it deletes. Only touches files named the way backup.bat names them.
param(
    [Parameter(Mandatory = $true)][string]$Folder,
    [Parameter(Mandatory = $true)][string]$Name,
    [Parameter(Mandatory = $true)][ValidateRange(1, 99999)][int]$Days,
    [string]$Keep
)
$pattern = '^' + [regex]::Escape($Name) + '_\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d\.sql(\.zip)?$'
$oldest = (Get-Date).AddDays(-$Days)
Get-ChildItem -LiteralPath $Folder -File |
    Where-Object { $_.Name -match $pattern -and $_.LastWriteTime -lt $oldest -and (-not $Keep -or -not $_.Name.StartsWith($Keep)) } |
    ForEach-Object {
        Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $_.FullName) { "WARNING: could not delete $($_.Name)" } else { "Deleted $($_.Name)" }
    }
