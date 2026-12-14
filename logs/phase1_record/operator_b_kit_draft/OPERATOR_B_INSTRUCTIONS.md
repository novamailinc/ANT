# Operator B Instructions, Phase 1 ANT Independent Host Validation

## 1. What this is

1. You are Operator B. Your physical PC runs Windows and is the second independent host in the Phase 1 validation of ANT, the AETHER network node software. Windows is the primary path. Start with WINDOWS_OPERATOR_B_PRIMARY.md, which holds the exact Windows checks, the PowerShell main path and the Windows firewall rules. Linux and macOS material in this document is secondary reference only.
2. Operator A runs on a separate host operated by Nova. The goal is proof that two independent operators can run ANT, connect directly to each other with no central server, complete a payment on regtest, verify it independently, and recover from failures.
3. Everything in this kit is regtest only. Regtest is a private local test chain. The coins have no value. Mainnet is refused by the software and by every script in this kit, and mainnet must never be attempted.
4. Your node must be fully independent. That means a fresh wallet created on your PC, a fresh identity key created on your PC, fresh databases created on your PC, and no copied files from Operator A.
5. Never send anyone your seed words, private keys, macaroons, TLS private key, or wallet password. Nobody in this project will ever ask for them. If anyone asks, refuse and report it. You only ever share public values: your public identity key, your reachable address, version output, and logs with secrets removed.
6. Fixed facts for this phase, do not change them:
   1. ANT repository: `novamailinc/ANT` on GitHub.
   2. Exact commit: `141f8d150564f72987ebf2b9591f3286dafc040a`.
   3. ANT version: 0.21.99 beta.
   4. Bitcoin Core version: 31.1.
   5. Network: regtest only. Invoice prefix on regtest is `antbcrt`.
   6. Go version for building from source: 1.27.5, taken from `go.mod` and the `Makefile` in the repository.
7. Measured PC update: Windows 10 Enterprise, WindowsVersion 2009, 64 bit, about 3.92 GiB memory, about 46.16 GB free on drive C. Memory is tight, so prebuilt Windows binaries in the kit binaries folder are the primary path for this PC. Source build sections below are secondary reference and audit material, not the plan for this machine. Follow WINDOWS_OPERATOR_B_PRIMARY.md first.

## 2. What to report back before you start

Send Nova the answers from `NETWORK_DECISION_WORKSHEET.md` first, because the network choice decides which address values go into your config files:

1. Your exact Windows version, build number and architecture from the checks in WINDOWS_OPERATOR_B_PRIMARY.md section 2. Architecture is measured, never assumed.
2. Your CPU architecture, for example x86 64 or ARM64, from step 3 below.
3. CPU model, RAM size, and free disk space. Regtest needs very little disk, under 2 GB, but building from source needs room for the Go toolchain and the repository.
4. Your network type: home broadband, mobile data, office network, or other.
5. Whether you can set up port forwarding on your router.
6. Whether a VPN overlay such as Tailscale or WireGuard is acceptable to you.
7. Your public IP address, only if you choose to share it. It is optional. The VPN overlay option works without sharing it.

## 3. Check your architecture

### 3.1 Windows

1. Open PowerShell and run:

```powershell
$env:PROCESSOR_ARCHITECTURE
[System.Environment]::Is64BitOperatingSystem
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version
Get-CimInstance Win32_Processor | Select-Object Name
Get-CimInstance Win32_ComputerSystem | Select-Object TotalPhysicalMemory
Get-PSDrive C
```

2. Expected output: `AMD64` means x86 64. `ARM64` means ARM64. The second command should print `True`.

### 3.2 Linux

1. Open a terminal and run:

```bash
uname -a
uname -m
cat /etc/os-release
nproc
free -h
df -h .
```

2. Expected output: `x86_64` means x86 64. `aarch64` means ARM64.

### 3.3 macOS

1. Open Terminal and run:

```bash
uname -a
uname -m
sw_vers
sysctl -n machdep.cpu.brand_string
sysctl -n hw.memsize
df -h .
```

2. Expected output: `x86_64` means Intel. `arm64` means Apple silicon.

## 4. Install Bitcoin Core 31.1 and verify the download

1. Download Bitcoin Core 31.1 only from the official site. The release page and the checksum file are:

```text
https://bitcoincore.org/en/releases/31.1/
https://bitcoincore.org/bin/bitcoin-core-31.1/SHA256SUMS
https://bitcoincore.org/bin/bitcoin-core-31.1/SHA256SUMS.asc
```

2. Pick the file that matches your operating system and architecture from step 3. Typical names look like the examples below. The exact name must match an entry in the `SHA256SUMS` file you download.

