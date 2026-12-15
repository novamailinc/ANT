# Prepare fresh independent data directories and config files for
# Operator B, Phase 1 ANT validation. Regtest only.
# Safety rules built into this script:
# 1. Any network other than regtest is refused, mainnet included.
# 2. An existing base directory is refused. Nothing is overwritten.
# 3. Nothing is ever deleted by this script.
# 4. Private services bind to loopback only in the generated config.
# 5. No secret is generated, printed, or stored by this script.
#    Bitcoin Core cookie authentication is used instead of a password.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Base,

    [string]$Network = "regtest",

    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

# Rule 1: regtest only, mainnet refused by name.
if ($Network -eq "mainnet" -or $Network -eq "main") {
    Write-Host "REFUSED: mainnet is never allowed in Phase 1. Regtest only."
    exit 2
}
if ($Network -ne "regtest") {
    Write-Host "REFUSED: network '$Network' is not allowed. Regtest only."
    exit 2
}

# Rule 2: never overwrite. An existing base path stops the script,
# dry run included.
if (Test-Path -LiteralPath $Base) {
    Write-Host "REFUSED: base path already exists: $Base"
    Write-Host "Nothing was changed. Pick a new empty base path, or report"
    Write-Host "this refusal to Nova. Do not delete an existing wallet."
    exit 3
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BtcTemplate = Join-Path $ScriptDir "bitcoin_regtest_operator_b.conf"
$AntTemplate = Join-Path $ScriptDir "ant_operator_b.conf"

foreach ($Template in @($BtcTemplate, $AntTemplate)) {
    if (-not (Test-Path -LiteralPath $Template)) {
        Write-Host "REFUSED: config template not found beside this script: $Template"
        Write-Host "Keep the kit files together in one folder and run again."
        exit 4
    }
}

# Resolve the base to an absolute path for config substitution,
# without creating anything yet. Forward slashes are used inside
# the ANT config because ANT accepts them on Windows.
$BaseAbs = [System.IO.Path]::GetFullPath($Base)
$BaseForConfig = $BaseAbs -replace "\\", "/"

Write-Host "Operator B preparation plan"
Write-Host "Network: regtest only"
Write-Host "Base directory: $BaseAbs"
Write-Host "Will create: $BaseAbs\bitcoin"
Write-Host "Will create: $BaseAbs\ant"
Write-Host "Will create: $BaseAbs\bin"
Write-Host "Will create: $BaseAbs\evidence"
Write-Host "Will write: $BaseAbs\bitcoin\bitcoin.conf"
Write-Host "Will write: $BaseAbs\ant\ant.conf"
Write-Host "Private services in generated config: loopback only"
Write-Host "Bitcoin Core RPC 127.0.0.1:18443, ZMQ 127.0.0.1:28332 and 127.0.0.1:28333"
Write-Host "ANT gRPC 127.0.0.1:11009, ANT REST 127.0.0.1:18080"
Write-Host "Peer ports for the other operator, chosen network option only:"
Write-Host "Bitcoin Core peer 18444, ANT peer 19735"

if ($DryRun) {
    Write-Host "Dry run only. Nothing was created."
    exit 0
}

foreach ($Dir in @("bitcoin", "ant", "bin", "evidence")) {
    New-Item -ItemType Directory -Path (Join-Path $BaseAbs $Dir) | Out-Null
}

$BtcConf = Join-Path $BaseAbs "bitcoin\bitcoin.conf"
$AntConf = Join-Path $BaseAbs "ant\ant.conf"

(Get-Content -LiteralPath $BtcTemplate -Raw) -replace "REPLACE_ME_BASE", $BaseForConfig |
    Set-Content -LiteralPath $BtcConf -Encoding ASCII
(Get-Content -LiteralPath $AntTemplate -Raw) -replace "REPLACE_ME_BASE", $BaseForConfig |
    Set-Content -LiteralPath $AntConf -Encoding ASCII

Write-Host "Created fresh directories and config files under $BaseAbs"
Write-Host ""
Write-Host "Placeholders still needing real values from Nova:"
$Placeholders = Select-String -Path $BtcConf, $AntConf -Pattern "REPLACE_ME"
if ($Placeholders) {
    $Placeholders | ForEach-Object { Write-Host "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }
} else {
    Write-Host "None."
}

Write-Host ""
Write-Host "Next steps:"
Write-Host "1. Read both config files and confirm regtest and loopback bindings."
Write-Host "2. Replace every REPLACE_ME placeholder with the value Nova gives you."
Write-Host "3. Start Bitcoin Core, then start ANT, then Operator A dials your PC."
Write-Host "4. Create your fresh wallet on this PC. Seed words go on paper only."
Write-Host "5. Run CollectEvidence.ps1 and send the output to Nova."
Write-Host "Never send seed words, private keys, macaroons, TLS private keys,"
Write-Host "or your wallet password to anyone."
