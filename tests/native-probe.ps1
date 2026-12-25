#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{64}$')][string]$Sha256,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{64}$')][string]$ZipSha256,
    [switch]$SaveFrames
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
# A junction and its harmless destination stay inside this new test tree.
# inspect_tree must look inside a hidden directory and reject the junction.
$inner = [IO.Directory]::CreateDirectory((Join-Path $isolated 'guard\sub'))
$destination = [IO.Directory]::CreateDirectory((Join-Path $trial 'synthetic-link-destination'))
$link = New-Item -ItemType Junction -Path (Join-Path $inner.FullName 'hidden') -Target $destination.FullName
$inner.Attributes = $inner.Attributes -bor [IO.FileAttributes]::Hidden
$start = [Diagnostics.ProcessStartInfo]::new()
$start.Environment['NICONEON_PROBE_SHARED'] = '1'
$start.Environment['NICONEON_TEST_VOICE'] = '1'
if ($SaveFrames) { $start.Environment['NICONEON_SAVE_FRAMES'] = '1' }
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
    if ($trace -notmatch 'probe=guest-layer-ok') {
        throw 'The offline guest service checks did not complete.'
    }
    if ($trace -notmatch 'probe=profile-hardlink-refused' -or [IO.File]::ReadAllText($shared) -cne 'synthetic') {
        throw 'A shared profile file was accepted or modified.'
    }
    if ($trace -notmatch 'probe=file-only-default-cancel-ok' -or $trace -notmatch 'probe=changed-item-retained' -or
        $trace -notmatch 'probe=temporary-file-permanent-ok' -or $trace -notmatch 'probe=file-actions-ok') {
        throw 'NTFS file operation checks did not complete.'
    }
    if ($trace -notmatch 'probe=sync-pcm-112-pitches-and-rate-ok') {
        throw 'The decoded synchronization fixture did not pass all seven pitch and timing checks.'
    }
    if ($trace -match 'probe=voice-endpoint-unavailable') {
        Write-Warning 'No XAudio2 device for real voice handoff. The detached-control path is checked independently.'
    } elseif ($trace -notmatch 'probe=voice-switch-and-rollback-ok' -or
              $trace -notmatch 'probe=refused-seek-kept-audio') {
        throw 'The XAudio2 queue test did not complete.'
    }
    if ($trace -match 'probe=recycle-unavailable-original-intact') {
        Write-Warning 'Recycle Bin unavailable. The synthetic original survived, positive transfer remains unverified.'
    }
    if ($trace -notmatch 'probe=edit-theme-minimize-restore-ok' -or $trace -notmatch 'probe=diagnostics-and-licenses-ok') {
        throw 'The secondary window checks did not finish.'
    }
    foreach ($marker in @('shell-cancel-and-playback-ok','exit-during-shell-ok','refused-seek-preserves-frame','late-first-frame-discarded',
                          'staged-rollback-preserved-session','missing-size-and-invalid-document-safe',
                          'startup-rejects-future-version',
                          'full-hd-pixel-stripes-and-portrait-ok','sdr-bars-all-28-ok',
                          'theme-notification-and-inactive-ok','settings-system-color-reset-ok',
                          'main-loading','header-status-link-ok','header-count-100-ok','header-count-150-ok','main-icons-ok','settings-icons-ok','keyboard-transport-hints-ok',
                          'playing-file-confirmed-permanent-ok','playing-file-confirmed-recycle-ok',
                          'review-scroll-and-escape-ok','escape-before-video-release-ok',
                          'reopen-rate-input-preserved-ok','replaced-folder-rejected-neighbor-ok','two-folders-recycled-ok',
                          'folder-menu-only-and-cancel-ok','hidden-junction-declined-ok',
                          'mixed-confirm-cancel-and-selection-ok','folder-mixed-partial-and-unrelated-video-ok',
                          'locked-nested-video-stopped-folder-intact','folder-playing-released-recycled-neighbor-ok',
                          'context-row-preserved-selection-and-generation-ok',
                          'deactivate-dismiss-and-restore-trigger-ok','deactivate-rearms-cancel-ok','drag-owns-context-shortcut-ok',
                          'filter-original-and-ascii-rules-ok','clipped-tab-and-native-edit-ok','comment-list-seek-refusal-and-retry-ok',
                          'identity-and-settings-links-ok','text-scale-mouse-and-accent-ok','slider-keyboard-isolation-ok','cursor-toggle-without-playback-ok','unselected-folder-arrow-ok','readable-toggle-heatmap-and-seek-ok',
                          'caption-atlas-and-direct-fallback-ok','checkpoint-retained-and-seek-ok',
                          'refused-add-remove-and-reset-ok','latest-folder-and-sort-ok','movie-filter-selection-and-restore-ok',
                          'virtual-folder-50000-rows-ok','manual-id-and-cache-fallback-ok','new-list-cancels-old-press-ok',
                          'staged-past-ui-cancel-ok','past-publish-cache-heatmap-ok','past-limit-intact-ok',
                          'cache-reader-waited-for-zero-ok','cache-drain-on-switch-and-close-ok',
                          'cache-offline-publication-stopped-ok',
                          'history-list-heatmap-filter-ok','overlay-drag-block-undo-ok','cache-history-menu-ok')) {
        if ($trace -notmatch "(?m)^probe=$marker\r?$") { throw "Missing UI check $marker" }
    }
    foreach ($scale in 100,150) {
        if ($trace -notmatch "(?m)^probe=backbuffer-$scale-caption-[1-9][0-9]+-heatmap-ok\r?$") {
            throw "Missing Direct2D pixel comparison at $scale percent"
        }
    }
    $checkProfile = $trace -match 'probe=webview2-blank-page-ok'
    if ($checkProfile -and ($trace -notmatch 'probe=webview2-origin-rejected' -or
                           $trace -notmatch 'probe=webview2-synthetic-page-decoded')) {
        throw 'The script origin or synthetic response check was skipped.'
    }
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

