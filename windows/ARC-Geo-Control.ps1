# Windows PowerShell 5.1 / WinForms, no external modules.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot 'Common.ps1')
[System.Windows.Forms.Application]::EnableVisualStyles()
$script:regions = @(Import-Csv -LiteralPath (Join-Path $PSScriptRoot 'regions.csv'))
$script:known = @{}; foreach ($r in $script:regions) { $script:known[$r.Shortcut] = $r }
$script:selected = @{}; $script:baseline = @{}; $script:ports = @{}
$script:synced = $false; $script:busy = $false; $script:rendering = $false; $script:portWarning = $false
$script:job = $null; $script:setupProcess = $null
$script:currentRouter = ''
$C = [Drawing.Color]; $P = [Windows.Forms.Padding]
$bg = $C::FromArgb(22,28,36); $panelColor = $C::FromArgb(33,42,53); $fg = $C::FromArgb(236,241,247); $muted = $C::FromArgb(172,188,205); $blue = $C::FromArgb(157,198,255)
$form = New-Object Windows.Forms.Form
$form.Text = 'ARC Geo-Filter | OpenWrt - Windows control panel V4.0 beta'
$form.StartPosition = 'CenterScreen'; $form.Size = New-Object Drawing.Size(1120,820); $form.MinimumSize = New-Object Drawing.Size(930,700)
$form.Font = New-Object Drawing.Font('Segoe UI',10); $form.BackColor=$bg; $form.ForeColor=$fg
$form.AutoScaleMode = 'Dpi'
function New-Button([string]$Text,[int]$Width=125) {
    $b=New-Object Windows.Forms.Button; $b.Text=$Text; $b.Width=$Width; $b.Height=34; $b.FlatStyle='Flat'; $b.BackColor=$panelColor; $b.ForeColor=$fg; $b.Margin=New-Object Windows.Forms.Padding(3,3,3,3); return $b
}
function New-Label([string]$Text) {
    $l=New-Object Windows.Forms.Label; $l.Text=$Text; $l.AutoSize=$true; $l.Margin=New-Object Windows.Forms.Padding(4,10,4,3); return $l
}
function New-Strip {
    $pnl=New-Object Windows.Forms.FlowLayoutPanel; $pnl.Dock='Fill'; $pnl.WrapContents=$false; $pnl.AutoScroll=$true; $pnl.Padding=New-Object Windows.Forms.Padding(4,2,4,2); return $pnl
}
$layout=New-Object Windows.Forms.TableLayoutPanel
$layout.Dock='Fill'; $layout.Padding=New-Object Windows.Forms.Padding(13); $layout.ColumnCount=1; $layout.RowCount=8
foreach($height in @(103,46,44,30)) { [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',$height))) }
[void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent',100)))
foreach($height in @(45,27,140)) { [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',$height))) }
$form.Controls.Add($layout)
$header=New-Object Windows.Forms.TableLayoutPanel; $header.Dock='Fill'; $header.ColumnCount=2; $header.RowCount=1
[void]$header.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',57)))
[void]$header.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',43)))
$layout.Controls.Add($header,0,0)
$title=New-Object Windows.Forms.Label; $title.Text='ARC Geo-Filter  /  Direct router control'; $title.Font=New-Object Drawing.Font('Segoe UI',19,[Drawing.FontStyle]::Bold); $title.Dock='Fill'; $title.TextAlign='MiddleLeft'; $header.Controls.Add($title,0,0)
$monPanel=New-Object Windows.Forms.TableLayoutPanel; $monPanel.Dock='Fill'; $monPanel.BackColor=$panelColor; $monPanel.Padding=New-Object Windows.Forms.Padding(9,3,9,3); $monPanel.RowCount=4; $monPanel.ColumnCount=1
foreach($h in @(22,26,22,19)){[void]$monPanel.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',$h)))}
$header.Controls.Add($monPanel,1,0)
$monEnable=New-Object Windows.Forms.CheckBox; $monEnable.Text='LIVE GAME SERVER  /  UDP 7777'; $monEnable.Checked=$true; $monEnable.Dock='Fill'; $monEnable.Margin=New-Object Windows.Forms.Padding(0); $monEnable.ForeColor=$blue; $monEnable.Font=New-Object Drawing.Font('Segoe UI',9,[Drawing.FontStyle]::Bold); $monPanel.Controls.Add($monEnable,0,0)
$monIP=New-Object Windows.Forms.Label; $monIP.Text='Connecting...'; $monIP.Dock='Fill'; $monIP.Margin=New-Object Windows.Forms.Padding(0); $monIP.Font=New-Object Drawing.Font('Segoe UI',13,[Drawing.FontStyle]::Bold); $monIP.AutoEllipsis=$true; $monPanel.Controls.Add($monIP,0,1)
$monLocation=New-Object Windows.Forms.Label; $monLocation.Text='Waiting for router'; $monLocation.Dock='Fill'; $monLocation.Margin=New-Object Windows.Forms.Padding(0); $monLocation.AutoEllipsis=$true; $monLocation.Font=New-Object Drawing.Font('Segoe UI',10); $monPanel.Controls.Add($monLocation,0,2)
$monDetail=New-Object Windows.Forms.Label; $monDetail.Dock='Fill'; $monDetail.Margin=New-Object Windows.Forms.Padding(0); $monDetail.AutoEllipsis=$true; $monDetail.ForeColor=$muted; $monDetail.Font=New-Object Drawing.Font('Segoe UI',8); $monPanel.Controls.Add($monDetail,0,3)
. (Join-Path $PSScriptRoot 'Server-Monitor.ps1')
$conn=New-Strip; $layout.Controls.Add($conn,0,1)
$conn.Controls.Add((New-Label 'Router IP'))
$ip=New-Object Windows.Forms.TextBox; $ip.Width=140; $ip.Text='192.168.1.1'; $ip.Margin=New-Object Windows.Forms.Padding(3,7,8,3); $conn.Controls.Add($ip)
$setup=New-Button 'Set up access' 125; $refresh=New-Button 'Refresh status' 125; $revoke=New-Button 'Revoke access' 125
$conn.Controls.AddRange(@($setup,$refresh,$revoke))
$conn.Controls.Add((New-Label 'SSH: root / port 22'))
$toolbar=New-Strip; $layout.Controls.Add($toolbar,0,2)
$toolbar.Controls.Add((New-Label 'Region'))
$group=New-Object Windows.Forms.ComboBox; $group.DropDownStyle='DropDownList'; $group.Width=137; $group.Margin=New-Object Windows.Forms.Padding(3,7,4,3)
[void]$group.Items.AddRange(@('Europe','All regions','Middle East','Asia','North America','South America','Australia','Africa')); $group.SelectedIndex=0; $toolbar.Controls.Add($group)
$search=New-Object Windows.Forms.TextBox; $search.Width=145; $search.Margin=New-Object Windows.Forms.Padding(3,7,4,3); $toolbar.Controls.Add((New-Label 'Search')); $toolbar.Controls.Add($search)
$sort=New-Object Windows.Forms.ComboBox; $sort.DropDownStyle='DropDownList'; $sort.Width=125; $sort.Margin=New-Object Windows.Forms.Padding(3,7,4,3); [void]$sort.Items.AddRange(@('Median latency','Location','Region code')); $sort.SelectedIndex=0; $toolbar.Controls.Add($sort)
$preset=New-Button 'Belgium + Finland' 152; $clear=New-Button 'Allow all listed' 130; $toolbar.Controls.AddRange(@($preset,$clear))
$summary=New-Object Windows.Forms.Label; $summary.Dock='Fill'; $summary.ForeColor=$muted; $summary.TextAlign='MiddleLeft'; $layout.Controls.Add($summary,0,3)
$grid=New-Object Windows.Forms.DataGridView
$grid.Dock='Fill'; $grid.AllowUserToAddRows=$false; $grid.AllowUserToDeleteRows=$false; $grid.AllowUserToResizeRows=$false; $grid.RowHeadersVisible=$false; $grid.SelectionMode='FullRowSelect'; $grid.MultiSelect=$false; $grid.AutoSizeColumnsMode='Fill'; $grid.BackgroundColor=$panelColor; $grid.GridColor=$C::FromArgb(55,67,81); $grid.BorderStyle='None'; $grid.EnableHeadersVisualStyles=$false; $grid.ColumnHeadersHeight=35; $grid.RowTemplate.Height=29
$grid.DefaultCellStyle.BackColor=$panelColor; $grid.DefaultCellStyle.ForeColor=$fg; $grid.DefaultCellStyle.SelectionBackColor=$C::FromArgb(49,70,96); $grid.DefaultCellStyle.SelectionForeColor=$fg; $grid.AlternatingRowsDefaultCellStyle.BackColor=$C::FromArgb(29,37,47); $grid.ColumnHeadersDefaultCellStyle.BackColor=$bg; $grid.ColumnHeadersDefaultCellStyle.ForeColor=$fg
$cb=New-Object Windows.Forms.DataGridViewCheckBoxColumn; $cb.Name='Block'; $cb.HeaderText='Block'; $cb.FillWeight=42; $cb.SortMode='NotSortable'; [void]$grid.Columns.Add($cb)
foreach($def in @(@('Location','Location',180),@('Shortcut','Shortcut',65),@('Code','Cloud region',132),@('Median','Median ms',65),@('Actual','Router state',82))) {
    $col=New-Object Windows.Forms.DataGridViewTextBoxColumn; $col.Name=$def[0]; $col.HeaderText=$def[1]; $col.FillWeight=$def[2]; $col.ReadOnly=$true; $col.SortMode='NotSortable'; [void]$grid.Columns.Add($col)
}
$layout.Controls.Add($grid,0,4)
$actions=New-Strip; $layout.Controls.Add($actions,0,5)
$apply=New-Button 'Apply selections' 155; $apply.BackColor=$blue; $apply.ForeColor=$bg
$off=New-Button 'Emergency OFF' 150; $off.ForeColor=$C::FromArgb(255,177,170)
$counters=New-Button 'Packet counters' 140; $server=New-Button 'Current game server' 165
$actions.Controls.AddRange(@($apply,$off,$counters,$server))
$hint=New-Object Windows.Forms.Label; $hint.Text='Optional local cloud medians (regions.csv) | UDP 7600 only | Gameplay 7777 unaffected by these rules'; $hint.Dock='Fill'; $hint.ForeColor=$muted; $layout.Controls.Add($hint,0,6)
$log=New-Object Windows.Forms.TextBox; $log.Dock='Fill'; $log.Multiline=$true; $log.ReadOnly=$true; $log.ScrollBars='Vertical'; $log.BackColor=$C::FromArgb(13,18,24); $log.ForeColor=$fg; $log.Font=New-Object Drawing.Font('Consolas',10); $layout.Controls.Add($log,0,7)
function Write-Log([string]$Message) { $Message=$Message -replace '\r?\n',"`r`n"; $log.AppendText("[$(Get-Date -Format HH:mm:ss)] $Message`r`n"); $log.SelectionStart=$log.TextLength; $log.ScrollToCaret() }
function Update-Controls {
    $ip.Enabled=!$script:busy; $setup.Enabled=!$script:busy; $refresh.Enabled=!$script:busy; $revoke.Enabled=!$script:busy
    $grid.Enabled=!$script:busy -and $script:synced; $preset.Enabled=$grid.Enabled; $clear.Enabled=$grid.Enabled
    $apply.Enabled=$grid.Enabled -and !$script:portWarning; $off.Enabled=!$script:busy; $counters.Enabled=!$script:busy; $server.Enabled=!$script:busy
    $unknown=@($script:baseline.Keys | Where-Object { !$script:known.ContainsKey($_) }).Count
    $state=if($script:busy){'Working...'}elseif($script:synced){'Synced'}else{'Not synced - click Refresh status'}
    if($script:portWarning){$state+=' | Unexpected port - Apply disabled; use Emergency OFF or inspect router'}
    $summary.Text="$state   |   Desired blocked: $($script:selected.Count)   |   Router blocked: $($script:baseline.Count)   |   Unlisted blocked: $unknown"
}
function Render-Grid {
    $script:rendering=$true
    try {
        $grid.Rows.Clear(); $q=$search.Text.Trim(); $g=[string]$group.SelectedItem
        $rows=@($script:regions | Where-Object { ($g -eq 'All regions' -or $_.Group -eq $g) -and (!$q -or (($_.Location+' '+$_.Shortcut+' '+$_.Code).IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0)) })
        if($sort.SelectedIndex -eq 0){ $rows=@($rows | Sort-Object @{Expression={if($_.MedianMs){[double]::Parse($_.MedianMs,[Globalization.CultureInfo]::InvariantCulture)}else{99999}}},Location) } elseif($sort.SelectedIndex -eq 1){$rows=@($rows | Sort-Object Location)}else{$rows=@($rows | Sort-Object Code)}
        foreach($r in $rows){
            $actual=if(!$script:synced){'Unknown'}elseif($script:baseline.ContainsKey($r.Shortcut)){'BLOCKED'}else{'ALLOWED'}
            $median=if($r.MedianMs){$r.MedianMs}else{'-'}
            $idx=$grid.Rows.Add([object[]]@($script:selected.ContainsKey($r.Shortcut),$r.Location,$r.Shortcut,$r.Code,$median,$actual))
            $grid.Rows[$idx].Tag=$r.Shortcut
            if($actual -eq 'BLOCKED'){$grid.Rows[$idx].Cells['Actual'].Style.ForeColor=$C::FromArgb(255,177,170)}elseif($actual -eq 'ALLOWED'){$grid.Rows[$idx].Cells['Actual'].Style.ForeColor=$C::FromArgb(167,226,188)}
        }
    } finally { $script:rendering=$false }
    Update-Controls
}
function Read-Status([string]$Text) {
    if($Text -notmatch '(?m)^ARC-GUI/1\r?$'){throw 'Missing restricted helper response. Run Set up access.'}
    if($Text -notmatch '(?m)^SHORTCUT\s+STATE\s+PORT\s+LOCATION\s*\r?$'){throw 'Unexpected status response. No changes will be made.'}
    $next=@{}; $nextPorts=@{}; $warn=$false
    foreach($line in ($Text -split '\r?\n')){
        if(!$line.Trim() -or $line -match '^ARC-GUI/1$|^SHORTCUT\s+STATE\s+PORT\s+LOCATION\s*$|^-+$'){continue}
        if($line -notmatch '^([a-z0-9-]+)\s+(BLOCKED|ALLOWED)\s+(\S+)\s+.+$'){throw "Unrecognized status line: $line"}
        $token=$Matches[1]; $state=$Matches[2]; $port=$Matches[3]
        if($nextPorts.ContainsKey($token)){throw "Duplicate region in router status: $token"}; $nextPorts[$token]=$port
        if($state -eq 'BLOCKED'){$next[$token]=$true; if($port -ne '7600'){$warn=$true}}
    }
    $script:baseline=$next; $script:selected=@{}; foreach($k in $next.Keys){if($script:known.ContainsKey($k)){$script:selected[$k]=$true}}
    $script:ports=$nextPorts; $script:portWarning=$warn; $script:synced=$true; $script:currentRouter=$ip.Text.Trim()
    Render-Grid
}
function Start-SSH([string]$Command,[string]$Kind) {
    if($script:busy){return}
    try {
        $router=$ip.Text.Trim(); if(!(Test-RouterIP $router)){throw 'Invalid router IPv4 address.'}
        $key=Get-ArcKeyPath $router; if(!(Test-Path -LiteralPath $key)){throw 'No dedicated key found. Click Set up access first.'}
        $ssh=(Get-Command ssh.exe -ErrorAction Stop).Source
        $p=New-NativeProcess $ssh @('-T','-i',$key,'-o','IdentitiesOnly=yes','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ClearAllForwardings=yes','-o','ConnectTimeout=8','-o','ServerAliveInterval=10','-o','ServerAliveCountMax=3',"root@$router",$Command) $true
        $script:job=@{Process=$p; Out=$p.StandardOutput.ReadToEndAsync(); Err=$p.StandardError.ReadToEndAsync(); Kind=$Kind; Router=$router}
        $script:busy=$true; Update-Controls; Write-Log "Router $router - $Kind started."
    }catch{Write-Log "ERROR: $($_.Exception.Message)"; if($Kind -in @('Refresh','Apply','Emergency OFF')){$script:synced=$false; Render-Grid}}
}
function Confirm-Action([string]$Text) { return ([Windows.Forms.MessageBox]::Show($form,$Text,'ARC Geo-Filter','YesNo','Warning') -eq [Windows.Forms.DialogResult]::Yes) }
function Start-Setup([bool]$Remove) {
    try {
        $router=$ip.Text.Trim(); if(!(Test-RouterIP $router)){throw 'Invalid router IPv4 address.'}
        $null=Get-Command ssh.exe -ErrorAction Stop
        $msg=if($Remove){'Revoke the dedicated GUI key on this router? Existing filter settings will remain.'}else{'Set up a dedicated passwordless key restricted to Geo-Filter commands? You will be asked for normal router credentials in a separate window. Verify the host fingerprint if prompted.'}
        if(!(Confirm-Action $msg)){return}
        $argv=@('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PSScriptRoot 'Setup-Access.ps1'),'-RouterIP',$router); if($Remove){$argv+='-Remove'}
        $script:setupProcess=Start-Process -FilePath 'powershell.exe' -ArgumentList (($argv|ForEach-Object{Quote-Native $_}) -join ' ') -PassThru
        $script:busy=$true; $script:synced=$false; Render-Grid; Write-Log 'Complete the one-time setup in the new window.'
    }catch{Write-Log "ERROR: $($_.Exception.Message)"}
}
$grid.add_CurrentCellDirtyStateChanged({if($grid.IsCurrentCellDirty){[void]$grid.CommitEdit([Windows.Forms.DataGridViewDataErrorContexts]::Commit)}})
$grid.add_CellValueChanged({param($sender,$e) if(!$script:rendering -and $e.RowIndex -ge 0 -and $e.ColumnIndex -eq 0){$row=$grid.Rows[$e.RowIndex];$id=[string]$row.Tag;if($id){if([bool]$row.Cells[0].Value){$script:selected[$id]=$true}else{$script:selected.Remove($id)};Update-Controls}}})
$group.add_SelectedIndexChanged({Render-Grid}); $sort.add_SelectedIndexChanged({Render-Grid}); $search.add_TextChanged({Render-Grid})
$ip.add_TextChanged({$script:synced=$false;$script:baseline=@{};$script:selected=@{};$script:portWarning=$false;Render-Grid})
$preset.add_Click({$script:selected=@{be=$true;fi=$true};Render-Grid})
$clear.add_Click({$script:selected=@{};Render-Grid})
$setup.add_Click({Start-Setup $false}); $revoke.add_Click({Start-Setup $true}); $refresh.add_Click({Start-SSH 'status' 'Refresh'})
$counters.add_Click({Start-SSH 'counters' 'Packet counters'}); $server.add_Click({Start-SSH 'server' 'Game server'})
$off.add_Click({if(Confirm-Action 'Disable ALL ARC regional filters, including unlisted regions? Finish your raid and close ARC Raiders first.') {Start-SSH 'off' 'Emergency OFF'}})
$apply.add_Click({
    if(!$script:synced -or $script:currentRouter -ne $ip.Text.Trim()){Write-Log 'Refresh router state first.';return}
    [void]$grid.EndEdit()
    $desired=@{}; foreach($k in $script:selected.Keys){$desired[$k]=$true}; foreach($k in $script:baseline.Keys){if(!$script:known.ContainsKey($k)){$desired[$k]=$true}}
    $enable=@($desired.Keys|Where-Object{!$script:baseline.ContainsKey($_)}|Sort-Object); $disable=@($script:baseline.Keys|Where-Object{!$desired.ContainsKey($_)}|Sort-Object)
    if(!$enable.Count -and !$disable.Count){Write-Log 'No changes needed.';return}
    if(!(Confirm-Action "Finish your raid and close ARC Raiders before applying.`r`n`r`nBlock: $($enable -join ', ')`r`nAllow: $($disable -join ', ')`r`n`r`nContinue?")){return}
    $old=($script:baseline.Keys|Sort-Object)-join ',';if(!$old){$old='-'}
    $new=($desired.Keys|Sort-Object)-join ',';if(!$new){$new='-'}
    Start-SSH "apply $old $new" 'Apply'
})
$timer=New-Object Windows.Forms.Timer; $timer.Interval=250
$timer.add_Tick({
    if($script:setupProcess -and $script:setupProcess.HasExited){$script:setupProcess.Dispose();$script:setupProcess=$null;$script:busy=$false;Update-Controls;Write-Log 'Setup window closed. Refresh status to verify access.'}
    if(!$script:job -or !$script:job.Process.HasExited -or !$script:job.Out.IsCompleted -or !$script:job.Err.IsCompleted){return}
    $j=$script:job;$script:job=$null;$script:busy=$false
    try {
        $out=$j.Out.GetAwaiter().GetResult();$err=$j.Err.GetAwaiter().GetResult();$code=$j.Process.ExitCode
        if($err.Trim()){Write-Log $err.Trim()}
        if($code -ne 0){throw "SSH/command returned $code. Refresh before further changes. If access was not set up, use Set up access."}
        if($j.Kind -in @('Refresh','Apply','Emergency OFF')){Read-Status $out;Write-Log "Verified router status:`r`n$($out.Trim())"}else{if($out -notmatch '(?m)^ARC-GUI/1\r?$'){throw 'Unexpected remote response.'};$body=($out -replace '(?m)^ARC-GUI/1\r?\n?','').Trim();if(!$body){$body='No matching entries.'};Write-Log $body}
    }catch{Write-Log "ERROR: $($_.Exception.Message)";if($j.Kind -in @('Refresh','Apply','Emergency OFF')){$script:synced=$false;Render-Grid}}
    finally{$j.Process.Dispose();Update-Controls}
})
$form.add_FormClosing({param($sender,$e) if($script:busy){$e.Cancel=$true;Write-Log 'Wait for the active router operation or setup window to finish before closing.'}})
$monitorTimer=New-Object Windows.Forms.Timer; $monitorTimer.Interval=250
$monitorTimer.add_Tick({try{Update-ArcMonitor}catch{Reset-ArcMonitor;Show-ArcMonitor 'Server monitor error' 'Retrying automatically' ''; $script:monNext=[DateTime]::UtcNow.AddSeconds(10)}})
$monEnable.add_CheckedChanged({Reset-ArcMonitor; $script:monNext=[DateTime]::MinValue})
$timer.Start();$monitorTimer.Start();Render-Grid;Write-Log 'First use: Set up access, then Refresh status. Selections are never applied automatically.'
[void]$form.ShowDialog();$monitorTimer.Stop();$monitorTimer.Dispose();Stop-ArcMonitor;$timer.Stop();$timer.Dispose();$form.Dispose()
