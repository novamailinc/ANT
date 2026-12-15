# Network Decision Worksheet, Operator B, Phase 1 ANT Validation

Answer every question and send this back before starting the nodes. The answers decide which address values go into your config files. Your public IP address is optional. The VPN overlay option works without sharing it. Never write seed words, private keys, macaroons, TLS private keys, or your wallet password on this worksheet.

## 1. Your machine

1. Operating system and version: ____________________
2. Architecture, x86 64 or ARM64: ____________________
3. CPU model: ____________________
4. RAM size: ____________________
5. Free disk space: ____________________
6. Is the PC a desktop, a laptop, or something else: ____________________
7. Hours when the PC will normally be awake, with time zone: ____________________
8. Does the PC sleep automatically, and can sleep be turned off during test windows: ____________________

## 2. Your network

1. Network type, home broadband, mobile data, office network, or other: ____________________
2. Internet provider name, optional: ____________________
3. Do you have access to the router settings, yes or no: ____________________
4. Can you set up port forwarding on the router, yes, no, or unsure: ____________________
5. Are you behind carrier grade NAT, yes, no, or unsure: ____________________
6. Is there a firewall or antivirus that asks before allowing new programs, and which one: ____________________
7. Does the network block any outgoing ports that you know of: ____________________
8. Public IP address, only if you choose to share it, otherwise write not shared: ____________________
9. Does your public address stay the same over days, or does it change: ____________________

## 3. The three options, pick one with Nova

1. Option 1, VPN overlay, recommended. Your PC listens inside a private overlay such as Tailscale or WireGuard. Operator A cannot accept inbound connections, so Operator A joins as a client and dials your PC. No router changes. Works behind almost any NAT. Peer ports reachable only inside the overlay. The overlay carries encrypted traffic only and holds no keys and no funds.
2. Option 2, direct address, fallback. Ports 18444 and 19735 forwarded on your router to your PC for a bounded test window. Operator A dials your PC. Your PC never dials Operator A. Needs router access and inbound connections allowed by your provider. Remove the forwarding when the test window ends.
3. Option 3, relay tunnel, last resort. Both operators dial a relay machine that forwards the two peer ports. Adds a third machine to the transport path. Outbound dial from your PC straight to Operator A is not possible because Operator A cannot accept inbound connections, measured in Phase 1.

## 4. Your choice

1. Is a VPN overlay acceptable to you, yes or no: ____________________
2. If yes, which overlay do you prefer, or write no preference: ____________________
3. Are you willing to forward ports 18444 and 19735 on your router, yes or no: ____________________
4. Preferred option, 1, 2, or 3: ____________________
5. Fallback option if the preferred option fails, 1, 2, or 3: ____________________
6. Anything about your network Nova should know before the first connection attempt: ____________________

## 5. Rules that hold under every option

1. Ports 18443, 28332, 28333, 11009, and 18080 stay on loopback, always. Never forward them. Never expose them.
2. Only ports 18444 and 19735 may ever be reachable by Operator A, and under option 2 only inside the overlay.
3. Regtest only. Mainnet is refused by the software and by every script in this kit.
4. Tell Nova before you shut down, sleep, or restart the PC during a test window.