```text
bitcoin-31.1-win64.zip
bitcoin-31.1-x86_64-linux-gnu.tar.gz
bitcoin-31.1-aarch64-linux-gnu.tar.gz
bitcoin-31.1-arm64-apple-darwin.tar.gz
bitcoin-31.1-x86_64-apple-darwin.tar.gz
```

3. Verify the checksum before you unpack or run anything. The hash of your downloaded file must match the line for that file name in `SHA256SUMS` exactly. If it does not match, delete the file and download again. Never run a file whose checksum does not match.
4. Windows, in PowerShell, from the folder holding the download:

```powershell
Get-FileHash .\bitcoin-31.1-win64.zip -Algorithm SHA256
Select-String -Path .\SHA256SUMS -Pattern "win64"
```

5. Linux, from the folder holding the download:

```bash
sha256sum bitcoin-31.1-x86_64-linux-gnu.tar.gz
grep linux-gnu SHA256SUMS
```

6. macOS, from the folder holding the download:

```bash
shasum -a 256 bitcoin-31.1-arm64-apple-darwin.tar.gz
grep apple-darwin SHA256SUMS
```

7. Optional but recommended: verify the PGP signature on `SHA256SUMS.asc` against the Bitcoin Core release signing keys listed on the release page, using `gpg` on Linux or macOS, or Gpg4win on Windows. The checksum match in step 3 is the minimum. The signature check proves the checksum file itself is genuine.
8. Unpack the archive into a folder you control, for example `C:\ant_operator_b\bitcoin` on Windows or `~/ant_operator_b/bitcoin` on Linux and macOS. You need three programs from it: `bitcoind`, `bitcoin-cli`, and optionally `bitcoin-qt`, which this kit does not use.
9. Confirm the version. Expected output contains `Bitcoin Core version v31.1` or `Bitcoin Core Daemon version v31.1`:

```bash
bitcoind --version
bitcoin-cli --version
```

```powershell
.\bitcoind.exe --version
.\bitcoin-cli.exe --version
```

## 5. Install Go 1.27.5 if you build from source

1. Building from source is the preferred path for this phase, because the binary then carries the exact commit stamp and you can prove what you built.
2. Download Go 1.27.5 for your operating system and architecture from the official Go site, and verify its checksum the same way as in step 4:

```text
https://go.dev/dl/
```

3. Confirm the version. Expected output is `go version go1.27.5` followed by your operating system and architecture:

```bash
go version
```

```powershell
go version
```

4. If `go version` reports anything older than 1.27.5, stop and install 1.27.5. The repository `go.mod` requires it and the build will refuse older toolchains.
5. You also need Git. Confirm it and note the version:

```bash
git --version
```

```powershell
git --version
```

## 6. Clone ANT and check out the exact commit

1. Clone the repository and check out the exact commit. Do not build from a branch tip. Do not build from a fork.

```bash
git clone https://github.com/novamailinc/ANT.git
cd ANT
git checkout 141f8d150564f72987ebf2b9591f3286dafc040a
git rev-parse HEAD
git status --porcelain
```

```powershell
git clone https://github.com/novamailinc/ANT.git
Set-Location ANT
git checkout 141f8d150564f72987ebf2b9591f3286dafc040a
git rev-parse HEAD
git status --porcelain
```

2. Expected output: `git rev-parse HEAD` prints exactly `141f8d150564f72987ebf2b9591f3286dafc040a`. `git status --porcelain` prints nothing, meaning the tree is clean. If either differs, stop and report the output to Nova before building.

## 7. Build ant and antcli with the commit stamp

1. The build stamps the commit into the binary so the version output proves what you built. Run these commands from the repository root.
2. Linux and macOS:

```bash
mkdir -p ~/ant_operator_b/bin
go build -trimpath -ldflags "-X github.com/novamailinc/ant/build.Commit=141f8d150564f72987ebf2b9591f3286dafc040a" -o ~/ant_operator_b/bin/ant ./cmd/ant
go build -trimpath -ldflags "-X github.com/novamailinc/ant/build.Commit=141f8d150564f72987ebf2b9591f3286dafc040a" -o ~/ant_operator_b/bin/antcli ./cmd/antcli
```

3. Windows, in PowerShell, from the repository root:

```powershell
New-Item -ItemType Directory -Force C:\ant_operator_b\bin
go build -trimpath -ldflags "-X github.com/novamailinc/ant/build.Commit=141f8d150564f72987ebf2b9591f3286dafc040a" -o C:\ant_operator_b\bin\ant.exe ./cmd/ant
go build -trimpath -ldflags "-X github.com/novamailinc/ant/build.Commit=141f8d150564f72987ebf2b9591f3286dafc040a" -o C:\ant_operator_b\bin\antcli.exe ./cmd/antcli
```

