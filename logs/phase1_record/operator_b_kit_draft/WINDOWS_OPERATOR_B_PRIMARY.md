# Windows Operator B primary path

1. Status

1. Zenas confirmed the physical PC runs Windows 10 Enterprise, WindowsVersion 2009, 64 bit, total physical memory 4212539392 bytes, about 3.92 GiB, drive C free 46160572416 bytes, about 46.16 GB. Windows is the primary Operator B path.
2. Memory is tight. Building ANT from source on this PC is no longer the plan. Prebuilt Windows binaries are the primary path, inside this kit in the binaries folder.
3. Administrator access, CPU model, exact build number, public IP, port forwarding and VPN availability are still unconfirmed and must be measured and reported.
4. Regtest only. Mainnet is refused by the software and by every script. No real funds. No seed words, private keys, macaroons, TLS private keys, cookie contents or wallet passwords ever leave the PC.
5. Linux and macOS instructions remain in the kit as secondary reference only.
6. Support check: Bitcoin Core 31.1 release notes state support and testing on Windows 10 version 1903 or newer. This PC reports WindowsVersion 2009, which is newer than 1903, so the operating system meets the stated Bitcoin Core requirement.
7. Support risk, stated plainly: Windows 10 version 2009 is old. Meeting the Bitcoin Core floor does not prove every driver, security update and runtime piece on this PC is current. If Bitcoin Core or ANT fails to start with a missing library or entry point error, stop and report the exact error text. Do not download random library files from the internet to fix it.
8. ANT prebuilt binaries are 64 bit Windows executables built for amd64. The PC reports 64 bit, so the architecture class matches. First real execution is still on this PC, because the build host runs Linux and cannot run them.
9. Disk is enough. The full kit, Bitcoin Core and regtest data fit inside about 2.5 GB, against about 46 GB free. Keep at least 10 GB free at all times during the test. Memory is the binding limit, handled in section 5.

2. Exact checks to run first

1. Open PowerShell as the normal user, not as administrator, and run the block below. Send the full output to Nova.

```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
$env:PROCESSOR_ARCHITECTURE
[System.Environment]::Is64BitOperatingSystem
Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors
[math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
Get-PSDrive C | Select-Object Name, Used, Free
Get-Volume -DriveLetter C | Select-Object DriveLetter, FileSystem, SizeRemaining, Size
$PSVersionTable.PSVersion
whoami
```

2. Architecture reading: AMD64 means x86 64. ARM64 means ARM64. Report the exact value printed. Do not guess.
3. Administrator access check, run in the same PowerShell window:

```powershell
([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
net session
```

4. Reading: True from the first command means the current window has administrator rights. False means it does not. The second command errors without administrator rights and succeeds with them. Report both results exactly. Administrator access is needed only for firewall rules and for installing software system wide. The nodes themselves run as the normal user.
5. Network reachability checks, run in PowerShell:

```powershell
Get-NetIPConfiguration | Select-Object InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer
Get-NetConnectionProfile | Select-Object Name, NetworkCategory, IPv4Connectivity
Test-NetConnection -ComputerName 1.1.1.1 -Port 443
Resolve-DnsName github.com
```

6. Report the network category, whether the gateway address looks private, and whether the two reachability tests succeeded. Do not send a public IP address unless you choose to share it. It is optional under the overlay path.
7. Also report: network type such as home broadband, mobile data or office network, whether router port forwarding is possible, whether carrier grade NAT applies if known, whether a Tailscale or WireGuard overlay is acceptable, hours the PC is normally awake with time zone, and whether automatic sleep can be turned off during test windows.

3. PowerShell is the main path

1. Helper scripts: PrepareOperatorB.ps1 creates fresh directories and config, CollectEvidence.ps1 prints public evidence only.
2. If PowerShell blocks local scripts, allow them for the current window only with the command below. This changes nothing system wide and ends when the window closes.

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

3. Dry run first. It prints the plan and creates nothing:

```powershell
.\PrepareOperatorB.ps1 -Base C:\ant_operator_b -DryRun
```

4. Real run, only after the dry run output is checked:

```powershell
.\PrepareOperatorB.ps1 -Base C:\ant_operator_b
```

5. Safety behavior built into the script:
   1. Mainnet is refused by name with exit code 2. Every network other than regtest is refused.
   2. An existing base path is refused with exit code 3, dry run included. Nothing is overwritten and nothing is deleted. If refusal happens, stop and report it. Never delete an existing wallet to make room.
   3. Generated config binds Bitcoin Core RPC 18443, ZMQ 28332 and 28333, ANT gRPC 11009 and ANT REST 18080 to loopback only.
   4. No secret is generated or printed. Bitcoin Core cookie authentication is used, so no RPC password exists in any file.
6. Evidence collection after the nodes start:

```powershell
.\CollectEvidence.ps1 -Base C:\ant_operator_b -Antcli C:\ant_operator_b\bin\antcli.exe -BitcoinCli C:\ant_operator_b\bitcoin\bin\bitcoin-cli.exe | Tee-Object C:\ant_operator_b\evidence\evidence.txt
```

7. Evidence behavior: public values only, secret lines removed, mainnet setting in config refused with exit code 3, missing config refused with exit code 4. Read the output yourself before sending.
8. Plain limit: the PowerShell scripts were syntax reviewed on the Operator A host, where PowerShell does not exist. Their first real run is on the Windows PC. The dry run is the safe first execution because it creates nothing. Report any error text in full with the step number.

4. Windows firewall rules

1. Only two ports may ever accept connections from Operator A: ANT peer port 19735 and Bitcoin Core regtest peer port 18444.
2. Ports 18443, 28332, 28333, 11009 and 18080 stay on loopback. Never create a firewall rule for them. Never forward them on a router.
3. Under the overlay path, restrict both rules to the overlay interface or overlay address range where Windows allows, so the peer ports are reachable only inside the overlay.
4. Rule creation needs an administrator PowerShell window. Open PowerShell with Run as administrator only for this step, then close it. Replace the program paths with the real paths on the PC if they differ.

```powershell
New-NetFirewallRule -DisplayName "ANT regtest peer 19735" -Direction Inbound -Protocol TCP -LocalPort 19735 -Program "C:\ant_operator_b\bin\ant.exe" -Action Allow -Profile Private
New-NetFirewallRule -DisplayName "Bitcoin Core regtest peer 18444" -Direction Inbound -Protocol TCP -LocalPort 18444 -Program "C:\ant_operator_b\bitcoin\bin\bitcoind.exe" -Action Allow -Profile Private
Get-NetFirewallRule -DisplayName "ANT regtest peer 19735", "Bitcoin Core regtest peer 18444" | Select-Object DisplayName, Enabled, Direction, Action, Profile
```

5. When Windows itself asks whether to allow ant.exe or bitcoind.exe through the firewall at first start, allow Private networks only. Never allow Public networks for these programs.
6. Verify the private ports listen on loopback only after both nodes start:

```powershell
Get-NetTCPConnection -State Listen | Where-Object { $_.LocalPort -in 18443, 18444, 19735, 11009, 18080, 28332, 28333 } | Select-Object LocalAddress, LocalPort, OwningProcess
```

7. Expected reading: ports 18443, 28332, 28333, 11009 and 18080 show LocalAddress 127.0.0.1. Ports 18444 and 19735 show the overlay address under the overlay path, or the listening address chosen for the bounded direct window. Any private port showing 0.0.0.0 means stop and report before continuing.
8. Remove the two rules when the test window ends under the direct path:

```powershell
Remove-NetFirewallRule -DisplayName "ANT regtest peer 19735"
Remove-NetFirewallRule -DisplayName "Bitcoin Core regtest peer 18444"
```

5. Prebuilt ANT binaries, Bitcoin Core download, low memory rules, start order

1. Prebuilt ANT binaries: the binaries folder in this kit holds ant.exe and antcli.exe, cross compiled for Windows amd64 from ANT head 141f8d150564f72987ebf2b9591f3286dafc040a with that commit stamped into both binaries. Do not build from source on this PC. Memory is too tight for a reliable build, and the prebuilt path removes that risk.
2. Verify both hashes before running anything. Each printed hash must match the matching line in binaries/SHA256SUMS.txt exactly. Any mismatch means stop and report:

```powershell
Get-FileHash -Algorithm SHA256 .\binaries\ant.exe
Get-FileHash -Algorithm SHA256 .\binaries\antcli.exe
.\binaries\ant.exe --version
.\binaries\antcli.exe --version
```

3. Expected version reading: 0.21.99 beta and commit 141f8d150564f72987ebf2b9591f3286dafc040a on both lines. Windows may warn that the publisher is unknown. That is expected for these unsigned test binaries. The hash check is the integrity proof for this kit. If Windows Defender blocks or quarantines a binary, stop and report the exact message. Do not disable Defender.
4. Bitcoin Core 31.1 is not bundled in this kit. Download it only from the official Bitcoin Core site, release directory for version 31.1, at bitcoincore.org under bin/bitcoin-core-31.1. Download exactly bitcoin-31.1-win64.zip, SHA256SUMS and SHA256SUMS.asc into one folder. The zip is preferred over the installer because it needs no administrator install and extracts beside the kit. The installer bitcoin-31.1-win64-setup.exe is the fallback.
5. Expected SHA256 hashes from the official SHA256SUMS file: bitcoin-31.1-win64.zip is c99ef173471c58e6766d9eebd12e6c35349082eeed3939bc99eed58ef57db587. bitcoin-31.1-win64-setup.exe is d0c6d0f3cd08689472a6f53c4ce33a5f059c092758c32c42541b47db4e193458.
6. Verify the download in PowerShell and compare with the values above and with the downloaded SHA256SUMS file. Stronger verification, recommended: verify signatures on SHA256SUMS with GnuPG and the builder keys from the bitcoin-core guix.sigs repository, as described on the official Bitcoin Core download page. If GnuPG is not available, hash match plus official site only is the minimum bar for this regtest test. Report which level you completed:

```powershell
Get-FileHash -Algorithm SHA256 .\bitcoin-31.1-win64.zip
Select-String -Path .\SHA256SUMS -Pattern "win64"
```

7. Any hash mismatch means stop and report the exact values. Never use a mirror or a file sent by another person. After extraction, confirm version lines before any start:

```powershell
.\bitcoin-31.1\bin\bitcoind.exe --version
.\bitcoin-31.1\bin\bitcoin-cli.exe --version
```

8. Never start Bitcoin Core without the kit data directory and config. A bare start would use default settings outside this test. Regtest only configuration comes from the kit template through the prepare script.
9. Low memory rules for about 4 GB. Close heavy applications before test windows: browsers with many tabs, games, video editors, virtual machines and large documents. Keep only PowerShell, Bitcoin Core and ANT running.
10. Leave the Windows page file on automatic management. Do not shrink it and do not disable it. On a 4 GB machine the page file is crash protection.
11. Bitcoin Core regtest settings in the kit template are lowered for this machine: dbcache 128, maxmempool 64 and maxconnections 8. Regtest blocks are tiny, so these values cost nothing in correctness.
12. Pruning is deliberately not used. ANT needs the transaction index, and pruning conflicts with the transaction index. Regtest chain data stays small, well under 1 GB for this test.
13. ANT memory expectation: about 150 MB to 300 MB resident in steady regtest use, based on Operator A measurements, with short spikes at startup and wallet creation. Bitcoin Core regtest with lowered settings should stay in a similar band. Watch Task Manager during first start and report the highest usage for ant.exe and bitcoind.exe.
14. Stop rule: if the PC starts heavy swapping, freezes for more than a minute, or either program crashes with an out of memory error, stop both programs cleanly if possible, note exact time and error, and report before retrying. Do not keep restarting into memory pressure.
15. Disk budget inside the 46 GB free: kit and binaries under 500 MB, Bitcoin Core extracted under 500 MB, regtest and ANT data under 1 GB, evidence and logs under 500 MB. Total planned use under 2.5 GB. Stop and report if free space falls below 10 GB.
16. Disable sleep during test windows only, restore your normal setting after, and keep the PC plugged in. In an administrator PowerShell window:

```powershell
powercfg /change standby-timeout-ac 0
powercfg /change monitor-timeout-ac 0
```

17. Run the prepare script dry run and report output before any real run. After Nova confirms, run the real run, read both generated config files, and confirm regtest true, mainnet false, loopback bindings and lowered memory settings. Copy verified ant.exe and antcli.exe into C:\ant_operator_b\bin and verified Bitcoin Core bin contents into C:\ant_operator_b\bitcoin\bin, exactly as prepare script output directs.
4. Replace placeholders only with values Nova gives after the network decision. Operator A public identity is 027e52a55c73d36adcc2e3c7cbc788d4f67effe4cf2d8d104ae2b67b31bcbcd181, confirmed again before the live connection.
5. Start Bitcoin Core regtest first and confirm chain regtest. Start ANT second and create the fresh wallet, seed words on paper only. Operator A dials the PC third, because Operator A cannot accept inbound connections.
6. Every antcli command passes the regtest network and loopback RPC server explicitly, because the antcli default network is mainnet:

```powershell
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 getinfo
C:\ant_operator_b\bin\antcli.exe --antdir=C:\ant_operator_b\ant --network=regtest --rpcserver=127.0.0.1:11009 listpeers
```

7. Shutdown order: stop ANT first, then Bitcoin Core, then collect evidence, then remove firewall rules if the direct path was used.

6. What to send back

1. Full output of the section 2 checks, plus plain words answers on administrator access, network type, router forwarding possibility, Tailscale acceptability, awake hours and sleep setting.
2. Hash verification output for ant.exe, antcli.exe and the Bitcoin Core download, plus exact version lines for all three programs.
3. Dry run output from PrepareOperatorB.ps1 before any real run.
4. Filled NETWORK_DECISION_WORKSHEET.md and IDENTITY_EXCHANGE_FORM.md with public values only.
5. Evidence script output and ticked EVIDENCE_CHECKLIST.md after nodes start.
6. Any error text in full with the step number.
7. Never seed words, private keys, macaroons, TLS private keys, cookie contents or wallet passwords.
