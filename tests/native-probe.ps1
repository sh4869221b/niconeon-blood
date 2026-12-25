#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{64}$')][string]$Sha256,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{64}$')][string]$ZipSha256
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$path = (Resolve-Path (Join-Path $PSScriptRoot '../dist/NiconeonProbe.exe')).Path
if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $Sha256) {
    throw 'Native integration executable does not match the build.'
}
$trial = Join-Path ([IO.Path]::GetTempPath()) ('NiconeonProbe-' + [guid]::NewGuid().ToString('N'))
$zip = Join-Path $PSScriptRoot '../dist/Niconeon-Blood-win-x64.zip'
if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $ZipSha256) { throw 'Portable hash mismatch' }
$portable = Join-Path $trial 'reopen'
Expand-Archive -LiteralPath $zip -DestinationPath $portable
$integration = Join-Path $trial 'integration'
[void][IO.Directory]::CreateDirectory($integration)
Copy-Item -LiteralPath (Join-Path $portable 'NOTICES.md') -Destination $integration
Copy-Item -LiteralPath (Join-Path $portable 'notices') -Recurse -Destination $integration
Copy-Item -LiteralPath $path -Destination $integration
$path = Join-Path $integration 'NiconeonProbe.exe'
$isolated = Join-Path $trial 'NiconeonBlood'
[void][IO.Directory]::CreateDirectory($isolated)
$shared = Join-Path $trial 'original.json'
[IO.File]::WriteAllText($shared, 'synthetic')
$null = New-Item -ItemType HardLink -Path (Join-Path $isolated 'shared.json') -Target $shared
$start = [Diagnostics.ProcessStartInfo]::new()
$start.Environment['NICONEON_PROBE_SHARED'] = '1'
$start.Environment['NICONEON_TEST_VOICE'] = '1'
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
    if ($trace -match 'probe=voice-endpoint-unavailable') {
        Write-Warning 'No XAudio2 device for real voice handoff. The detached-control path is checked independently.'
    } elseif ($trace -notmatch 'probe=voice-switch-and-rollback-ok') {
        throw 'The XAudio2 queue test did not complete.'
    }
    if ($trace -match 'probe=recycle-unavailable-original-intact') {
        Write-Warning 'Recycle Bin unavailable. The synthetic original survived, positive transfer remains unverified.'
    }
    if ($trace -notmatch 'probe=edit-theme-minimize-restore-ok' -or $trace -notmatch 'probe=diagnostics-and-licenses-ok') {
        throw 'The secondary window checks did not finish.'
    }
    foreach ($marker in @('shell-cancel-and-playback-ok','exit-during-shell-ok',
                          'main-loading','main-icons-ok','settings-icons-ok','keyboard-transport-hints-ok','readable-toggle-heatmap-and-seek-ok',
                          'caption-atlas-and-direct-fallback-ok','checkpoint-retained-and-seek-ok',
                          'refused-add-remove-and-reset-ok','latest-folder-and-sort-ok',
                          'virtual-folder-50000-rows-ok','manual-id-and-cache-fallback-ok','new-list-cancels-old-press-ok',
                          'staged-past-ui-cancel-ok','past-publish-cache-heatmap-ok','past-limit-intact-ok',
                          'history-list-heatmap-filter-ok','overlay-drag-block-undo-ok','cache-history-menu-ok')) {
        if ($trace -notmatch "(?m)^probe=$marker\r?$") { throw "Missing UI check $marker" }
    }
    $checkProfile = $trace -match 'probe=webview2-blank-page-ok'
    if ($checkProfile -and $trace -notmatch 'probe=webview2-folder-verified') {
        throw 'The actual user data folder and profile were not verified.'
    }
    if ($trace -match 'probe=webview2-skipped') {
        Write-Warning 'The runner cannot exercise the installed Evergreen client. Manual verification remains necessary.'
    }
} finally {
    if (-not $p.HasExited) { $p.Kill($true) }
    $p.Dispose()
}