4. The first build downloads dependencies and can take several minutes. That is normal. A build error is not normal. Save the full error text and send it to Nova.
5. Verify the version output. Expected output contains `version 0.21.99-beta` and `commit=141f8d150564f72987ebf2b9591f3286dafc040a`:

```bash
~/ant_operator_b/bin/ant --version
~/ant_operator_b/bin/antcli --version
```

```powershell
C:\ant_operator_b\bin\ant.exe --version
C:\ant_operator_b\bin\antcli.exe --version
```

6. Send Nova the exact version output lines. If the commit part is empty or different, stop and report it. Do not continue with an unstamped or wrongly stamped binary.

## 8. Create fresh independent data directories and config files

1. Use the helper script for this step. It creates fresh directories, writes both config files with private services bound to loopback only, refuses mainnet, and refuses to touch a directory that already exists. It never deletes anything.
2. Linux and macOS, from the folder holding this kit:

```bash
chmod +x prepare_operator_b.sh collect_evidence.sh
./prepare_operator_b.sh --dry-run --base ~/ant_operator_b
./prepare_operator_b.sh --base ~/ant_operator_b
```

3. Windows, in PowerShell, from the folder holding this kit:

```powershell
.\PrepareOperatorB.ps1 -DryRun -Base C:\ant_operator_b
.\PrepareOperatorB.ps1 -Base C:\ant_operator_b
```

4. The dry run prints the plan and creates nothing. Read it. Then run without the dry run flag to create the directories and config files.
5. If the script refuses because the base directory already exists, do not delete anything and do not force it. Pick a new empty base path, or report the refusal to Nova. A refusal here protects an existing wallet from being overwritten, and that protection is the point.
6. What the script creates:
   1. `bitcoin` data directory for Bitcoin Core, with `bitcoin.conf` inside it, copied from `bitcoin_regtest_operator_b.conf` in this kit.
   2. `ant` data directory for ANT, with `ant.conf` inside it, copied from `ant_operator_b.conf` in this kit.
   3. `evidence` directory where you save outputs you send back.
7. Read both generated config files before starting anything. Confirm these facts with your own eyes:
   1. Bitcoin Core config contains `regtest=1` and a `[regtest]` section, and contains no mainnet setting anywhere.
   2. Bitcoin Core RPC binds to `127.0.0.1` only. ZMQ binds to `127.0.0.1` only. REST, if enabled, binds to `127.0.0.1` only.
   3. ANT config contains `bitcoin.regtest=true` and `bitcoin.mainnet=false`.
   4. ANT gRPC binds to `127.0.0.1` only and ANT REST binds to `127.0.0.1` only.
   5. The only ports reachable from the other operator are the Bitcoin Core peer port `18444` and the ANT peer port `19735`, and only under the network option you chose in step 9.
8. Replace every placeholder marked `REPLACE_ME` in both config files with the real value Nova gives you, for example the Operator A peer address. If a placeholder remains, the node will not connect correctly. The evidence script flags leftover placeholders.

## 9. Choose the network option

Pick exactly one option with Nova, using `NETWORK_DECISION_WORKSHEET.md`. All three options keep private services on loopback. They differ only in how the two peer ports reach each other.

1. Option 1, VPN overlay, recommended. Your PC listens inside a private overlay network such as Tailscale or a WireGuard tunnel. Operator A cannot accept inbound connections, so Operator A joins as a client and dials your PC at its overlay address. No router changes are needed, it works behind almost any NAT, and the peer ports are reachable only inside the overlay. The overlay carries encrypted traffic only and holds no keys and no funds.
2. Option 2, direct address, fallback. Your PC has a reachable public address and you forward ports `18444` and `19735` on your router to your PC for a bounded test window. Operator A dials your PC. Your PC never dials Operator A, because Operator A has no inbound path. This needs router access and an internet connection that allows inbound connections. Some mobile data and some office networks block inbound connections entirely, and carrier grade NAT makes port forwarding impossible even with router access. Remove the forwarding when the test window ends.
3. Option 3, relay tunnel, last resort. If your PC cannot accept inbound connections and no overlay is acceptable, both operators dial a relay machine that forwards the two peer ports. This adds a third machine to the transport path, so it ranks below options 1 and 2. The relay holds no keys and no funds and cannot read the encrypted ANT peer connection. Outbound dial from your PC straight to Operator A is not possible, because Operator A cannot accept inbound connections. That limit was measured in Phase 1 and the design is built around it.
4. Whichever option you pick, these rules hold:
   1. Never forward or expose the Bitcoin Core RPC port `18443`, the ZMQ ports `28332` and `28333`, the ANT gRPC port `11009`, or the ANT REST port `18080`. Those stay on loopback, always.
   2. Only ports `18444` and `19735` may ever be reachable by Operator A, and under option 1 only inside the overlay.
   3. If your firewall asks whether to allow `bitcoind` or `ant`, allow it only on the network profile that matches your chosen option, and tell Nova what you allowed.

