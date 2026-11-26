# ARC Geo-Filter for OpenWrt

**V4.0.0-beta.1 — community testing release**

A device-scoped, reversible regional latency-probe filter for ARC Raiders, with an optional Windows PowerShell control panel and automatic game endpoint monitoring. No Python is required on the router or Windows client.

<img width="1105" height="812" alt="Screenshot_132" src="https://github.com/user-attachments/assets/442c2c90-708e-4b68-80b6-137dd5f5e9fb" />


> This is not an official Embark Studios, Google, GL.iNet or OpenWrt product. It filters IPv4 UDP port 7600, not gameplay UDP port 7777. It may influence matchmaking but cannot enforce game server selection. Experiments have produced both unexpected regions and higher latency. Disable filters if results worsen.

## What it does

- Retrieves regional IPv4 ranges from Google's public `cloud.json` over HTTPS.
- Creates named UCI firewall rules scoped to one gaming PC's IPv4 address **and** MAC address, source and destination firewall zones, UDP 7600.
- Provides readable worldwide region aliases, status, independent on/off controls, and emergency OFF.
- Provides a Windows GUI with checkbox selection, direct SSH, current server endpoint and cloud location, packet diagnostics and optional local median latency data.
- Leaves UDP 7777 untouched by these rules. It does not change DNS, forwarding, VPN, QoS or other firewall settings.

## Compatibility and requirements

The predecessor was used successfully on a GL.iNet Flint 2 with FW3/iptables. This portable version is a beta: its UCI rules are intended for both FW3 and FW4/nftables, but neither the new installer nor FW4 has been verified on physical hardware. IPv4 only. IPv6, other protocols, cached latency data and game relays may bypass or limit the effect. The configured MAC must be visible to the router (a routed downstream network can prevent matching).

OpenWrt with UCI, `jsonfilter`, `wget` with HTTPS certificate verification, standard BusyBox utilities, and an active OpenWrt firewall service. LAN SSH access as root is needed for installation. Reserve a stable DHCP address for the gaming PC. The Windows GUI needs Windows PowerShell 5.1, Windows OpenSSH Client, and a Dropbear server that honors restricted authorized-key options. The CLI does not require the GUI or Dropbear-specific key setup.

## Install on a clean router

Back up your router configuration first. Finish any game session. The installer refuses an existing ARC installation or existing ARC rules rather than silently overwriting them. **Existing V3.x users should keep their working install; migration is not automated.**

Download the source ZIP, extract it on your PC and open PowerShell in the extracted project directory. Replace the example router address with your actual LAN address:

```powershell
scp -O -r router windows install.sh uninstall.sh root@192.168.1.1:/tmp/
ssh root@192.168.1.1
```

On the router:

```sh
cd /tmp
sh install.sh
```

Enter your own gaming PC IPv4 address and MAC, and the source/destination firewall zone names (normally `lan` and `wan`). Installation creates no active rules. It writes `/etc/config/arcgeo`, `/etc/arc-geo-regions`, `/usr/bin/arc-geo` and the optional GUI helper. If your SCP client does not support `-O`, try without it. If using an older Windows client, copy the files with a compatible SCP client instead. Do not extract untrusted archives as root.

## CLI quick start

```sh
arc-geo regions europe
arc-geo status
arc-geo be on
arc-geo fi on
arc-geo nl off
arc-geo be list
arc-geo off
```

`arc-geo regions` lists all published region identifiers; optional prefixes include `europe`, `asia`, `me`, `us`, `northamerica`, `southamerica`, `australia`, `africa`. Use either the shortcut or full region code with `on`, `off` or `list`. The region database contains 47 labels; newly published codes appear with an unknown location until a label is added. `off` disables all V4-managed ARC rules. `on` downloads fresh prefixes before enabling each rule. No global `on` command is provided. Rules persist on reboot; repeat `REGION on` to refresh its IP ranges.

