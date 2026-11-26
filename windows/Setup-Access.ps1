param([string]$RouterIP = '192.168.1.1', [switch]$Remove)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
try {
    if (!(Test-RouterIP $RouterIP)) { throw 'Enter a valid IPv4 router address.' }
    $ssh = (Get-Command ssh.exe -ErrorAction Stop).Source
    $keygen = (Get-Command ssh-keygen.exe -ErrorAction Stop).Source
    $key = Get-ArcKeyPath $RouterIP
    $pubPath = "$key.pub"
    if ($Remove -and !(Test-Path -LiteralPath $pubPath)) { throw 'Public key not found on this PC.' }
    if (!$Remove -and !(Test-Path -LiteralPath $key)) {
        if (Test-Path -LiteralPath $pubPath) { throw 'Public key exists but private key is missing. Move the old public key aside only after revoking it.' }
        [void](New-Item -ItemType Directory -Force -Path (Split-Path $key))
        Write-Host 'Creating a dedicated local key (no passphrase, restricted on router).'
        $p = New-NativeProcess $keygen @('-t','ed25519','-f',$key,'-N','','-C','ARC-Geo-GUI') $false
        $p.WaitForExit(); if ($p.ExitCode -ne 0) { throw 'Key generation failed.' }; $p.Dispose()
    }
    $pub = (Get-Content -LiteralPath $pubPath -Raw).Trim()
    if ($pub -notmatch '^ssh-ed25519 ([A-Za-z0-9+/=]+)(?: [^\r\n]*)?$') { throw 'Unexpected public key format.' }
    $blob = $Matches[1]
    $pub = 'ssh-ed25519 ' + $blob + ' ARC-Geo-GUI'
    $line = 'no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,command="/usr/bin/arc-geo-gui-remote" ' + $pub
    if ($Remove) {
        $remote = 'set -e; f=/etc/dropbear/authorized_keys; if [ -f "$f" ]; then t=$(mktemp /etc/dropbear/arc-revoke.XXXXXX); awk -v k=' + (Quote-Sh $blob) + ' ''{keep=1; for(i=1;i<=NF;i++) if($i==k) keep=0; if(keep) print}'' "$f" > "$t"; chmod 600 "$t"; mv "$t" "$f"; fi; echo "ARC GUI key revoked"'
    } else {
        $helper = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'arc-geo-gui-remote')).Replace("`r`n","`n")
        $remote = 'set -e; umask 077; test -f /etc/config/arcgeo; test -x /usr/bin/arc-geo; test -s /etc/arc-geo-regions; test -d /etc/dropbear; f=/etc/dropbear/authorized_keys; h=/usr/bin/arc-geo-gui-remote; if [ -e "$h" ] && ! grep -Fq "ARC-GEO-GUI managed restricted SSH dispatcher v4" "$h"; then echo "Existing unmanaged helper; refusing overwrite" >&2; exit 1; fi; if [ -f "$f" ] && grep -Fq ' + (Quote-Sh $blob) + ' "$f" && ! grep -Fxq ' + (Quote-Sh $line) + ' "$f"; then echo "Key already exists with different permissions; refusing" >&2; exit 1; fi; t=$(mktemp /usr/bin/arc-geo-gui.XXXXXX); printf %s ' + (Quote-Sh $helper) + ' > "$t"; sh -n "$t"; chmod 700 "$t"; mv "$t" "$h"; touch "$f"; chmod 600 "$f"; if ! grep -Fxq ' + (Quote-Sh $line) + ' "$f"; then printf ''\n%s\n'' ' + (Quote-Sh $line) + ' >> "$f"; fi; echo "ARC GUI key installed"'
    }
    Write-Host "Connecting to root@$RouterIP. Verify the host fingerprint if prompted."
    Write-Host 'Use your normal router SSH credentials. The password is not saved.'
    $p = New-NativeProcess $ssh @('-o','StrictHostKeyChecking=ask','-o','ClearAllForwardings=yes','-o','ConnectTimeout=10',"root@$RouterIP",$remote) $false
    $p.WaitForExit(); if ($p.ExitCode -ne 0) { throw 'Router setup failed. Read the SSH output above.' }; $p.Dispose()
    if (!$Remove) {
        $argsSSH = @('-i',$key,'-o','IdentitiesOnly=yes','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=10',"root@$RouterIP")
        $result = Invoke-Captured $ssh ($argsSSH + @('status'))
        if ($result.Code -ne 0 -or $result.Out -notmatch '(?m)^ARC-GUI/1\r?$') { throw ('Restricted key verification failed: ' + $result.Err) }
        $denied = Invoke-Captured $ssh ($argsSSH + @('whoami'))
        if ($denied.Code -eq 0 -or $denied.Err -notmatch 'Command not permitted by ARC GUI key') { throw 'Could not verify command restriction. Revoke this key before using it.' }
        Write-Host "`nSetup successful. Return to the GUI and click Refresh." -ForegroundColor Green
    } else { Write-Host 'Access revoked on router. Local key files retained for inspection or reuse.' -ForegroundColor Green }
} catch { Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red }
[void](Read-Host 'Press Enter to close this setup window')
