# Read-only game monitor for the existing ARC-GUI/1 restricted SSH helper.
$script:monJob=$null; $script:monRouter=''; $script:monNext=[DateTime]::MinValue
$script:monPrevious=@{}; $script:monSeen=@{}; $script:monPrimed=$false
$script:monRanges=@(); $script:monLocationCache=@{}; $script:monCloudJob=$null
$script:monCloudState='Not loaded'; $script:monCloudNext=[DateTime]::MinValue
$script:monByCode=@{}; foreach($r in $script:regions){$script:monByCode[$r.Code]=$r.Location}
$script:monCachePath=Join-Path (Join-Path $env:LOCALAPPDATA 'ARC-Geo-Filter-V4') 'cloud-ip-ranges.json'
function Convert-ArcIPv4([string]$Address){
    if(!(Test-RouterIP $Address)){throw 'Invalid IPv4 address'}
    [uint64]$num=0
    foreach($part in $Address.Split('.')){$num=$num*256+[uint64]$part}
    return $num
}
function Import-ArcCloud([string]$Json){
    $doc=ConvertFrom-Json -InputObject $Json
    $ranges=@(foreach($entry in $doc.prefixes){
        if($entry.ipv4Prefix -match '^([0-9.]+)/(\d{1,2})$' -and $entry.scope){
            $address=$Matches[1]; $bits=[int]$Matches[2]
            if($bits -lt 0 -or $bits -gt 32 -or !(Test-RouterIP $address)){continue}
            $num=Convert-ArcIPv4 $address
            $size=[uint64][Math]::Pow(2,32-$bits)
            $low=[uint64]([Math]::Floor($num/[double]$size)*$size)
            [pscustomobject]@{Low=$low; High=($low+$size-1); Bits=$bits; Scope=[string]$entry.scope}
        }
    })
    if($ranges.Count -lt 10){throw 'Invalid Google Cloud IP database'}
    $script:monRanges=@($ranges|Sort-Object Bits -Descending)
    $script:monLocationCache=@{}
}
function Get-ArcServerLocation([string]$Address){
    if($script:monLocationCache.ContainsKey($Address)){return $script:monLocationCache[$Address]}
    if(!$script:monRanges.Count){return $(if($script:monCloudState -eq 'Downloading'){'Looking up region...'}else{'Region database unavailable'})}
    $num=Convert-ArcIPv4 $Address
    $best=-1; $scopes=@{}
    foreach($r in $script:monRanges){
        if($best -ge 0 -and $r.Bits -lt $best){break}
        if($num -ge $r.Low -and $num -le $r.High){$best=$r.Bits;$scopes[$r.Scope]=$true}
    }
    $name='Unknown region (no Google Cloud match)'
    if($scopes.Count -gt 1){$name='Region ambiguous (overlapping ranges)'}
    elseif($scopes.Count -eq 1){
        $code=@($scopes.Keys)[0]
        if($code -eq 'global'){$name='Google Cloud - global / location unknown'}
        elseif($script:monByCode.ContainsKey($code)){$name="$($script:monByCode[$code]) | $code"}
        else{$name="Google Cloud - $code"}
    }
    $script:monLocationCache[$Address]=$name; return $name
}
function Update-ArcCloud {
    $now=[DateTime]::UtcNow
    if($script:monCloudJob){
        $j=$script:monCloudJob
        if(!$j.Task.IsCompleted -and ($now-$j.Start).TotalSeconds -lt 20){return}
        $script:monCloudJob=$null
        try{
            if(!$j.Task.IsCompleted){$j.Client.CancelAsync();throw 'Database download timed out'}
            $json=$j.Task.GetAwaiter().GetResult(); Import-ArcCloud $json
            $script:monCloudState='Current'
            try{[void][IO.Directory]::CreateDirectory((Split-Path $script:monCachePath));[IO.File]::WriteAllText($script:monCachePath,$json)}catch{}
            $script:monCloudNext=$now.AddHours(12)
        }catch{
            $script:monCloudState=if($script:monRanges.Count){'Cached'}else{'Unavailable'}
            $script:monCloudNext=$now.AddMinutes(5)
        }finally{$j.Client.Dispose()}
        return
    }
    if($now -lt $script:monCloudNext){return}
    if(!$script:monRanges.Count -and (Test-Path -LiteralPath $script:monCachePath)){
        try{Import-ArcCloud ([IO.File]::ReadAllText($script:monCachePath));$script:monCloudState='Cached'}catch{}
    }
    $wc=$null
    try{
        [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $wc=New-Object Net.WebClient
        $task=$wc.DownloadStringTaskAsync([Uri]'https://www.gstatic.com/ipranges/cloud.json')
        $script:monCloudJob=@{Client=$wc; Task=$task; Start=$now}
        if(!$script:monRanges.Count){$script:monCloudState='Downloading'}
    }catch{if($wc){$wc.Dispose()};$script:monCloudState=if($script:monRanges.Count){'Cached'}else{'Unavailable'};$script:monCloudNext=$now.AddMinutes(5)}
}
function Read-ArcServerSnapshot([string]$Text){
    if($Text -notmatch '(?m)^ARC-GUI/1\r?$'){throw 'Unexpected server response'}
    $result=@{}; $address=$null
    foreach($line in ($Text -split '\r?\n')){
        if($line -match '^dst=([0-9.]+)\s*$'){
            $address=$Matches[1];if(!(Test-RouterIP $address)){$address=$null;continue}
            if(!$result.ContainsKey($address)){$result[$address]=@{Out=[uint64]0; In=[uint64]0; Flows=0; OutKnown=$false; InKnown=$false}}
            $result[$address].Flows++;continue
        }
        if(!$address){continue}
        if($line -match '^Outgoing:\s+packets=\d+\s+bytes=(\d+)\s*$'){$result[$address].Out+=[uint64]$Matches[1];$result[$address].OutKnown=$true}
        elseif($line -match '^Incoming:\s+packets=\d+\s+bytes=(\d+)\s*$'){$result[$address].In+=[uint64]$Matches[1];$result[$address].InKnown=$true}
    }
    return $result
}
function Show-ArcMonitor([string]$Line1,[string]$Line2,[string]$Line3,[bool]$Active=$false){
    $monIP.Text=$Line1; $monLocation.Text=$Line2; $monDetail.Text=$Line3
    $monIP.ForeColor=if($Active){$C::FromArgb(167,226,188)}else{$muted}
}
function Reset-ArcMonitor {
    if($script:monJob){
        $p=$script:monJob.Process;try{if(!$p.HasExited){$p.Kill()}}catch{}; $p.Dispose();$script:monJob=$null
    }
    $script:monPrevious=@{};$script:monSeen=@{};$script:monPrimed=$false
}
function Update-ArcServerDisplay($Snapshot){
    $now=[DateTime]::UtcNow
    $ranked=@(foreach($address in $Snapshot.Keys){
        $row=$Snapshot[$address];$delta=0.0
        if($script:monPrimed -and $row.InKnown -and $row.In -gt 0){
            if($script:monPrevious.ContainsKey($address)){
                $old=$script:monPrevious[$address]
                if($old.InKnown){$delta+=[Math]::Max(0,([double]$row.In-[double]$old.In))}
                if($old.OutKnown -and $row.OutKnown){$delta+=[Math]::Max(0,([double]$row.Out-[double]$old.Out))}
            }else{$delta=[double]$row.In+[double]$row.Out}
        }
        if($delta -gt 0){$script:monSeen[$address]=$now}
        if($row.InKnown -and $row.In -gt 0 -and $script:monSeen.ContainsKey($address) -and ($now-$script:monSeen[$address]).TotalSeconds -le 6){
            [pscustomobject]@{Address=$address; Delta=$delta; Last=$script:monSeen[$address]; Row=$row}
        }
    })
    foreach($address in @($script:monSeen.Keys)){if(!$Snapshot.ContainsKey($address) -or ($now-$script:monSeen[$address]).TotalSeconds -gt 6){$script:monSeen.Remove($address)}}
    $script:monPrevious=$Snapshot;$script:monPrimed=$true
    if(!$ranked.Count){
        if($Snapshot.Count){Show-ArcMonitor 'Waiting for active gameplay...' 'UDP 7777 entries found; checking traffic' ('Updated '+(Get-Date -Format HH:mm:ss))}
        else{Show-ArcMonitor 'No active game server' 'Waiting for UDP 7777 traffic' ('Updated '+(Get-Date -Format HH:mm:ss))}
        return
    }
    $best=@($ranked|Sort-Object @{Expression='Delta';Descending=$true},@{Expression='Last';Descending=$true},Address)[0]
    $location=Get-ArcServerLocation $best.Address
    $other=if($ranked.Count -gt 1){" | +$($ranked.Count-1) active IP(s)"}else{''}
    $fresh=if($script:monCloudState -eq 'Cached'){' | cached map'}else{''}
    Show-ArcMonitor ($best.Address+':7777') $location ("TX {0:N0} B / RX {1:N0} B{2}{3} | {4}" -f $best.Row.Out,$best.Row.In,$other,$fresh,(Get-Date -Format HH:mm:ss)) $true
}
function Update-ArcMonitor {
    Update-ArcCloud
    $now=[DateTime]::UtcNow;$router=$ip.Text.Trim()
    if($script:monRouter -ne $router){Reset-ArcMonitor;$script:monRouter=$router;$script:monNext=$now}
    if($script:busy){Reset-ArcMonitor;Show-ArcMonitor 'Monitoring paused' 'Router operation in progress' 'Resumes automatically';$script:monNext=$now;return}
    if(!$monEnable.Checked){Reset-ArcMonitor;Show-ArcMonitor 'Monitoring paused' 'Live monitor switched off' '';return}
    if(!(Test-RouterIP $router)){Show-ArcMonitor 'Invalid router address' 'Enter the router IPv4 address' '';return}
    $key=Get-ArcKeyPath $router
    if(!(Test-Path -LiteralPath $key)){Show-ArcMonitor 'SSH access required' 'Click Set up access' '';return}
    if($script:monJob){
        $j=$script:monJob
        if(!$j.Process.HasExited -or !$j.Out.IsCompleted -or !$j.Err.IsCompleted){
            if(($now-$j.Start).TotalSeconds -lt 12){return}
            Reset-ArcMonitor;Show-ArcMonitor 'Router monitor timed out' 'Check LAN / SSH access' 'Retrying automatically';$script:monNext=$now.AddSeconds(10);return
        }
        $script:monJob=$null
        try{
            if($j.Process.ExitCode -ne 0){throw 'SSH failed'}
            $snapshot=Read-ArcServerSnapshot ($j.Out.GetAwaiter().GetResult())
            Update-ArcServerDisplay $snapshot
        }catch{Reset-ArcMonitor;Show-ArcMonitor 'Server monitor unavailable' 'Check router access / Refresh status' 'Retrying automatically';$script:monNext=$now.AddSeconds(10)}
        finally{$j.Process.Dispose()}
        return
    }
    if($now -lt $script:monNext){return}
    $script:monNext=$now.AddSeconds(2)
    try{
        $ssh=(Get-Command ssh.exe -ErrorAction Stop).Source
        $p=New-NativeProcess $ssh @('-T','-i',$key,'-o','IdentitiesOnly=yes','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ClearAllForwardings=yes','-o','ConnectTimeout=5','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=1',"root@$router",'server') $true
        $script:monJob=@{Process=$p;Out=$p.StandardOutput.ReadToEndAsync();Err=$p.StandardError.ReadToEndAsync();Start=$now}
    }catch{Reset-ArcMonitor;Show-ArcMonitor 'Server monitor unavailable' 'Check Windows OpenSSH Client' 'Retrying automatically';$script:monNext=$now.AddSeconds(10)}
}
function Stop-ArcMonitor {
    Reset-ArcMonitor
    if($script:monCloudJob){try{$script:monCloudJob.Client.CancelAsync()}catch{};$script:monCloudJob.Client.Dispose();$script:monCloudJob=$null}
}