## Windows control panel (optional)

Open `windows/Start-ARC-Geo-Control.cmd`. Set the LAN router IP, click **Set up access**, verify the SSH host fingerprint and enter your normal router credentials. Click **Refresh status**, choose regions, then **Apply selections**. No changes are made until you confirm. Use **Emergency OFF** to disable the V4 filters. The live panel reads the configured gaming PC's UDP 7777 conntrack counters approximately every two seconds and maps the active remote IP using Google's published cloud ranges. It cannot see direct phone tethering traffic. It does not measure live ping or guarantee the physical game server location.

The `Median ms` column is intentionally blank: latency is location- and network-dependent. To populate it, close the app, edit the `MedianMs` column in `windows/regions.csv` using numeric values in milliseconds (decimal point), and reopen. Do not change the region identifiers. See [Windows guide](windows/README.txt) for authentication details.

## Diagnostics

`arc-geo status` reports configured rules, not actual packet matches. On FW3:

```sh
iptables-save -c -t filter | grep 'ARC-Block'
iptables-save -t filter | grep 'ARC-Block' | grep -- '--dport 7777'
```

The second command should produce no output. On FW4:

```sh
nft list table inet fw4 | grep 'ARC-Block'
```

For game endpoint discovery, substitute your PC address in this read-only command (conntrack accounting must be enabled to see byte counts):

```sh
awk -v pc='192.168.1.100' '$3=="udp" && $6=="src="pc && $9=="dport=7777" {print}' /proc/net/nf_conntrack
```

Old conntrack entries are not necessarily current matches. Compare byte counts over time. Firewall reloading can reset counters and affect active traffic, so close the game before changing filters. The GUI is designed for one administrator at a time; simultaneous manual edits are not supported. A multi-region apply can partially succeed if a later operation fails; refresh and inspect.

## Removal and recovery

First use `arc-geo off`. If you enabled GUI access, revoke its key in the GUI using your normal router credentials. On the router run `sh /tmp/uninstall.sh` (or upload the script again). It removes the V4 rule namespace and managed files and reloads the firewall; unrelated rules are preserved. Keep a verified router backup. If an operation fails, inspect `/tmp/arc-geo-reload.log` or `/tmp/arc-geo-rollback.log`. A stale `/tmp/arc-geo.lock` may remain after abrupt process termination; remove it **only after confirming no ARC change is running**. A router reboot also removes the temporary lock.

## Security

The GUI generates a dedicated unencrypted Ed25519 private key locally; it does not store the router password. Its public key is installed with a forced command and forwarding/PTY restrictions. Setup verifies permitted and denied commands. If verification fails, revoke the key before use. Keep the private key and Windows profile private. Never publish your SSH keys, router credentials, full firewall backup, live traffic captures or personal latency results. Do not expose SSH on the WAN. This is experimental software with no warranty; inspect the scripts before running as root.

## Project files

- `router/`: portable CLI and region names
- `install.sh`, `uninstall.sh`: OpenWrt setup and removal
- `windows/`: optional WinForms UI and restricted SSH helper
- `tests/`: local mocked tests (Python is only a development/test dependency)
- `.github/workflows/`: automated source checks
- `Publish-to-GitHub.cmd`: optional local publication wizard; no tokens are included

## Publishing this source

See [PUBLISHING.md](PUBLISHING.md) for GitHub web upload or the optional Git/GitHub CLI wizard. No account connection to ChatGPT is required.

## References

- [Google Cloud IP ranges](https://www.gstatic.com/ipranges/cloud.json)
- [Google Cloud locations](https://cloud.google.com/about/locations)
- [OpenWrt firewall configuration](https://openwrt.org/docs/guide-user/firewall/firewall_configuration)
- [Quilkin](https://github.com/googleforgames/quilkin)

## License

MIT — see [LICENSE](LICENSE). Independent project, not affiliated with the game or router vendors.
