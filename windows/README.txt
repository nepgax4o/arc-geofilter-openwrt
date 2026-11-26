ARC GEO-FILTER V4.0 BETA - WINDOWS GUI
======================================
1. Install the public V4 router core first, following the project README.
   This public beta must not overwrite an existing private V3.x installation.
2. Keep this entire windows directory together. Double-click Start-ARC-Geo-Control.cmd.
3. Enter your actual LAN router IPv4 address (default 192.168.1.1).
4. Click Set up access. Verify the router host fingerprint and enter normal
   router credentials in the console. Click Refresh status after setup.
5. Finish any raid and close the game before applying selections.

Requirements: Windows PowerShell 5.1, OpenSSH Client (ssh.exe and ssh-keygen.exe),
LAN SSH root port 22, OpenWrt Dropbear with authorized-key restrictions.
No Python, third-party PowerShell modules, or administrator rights normally needed.

The live panel polls the router's UDP 7777 conntrack snapshot and compares byte
counters between samples. The active IP and Google Cloud region are displayed
when traffic grows. No additional gameplay probes are sent. Conntrack accounting
must be enabled. Direct phone tethering bypasses the router. The region reflects
published cloud address allocation, not guaranteed simulation server location.
Google cloud.json is downloaded over HTTPS and cached locally.

Median values are blank in the public release. Close the app and edit MedianMs
in regions.csv with your own numeric milliseconds, then reopen. These are static
benchmarks, not live or game ping. Apply changes only the changed regions; a
failure may leave earlier changes applied. Refresh to inspect. Unknown active
rules are preserved by Apply; Emergency OFF disables all V4 ARC filters.

Setup creates a dedicated unencrypted Ed25519 key in your Windows profile
under %LOCALAPPDATA%\ARC-Geo-Filter-V4. The key is restricted on the router to
status, apply, off, counters and server. Host verification remains enabled.
Setup checks that the key cannot run arbitrary commands; revoke it if checks
fail. Keep the key private. Revoke access removes the GUI key using normal
router credentials and does not remove your existing router access. Do not
publish local key files, captures, backups or credentials. The launcher uses
ExecutionPolicy Bypass only for that process. No system policy is changed.

This is a beta. The public Windows build has not been executed on a Windows
host here. Check status and one region before relying on it.
