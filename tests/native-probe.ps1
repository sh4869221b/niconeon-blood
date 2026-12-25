#requires -Version 7.2
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{64}$')][string]$Sha256)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$path = (Resolve-Path (Join-Path $PSScriptRoot '../dist/NiconeonProbe.exe')).Path
if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $Sha256) {
    throw 'Native integration executable does not match the build.'
}
$trial = Join-Path ([IO.Path]::GetTempPath()) ('NiconeonProbe-' + [guid]::NewGuid().ToString('N'))
$isolated = Join-Path $trial 'NiconeonBlood'
[void][IO.Directory]::CreateDirectory($isolated)
$shared = Join-Path $trial 'original.json'
[IO.File]::WriteAllText($shared, 'synthetic')
$null = New-Item -ItemType HardLink -Path (Join-Path $isolated 'shared.json') -Target $shared
$start = [Diagnostics.ProcessStartInfo]::new()
$start.Environment['NICONEON_PROBE_SHARED'] = '1'
$start.FileName = $path
$start.UseShellExecute = $false
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$start.ArgumentList.Add('--profile-dir')
$start.ArgumentList.Add($trial)
$start.ArgumentList.Add((Resolve-Path (Join-Path $PSScriptRoot '../testdata/silent.mp4')).Path)
$p = [Diagnostics.Process]::Start($start)
$out = $p.StandardOutput.ReadToEndAsync()
$err = $p.StandardError.ReadToEndAsync()
try {
    if (-not $p.WaitForExit(200000)) { throw 'Native integration timeout' }
    $trace = $out.GetAwaiter().GetResult()
    $trace -split '\r?\n' | Where-Object { $_ -cmatch '^probe=[a-zA-Z0-9_-]+$' } | Write-Output
    if ($p.ExitCode -ne 0 -or $trace -notmatch 'probe=complete' -or $trace -notmatch 'probe=fullscreen-focus-ok') {
        throw "Native integration failed, exit code $($p.ExitCode)"
    }
    if ($trace -notmatch 'probe=profile-hardlink-refused' -or [IO.File]::ReadAllText($shared) -cne 'synthetic') {
        throw 'A shared profile file was accepted or modified.'
    }
    if ($trace -notmatch 'probe=file-only-default-cancel-ok' -or $trace -notmatch 'probe=changed-item-retained' -or
        $trace -notmatch 'probe=temporary-file-permanent-ok' -or $trace -notmatch 'probe=file-actions-ok') {
        throw 'NTFS file operation checks did not complete.'
    }
    if ($trace -match 'probe=recycle-unavailable-original-intact') {
        Write-Warning 'Recycle Bin unavailable. The synthetic original survived, positive transfer remains unverified.'
    }
    if ($trace -match 'probe=webview2-skipped') {
        Write-Warning 'The runner cannot exercise the installed Evergreen client. Manual verification remains necessary.'
    }
} finally {
    if (-not $p.HasExited) { $p.Kill($true) }
    $p.Dispose()
}