## 10. Start Bitcoin Core on regtest

1. Linux and macOS:

```bash
bitcoind -datadir=$HOME/ant_operator_b/bitcoin -daemon
bitcoin-cli -datadir=$HOME/ant_operator_b/bitcoin -regtest getblockchaininfo
```

2. Windows, in PowerShell. Windows has no daemon flag, so start it in its own window and leave that window open:

```powershell
C:\ant_operator_b\bitcoin\bin\bitcoind.exe -datadir=C:\ant_operator_b\bitcoin
```

3. Then in a second PowerShell window:

```powershell
C:\ant_operator_b\bitcoin\bin\bitcoin-cli.exe -datadir=C:\ant_operator_b\bitcoin -regtest getblockchaininfo
```

4. Expected output: the JSON contains `"chain": "regtest"`. If it says anything else, stop at once, do not continue, and report the full output to Nova. A wrong chain value means the config was not read as intended.
5. Note the block height. On a fresh regtest it starts at 0. It will rise once you connect to Operator A and blocks arrive.

## 11. Connect Bitcoin Core to Operator A

1. Your Bitcoin Core listens on port `18444` and Operator A dials your PC. You do not dial Operator A. Nova confirms your reachable host value from the network worksheet, meaning your overlay address under option 1 or your public address under option 2. Keep the listen setting in your Bitcoin Core config, restrict it to the overlay address under option 1 where your setup allows, and do not add any DNS seed. After Operator A dials, the commands below show the connection from your side.
2. Linux and macOS:

```bash
bitcoin-cli -datadir=$HOME/ant_operator_b/bitcoin -regtest getpeerinfo
bitcoin-cli -datadir=$HOME/ant_operator_b/bitcoin -regtest getpeerinfo
```

3. Windows:

```powershell
C:\ant_operator_b\bitcoin\bin\bitcoin-cli.exe -datadir=C:\ant_operator_b\bitcoin -regtest getpeerinfo
C:\ant_operator_b\bitcoin\bin\bitcoin-cli.exe -datadir=C:\ant_operator_b\bitcoin -regtest getpeerinfo
```

4. Replace `OPERATOR_A_HOST` with the real value from Nova. Expected output: `getpeerinfo` shows one peer whose address matches Operator A, and after a short wait your block height matches the Operator A height Nova reports. Send Nova the peer count and your block height. Do not send the full peer output if it contains your own public address and you chose not to share it. The peer count and height are enough.

## 12. Start ANT and create your fresh wallet and identity

1. Linux and macOS, in a dedicated terminal window that stays open:

```bash
~/ant_operator_b/bin/ant --antdir=$HOME/ant_operator_b/ant --configfile=$HOME/ant_operator_b/ant/ant.conf
```

2. Windows, in a dedicated PowerShell window that stays open:

```powershell
C:\ant_operator_b\bin\ant.exe --antdir=C:\ant_operator_b\ant --configfile=C:\ant_operator_b\ant\ant.conf
```

3. On first start ANT waits for wallet creation. In a second window, create the wallet:

```bash
~/ant_operator_b/bin/antcli --antdir=$HOME/ant_operator_b/ant --network=regtest --rpcserver=127.0.0.1:11009 create
```

```powershell
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 create
```

4. Follow the prompts on your own screen:
   1. Choose a wallet password and type it only into that prompt on your PC. Never send it anywhere. Never reuse a password from anything else.
   2. ANT shows you 24 seed words. Write them on paper, in order, and keep the paper somewhere safe and private. The seed words are the only way to recover this wallet. Never type them into chat, email, a document, or a photo. Nobody will ever ask for them.
   3. Confirm the seed words when prompted, then let ANT finish starting.
5. Your identity key is created fresh on your PC during this first start. It is yours alone. Operator A has a different identity key created on the Operator A host. That separation is the independence proof, so never copy identity files, wallet files, or database files between the two hosts, in either direction, for any reason.
6. Confirm ANT is running and synced to your Bitcoin Core:

```bash
~/ant_operator_b/bin/antcli --antdir=$HOME/ant_operator_b/ant --network=regtest --rpcserver=127.0.0.1:11009 getinfo
~/ant_operator_b/bin/antcli --antdir=$HOME/ant_operator_b/ant --network=regtest --rpcserver=127.0.0.1:11009 getnetworkinfo
```

```powershell
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 getinfo
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 getnetworkinfo
```

7. Expected output: `getinfo` shows a version containing `0.21.99`, a commit hash equal to `141f8d150564f72987ebf2b9591f3286dafc040a`, `identity_pubkey` with your public identity key, and chains showing bitcoin regtest. If the commit hash differs, stop and report it.

## 13. Operator A connects ANT to your PC

1. Operator A cannot accept inbound connections, so your ANT listens on port `19735` and Operator A dials your PC using your public identity key and your reachable host value. The Operator A public identity key is `027e52a55c73d36adcc2e3c7cbc788d4f67effe4cf2d8d104ae2b67b31bcbcd181`, created fresh in the Phase 1 dry start. Nova confirms this value again before the live connection.
2. After Nova confirms Operator A has dialed, check the peer list on your PC:

```bash
~/ant_operator_b/bin/antcli --antdir=$HOME/ant_operator_b/ant --network=regtest --rpcserver=127.0.0.1:11009 listpeers
```

```powershell
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 listpeers
```

3. Expected output: `listpeers` shows one peer whose public key matches the Operator A identity above exactly. If it shows a different key, or no peer after Nova confirms the dial, stop and report the full output. Identity is also verified by signed message challenge before any channel funding.

## 14. Collect your public identity and reachable address

1. Your public identity key comes from `getinfo` in step 12. It is safe to share. It is how Operator A proves it is talking to your node and no other.
2. Your reachable address depends on the network option:
   1. Option 1, VPN overlay: your overlay address plus port `19735`.
   2. Option 2, direct: your public address plus port `19735`, only if you chose to share the public address.
   3. Option 3, relay tunnel: the relay address Nova gives you plus the relay port.
3. Fill in `IDENTITY_EXCHANGE_FORM.md` with public values only. Read it once more before sending and confirm it contains no seed words, no private keys, no macaroons, no TLS private key, and no wallet password. It must never contain those things.

## 15. Collect and send evidence safely

1. Run the evidence script. It prints operating system, architecture, version output, config summary with secret lines removed, peer count, block height, and your public identity key. It never prints seed words, private keys, macaroons, TLS private keys, or wallet passwords, and it refuses to run if it finds a mainnet setting.
2. Linux and macOS:

```bash
./collect_evidence.sh --base ~/ant_operator_b --antcli ~/ant_operator_b/bin/antcli --bitcoin-cli "$(command -v bitcoin-cli)" | tee ~/ant_operator_b/evidence/evidence.txt
```

3. Windows:

```powershell
.\CollectEvidence.ps1 -Base C:\ant_operator_b -Antcli C:\ant_operator_b\bin\antcli.exe -BitcoinCli C:\ant_operator_b\bitcoin\bin\bitcoin-cli.exe | Tee-Object C:\ant_operator_b\evidence\evidence.txt
```

4. Read the evidence output yourself before sending. Confirm with your own eyes that it holds no secrets. Then send Nova:
   1. The evidence output.
   2. The filled `IDENTITY_EXCHANGE_FORM.md`.
   3. The filled `NETWORK_DECISION_WORKSHEET.md`.
   4. The ticked `EVIDENCE_CHECKLIST.md`.
   5. The exact version output lines from step 7.
   6. Any error text you hit, in full, with the step number where it happened.
5. Keep your PC awake and the node windows open during agreed test windows. Tell Nova before you shut down, sleep, or restart the PC, so a planned stop is never mistaken for a failure.

## 16. Stopping safely

1. Stop ANT first, then Bitcoin Core, so ANT closes its databases cleanly:

```bash
~/ant_operator_b/bin/antcli --antdir=$HOME/ant_operator_b/ant --network=regtest --rpcserver=127.0.0.1:11009 stop
bitcoin-cli -datadir=$HOME/ant_operator_b/bitcoin -regtest stop
```

```powershell
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 stop
C:\ant_operator_b\bitcoin\bin\bitcoin-cli.exe -datadir=C:\ant_operator_b\bitcoin -regtest stop
```

2. Never delete the data directories to fix a problem. If something breaks, stop, save the log output, and report it. The failure record is part of the Phase 1 proof, and recovery from failure is one of the things being proven.
