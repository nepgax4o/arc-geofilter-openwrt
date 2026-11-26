# Shared Windows PowerShell 5.1 helpers.
function Test-RouterIP([string]$IP) {
    $parsed = $null
    return ($IP -match '^\d{1,3}(\.\d{1,3}){3}$' -and [Net.IPAddress]::TryParse($IP,[ref]$parsed) -and $parsed.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork -and $parsed.ToString() -eq $IP)
}
function Get-ArcKeyPath([string]$IP) {
    return (Join-Path (Join-Path $env:LOCALAPPDATA 'ARC-Geo-Filter-V4') ('arc-gui-' + $IP + '-ed25519'))
}
# Encode one Windows native argument (CommandLineToArgvW quoting rules).
function Quote-Native([string]$Value) {
    $s = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $s = [regex]::Replace($s, '(\\+)$', '$1$1')
    return ('"' + $s + '"')
}
function New-NativeProcess([string]$Exe, [string[]]$Arguments, [bool]$Capture) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = (($Arguments | ForEach-Object { Quote-Native $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $Capture
    $psi.RedirectStandardOutput = $Capture
    $psi.RedirectStandardError = $Capture
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $psi
    [void]$p.Start()
    return $p
}
function Quote-Sh([string]$Value) {
    return ("'" + $Value.Replace("'", "'\''") + "'")
}
function Invoke-Captured([string]$Exe,[string[]]$Arguments) {
    $p = New-NativeProcess $Exe $Arguments $true
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    $p.WaitForExit()
    $result = [pscustomobject]@{ Code=$p.ExitCode; Out=$o.GetAwaiter().GetResult(); Err=$e.GetAwaiter().GetResult() }
    $p.Dispose(); return $result
}