# Each iteration runs the complete COM and Media Foundation lifetime.
foreach ($iteration in 1..3) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $path
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.Environment['NICONEON_CHECK_CLOSE'] = '1'
    $start.ArgumentList.Add('--profile-dir')
    $start.ArgumentList.Add((Join-Path $trial "NiconeonProbe-Exit-$iteration"))
    $start.ArgumentList.Add((Resolve-Path (Join-Path $PSScriptRoot '../testdata/bars-1920x1080-bt709-tv.mp4')).Path)
    $p = [Diagnostics.Process]::Start($start)
    $out = $p.StandardOutput.ReadToEndAsync()
    $err = $p.StandardError.ReadToEndAsync()
    try {
        if (-not $p.WaitForExit(45000)) { throw 'Paused exit timed out' }
        $trace = $out.GetAwaiter().GetResult()
        if ($p.ExitCode -ne 0 -or $trace -notmatch '(?m)^probe=paused-exit-ok\r?$') {
            throw "Paused exit $iteration failed, exit code $($p.ExitCode)"
        }
        Write-Output "probe=paused-exit-$iteration-ok"
    } finally {
        if (-not $p.HasExited) { $p.Kill($true); $p.WaitForExit() }
        $p.Dispose()
    }
}

# Convert only the fixed synthetic D3D11 back buffers. No desktop or
# browser screenshots, trial profile data or real file paths are uploaded.
if ($SaveFrames) {
    Add-Type -AssemblyName System.Drawing
    $dest = Join-Path $PSScriptRoot '../dist/frames'
    [void][IO.Directory]::CreateDirectory($dest)
    $format = [Drawing.Imaging.PixelFormat]::Format32bppRgb
    foreach ($scale in 100,150) {
        $frames = @(Get-ChildItem -LiteralPath $isolated -Filter "frame-$scale-*.bgra" -File)
        if ($frames.Count -ne 1 -or $frames[0].Name -cnotmatch "^frame-$scale-([1-9][0-9]{1,3})x([1-9][0-9]{1,3})\.bgra$") {
            throw 'Missing or invalid test frame'
        }
        $w = [int]$Matches[1]
        $h = [int]$Matches[2]
        if ($w -gt 4096 -or $h -gt 2160 -or $frames[0].Length -ne 4 * $w * $h) {
            throw 'Unexpected dimensions for synthetic player frame'
        }
        $bytes = [IO.File]::ReadAllBytes($frames[0].FullName)
        $image = [Drawing.Bitmap]::new($w, $h, $format)
        try {
            $rect = [Drawing.Rectangle]::new(0,0,$w,$h)
            $lock = $image.LockBits($rect, [Drawing.Imaging.ImageLockMode]::WriteOnly, $format)
            try {
                if ($lock.Stride -ne 4 * $w) { throw 'Unexpected stride' }
                [Runtime.InteropServices.Marshal]::Copy($bytes, 0, $lock.Scan0, $bytes.Length)
            } finally { $image.UnlockBits($lock) }
            $image.Save((Join-Path $dest "windows-$scale.png"), [Drawing.Imaging.ImageFormat]::Png)
        } finally { $image.Dispose() }
        Write-Output "probe=windows-frame-$scale-$($w)x$h"
    }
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
    foreach ($field in 'selected','top','last_path','width','columns','size','thumbs','videos_only','folder','show') {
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
