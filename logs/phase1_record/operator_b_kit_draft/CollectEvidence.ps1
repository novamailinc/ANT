# Collect public evidence for Operator B, Phase 1 ANT validation.
# Regtest only. This script prints public values only: operating
# system, architecture, version output, a redacted config summary,
# peer count, block height, and the public identity key.
# It never reads or prints seed words, private keys, macaroons,
# TLS private keys, cookie contents, or wallet passwords.
# It refuses to run if a mainnet setting is found in the config.
# It deletes nothing and changes nothing.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Base,

    [string]$Antcli = "",

    [string]$BitcoinCli = "",

    [string]$Network = "regtest"
)

$ErrorActionPreference = "Stop"

if ($Network -eq "mainnet" -or $Network -eq "main") {
    Write-Host "REFUSED: mainnet is never allowed in Phase 1. Regtest only."
    exit 2
}
if ($Network -ne "regtest") {
    Write-Host "REFUSED: network '$Network' is not allowed. Regtest only."
    exit 2
}

$BtcConf = Join-Path $Base "bitcoin\bitcoin.conf"
$AntConf = Join-Path $Base "ant\ant.conf"

foreach ($Conf in @($BtcConf, $AntConf)) {
    if (-not (Test-Path -LiteralPath $Conf)) {
        Write-Host "REFUSED: config file not found: $Conf"
        Write-Host "Run PrepareOperatorB.ps1 first, then collect evidence."
        exit 4
    }
}

# Refuse loudly if any mainnet setting slipped into either config.
$AntConfText = Get-Content -LiteralPath $AntConf -Raw
$BtcConfText = Get-Content -LiteralPath $BtcConf -Raw
if ($AntConfText -match "bitcoin\.mainnet\s*=\s*true" -or
    $BtcConfText -match "(?m)^\s*chain\s*=\s*main" -or
    $BtcConfText -match "(?m)^\s*mainnet\s*=\s*1") {
    Write-Host "REFUSED: a mainnet setting was found in the config files."
    Write-Host "Stop the nodes, do not continue, and report this to Nova."
    exit 3
}

$OsInfo = Get-CimInstance Win32_OperatingSystem
Write-Host "Operator B evidence, Phase 1 ANT independent host validation"
Write-Host "Collected at UTC: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss'))"
Write-Host "Operating system: $($OsInfo.Caption) $($OsInfo.Version)"
Write-Host "Architecture: $env:PROCESSOR_ARCHITECTURE"
Write-Host "Base directory: $Base"
Write-Host "Network: regtest only"
Write-Host ""

Write-Host "Directory check, names only, no file contents:"
foreach ($Dir in @("bitcoin", "ant", "bin", "evidence")) {
    $Path = Join-Path $Base $Dir
    if (Test-Path -LiteralPath $Path) {
        Write-Host "Present: $Path"
    } else {
        Write-Host "Missing: $Path"
    }
}
Write-Host ""

# Redacted config summary. Any line that could carry a secret value
# is dropped before printing. Cookie paths are fine to show because
# a path is not a secret. Cookie contents are never read.
$SecretPattern = "password|macaroon|seedwords|seed_words|private|tlskey|rpcuser|rpcpass"

Write-Host "Bitcoin Core config summary, secret lines removed:"
Get-Content -LiteralPath $BtcConf |
    Where-Object { $_ -notmatch $SecretPattern } |
    Where-Object { $_ -notmatch "^\s*#" } |
    Where-Object { $_ -notmatch "^\s*$" } |
    ForEach-Object { Write-Host $_ }
Write-Host ""

Write-Host "ANT config summary, secret lines removed:"
Get-Content -LiteralPath $AntConf |
    Where-Object { $_ -notmatch $SecretPattern } |
    Where-Object { $_ -notmatch "^\s*;" } |
    Where-Object { $_ -notmatch "^\s*$" } |
    ForEach-Object { Write-Host $_ }
Write-Host ""

Write-Host "Leftover placeholders needing real values:"
$Placeholders = Select-String -Path $BtcConf, $AntConf -Pattern "REPLACE_ME"
if ($Placeholders) {
    $Placeholders | ForEach-Object { Write-Host "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }
} else {
    Write-Host "None."
}
Write-Host ""

if ($BitcoinCli -ne "" -and (Test-Path -LiteralPath $BitcoinCli)) {
    Write-Host "Bitcoin Core version:"
    try {
        & $BitcoinCli --version | Select-Object -First 2 | ForEach-Object { Write-Host $_ }
    } catch {
        Write-Host "Version command failed."
    }
    Write-Host "Bitcoin Core chain and height:"
    try {
        & $BitcoinCli "-datadir=$(Join-Path $Base 'bitcoin')" -regtest getblockchaininfo |
            Select-String -Pattern '"chain"|"blocks"|"headers"' |
            ForEach-Object { Write-Host $_.Line.Trim() }
    } catch {
        Write-Host "Bitcoin Core not reachable on loopback RPC yet."
    }
    Write-Host "Bitcoin Core peer count:"
    try {
        $PeerInfo = & $BitcoinCli "-datadir=$(Join-Path $Base 'bitcoin')" -regtest getpeerinfo
        $PeerCount = ($PeerInfo | Select-String -Pattern '"id"').Count
        Write-Host $PeerCount
    } catch {
        Write-Host "0"
    }
    Write-Host ""
}

if ($Antcli -ne "" -and (Test-Path -LiteralPath $Antcli)) {
    Write-Host "ANT version:"
    try {
        & $Antcli --version | Select-Object -First 2 | ForEach-Object { Write-Host $_ }
    } catch {
        Write-Host "Version command failed."
    }
    Write-Host "ANT public identity and state, public values only:"
    try {
        & $Antcli "--antdir=$(Join-Path $Base 'ant')" --network=regtest --rpcserver=127.0.0.1:11009 getinfo |
            Select-String -Pattern '"version"|"commit_hash"|"identity_pubkey"|"alias"|"block_height"|"synced_to_chain"|"num_peers"|"num_active_channels"' |
            ForEach-Object { Write-Host $_.Line.Trim() }
    } catch {
        Write-Host "ANT not reachable on loopback gRPC yet, or wallet still locked."
    }
    Write-Host ""
}

Write-Host "Evidence complete. This output contains public values only."
Write-Host "Read it yourself before sending. It must never contain seed"
Write-Host "words, private keys, macaroons, TLS private keys, cookie"
Write-Host "contents, or your wallet password."