# Reopen the profile through the actual packaged entry point, with no
# explicit movie. The probe saved a paused position and scrolled its one
# selection out of the viewport. Verify both survive another process.
$panelFile = Join-Path $isolated 'file-panel.json'
$old = Get-Content -Raw -LiteralPath $panelFile | ConvertFrom-Json
if ($old.last_time -ne 50000000 -or -not $old.top -or -not $old.selected -or $old.selected -eq $old.top) {
    throw 'Invalid initial panel fixture'
}
$start = [Diagnostics.ProcessStartInfo]::new()
$start.FileName = Join-Path $portable 'BloodNiconeon.exe'
$start.WorkingDirectory = $portable
$start.UseShellExecute = $false
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$start.ArgumentList.Add('--profile-dir')
$start.ArgumentList.Add($trial)
$start.Environment['BLOOD_POC_SECONDS'] = '3'
$start.Environment['BLOOD_TRACE'] = '1'
$p = [Diagnostics.Process]::Start($start)
$out = $p.StandardOutput.ReadToEndAsync()
$err = $p.StandardError.ReadToEndAsync()
try {
    if (-not $p.WaitForExit(45000)) { throw 'Reopen timeout' }
    $trace = $out.GetAwaiter().GetResult()
    if ($p.ExitCode -ne 0 -or $trace -notmatch '(?m)^event=start .* media_ms=5000 ' -or
        $trace -notmatch '(?m)^event=tick .* cues=1 ' -or $trace -notmatch '(?m)^event=close ') {
        throw 'The portable app did not resume at 5 s with its local comment.'
    }
    $after = Get-Content -Raw -LiteralPath $panelFile | ConvertFrom-Json
    $settings = Get-Content -Raw -LiteralPath (Join-Path $isolated 'settings.json') | ConvertFrom-Json
    if ($settings.theme -ne 2 -or $settings.volume -ne 73 -or $settings.fps -ne 30 -or $settings.font -ne 34 -or
        $settings.speed -ne 115 -or -not $settings.offline -or $settings.rates -notcontains 115) {
        throw 'Settings applied in the child window did not survive reopening'
    }
    foreach ($field in 'selected','top','last_path','width','columns','size','thumbs','folder','show') {
        if ($old.$field -cne $after.$field) { throw "Reopening changed $field" }
    }
    if ($after.last_time -lt 55000000 -or ($old.weights -join ',') -cne ($after.weights -join ',') -or
        $old.id.index -ne $after.id.index) { throw 'Panel or position did not persist' }
    Write-Output 'probe=portable-restart-at-5s-panel-restored'
} finally {
    if (-not $p.HasExited) { $p.Kill($true) }
    $p.Dispose()
}

# Only the test executable maps this inert .example origin. Do not supply
# credentials, access an account site, or reuse any real browser profile.
if ($checkProfile) {
    $session = Join-Path $trial ('NiconeonProbe-Site-' + [guid]::NewGuid().ToString('N'))
    $separate = Join-Path $trial ('NiconeonProbe-Site-' + [guid]::NewGuid().ToString('N'))
    foreach ($step in 'seed', 'verify', 'isolated', 'logout', 'cleared') {
        $start = [Diagnostics.ProcessStartInfo]::new()
        $start.FileName = $path
        $start.UseShellExecute = $false
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.Environment['NICONEON_PROFILE_STEP'] = $step
        $start.ArgumentList.Add('--profile-dir')
        if ($step -eq 'isolated') {
            $start.ArgumentList.Add($separate)
        } else {
            $start.ArgumentList.Add($session)
        }
        $p = [Diagnostics.Process]::Start($start)
        $out = $p.StandardOutput.ReadToEndAsync()
        $err = $p.StandardError.ReadToEndAsync()
        try {
            if (-not $p.WaitForExit(95000)) { throw "Profile check timed out at $step" }
            $trace = $out.GetAwaiter().GetResult()
            $trace -split '\r?\n' | Where-Object { $_ -cmatch '^probe=[a-zA-Z0-9_-]+$' } | Write-Output
            if ($p.ExitCode -ne 0 -or $trace -notmatch "(?m)^probe=profile-$step-ok\r?$") {
                throw "Profile check failed at $step, exit code $($p.ExitCode)"
            }
        } finally {
            if (-not $p.HasExited) { $p.Kill($true) }
            $p.Dispose()
        }
    }
}
