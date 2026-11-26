# Local-only publisher. Review source before publishing; no credentials stored here.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
function Run-Checked([string]$Program, [string[]]$Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed (exit $LASTEXITCODE)." }
}
try {
    $git = (Get-Command git.exe -ErrorAction Stop).Source
    $gh = (Get-Command gh.exe -ErrorAction Stop).Source
    if (Test-Path -LiteralPath '.git') { throw 'This folder is already a Git repository. See PUBLISHING.md for existing repository instructions.' }
    $parent = & $git rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -eq 0) { throw 'This folder is inside an existing Git repository. Extract to a separate folder.' }
    $name = (Read-Host 'Repository name [arc-geofilter-openwrt]').Trim()
    if (!$name) { $name = 'arc-geofilter-openwrt' }
    if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$') { throw 'Invalid repository name; use a name without owner or URL.' }
    $visibility = (Read-Host 'Visibility: PRIVATE (default) or PUBLIC').Trim().ToLowerInvariant()
    if (!$visibility) { $visibility = 'private' }
    if ($visibility -notin @('private','public')) { throw 'Choose private or public.' }
    Write-Host 'Authentication stays in your local GitHub CLI. If prompted, sign in through your browser.'
    & $gh auth status --hostname github.com
    if ($LASTEXITCODE -ne 0) { Run-Checked $gh @('auth','login','--hostname','github.com','--web','--git-protocol','https') }
    $owner = (& $gh api --hostname github.com user --jq '.login' | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $owner -notmatch '^[A-Za-z0-9-]+$') { throw 'Could not verify signed-in GitHub account.' }
    Write-Host "Target: https://github.com/$owner/$name ($visibility)" -ForegroundColor Cyan
    Write-Host 'Only the explicit source file list is staged. Review the files and license first.'
    if ((Read-Host 'Type PUBLISH to create and push this repository') -cne 'PUBLISH') { Write-Host 'Cancelled. Nothing published.'; exit 0 }
    $files = @('README.md','LICENSE','CHANGELOG.md','PUBLISHING.md','.gitignore','.gitattributes','install.sh','uninstall.sh','Publish-to-GitHub.cmd','Publish-to-GitHub.ps1','router/arc-geo','router/arc-geo-regions','windows/ARC-Geo-Control.ps1','windows/Common.ps1','windows/Server-Monitor.ps1','windows/Setup-Access.ps1','windows/Start-ARC-Geo-Control.cmd','windows/arc-geo-gui-remote','windows/README.txt','windows/regions.csv','tests/test_core.py','.github/workflows/checks.yml')
    foreach ($file in $files) { if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing project file: $file" } }
    Run-Checked $git @('init','-b','main')
    Run-Checked $git (@('add','--') + $files)
    Run-Checked $git @('update-index','--chmod=+x','install.sh','uninstall.sh','router/arc-geo','windows/arc-geo-gui-remote')
    Run-Checked $git @('diff','--cached','--stat')
    Run-Checked $git @('commit','-m','Initial public beta: ARC Geo-Filter V4.0')
    Run-Checked $gh @('auth','setup-git','--hostname','github.com')
    Run-Checked $gh @('repo','create',"$owner/$name", "--$visibility",'--source','.','--remote','origin','--push','--description','Regional UDP latency-probe filtering for ARC Raiders on OpenWrt, with optional Windows GUI.')
    Write-Host "Published: https://github.com/$owner/$name" -ForegroundColor Green
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'See PUBLISHING.md. If Git or gh is missing, use the manual upload option. If a local commit or repository was created before an error, inspect it before retrying.'
    exit 1
}
