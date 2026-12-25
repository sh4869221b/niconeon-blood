# Windows PowerShell 5.1 or PowerShell 7. Process-local environment only.
[CmdletBinding(DefaultParameterSetName='File')]
param(
    [Parameter(Mandatory=$true,ParameterSetName='File')][string]$Video,
    [Parameter(Mandatory=$true,ParameterSetName='Demo')][switch]$Demo,
    [string]$Exe,
    [ValidateRange(0.5,2.0)][decimal]$Speed = 1,
    [ValidateSet(0,30,60,120)][int]$CommentFPS = 0,
    [ValidateRange(5,3600)][int]$Seconds = 60,
    [switch]$NoComments,
    [switch]$AvoidOverlap,
    [switch]$Software,
    [switch]$RequireAudio,
    [string]$OutDir
)
$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1 can bind defaults before populating PSScriptRoot
# when launched with -File. Resolve both paths inside the script body.
if (-not $Exe) { $Exe = Join-Path $PSScriptRoot 'BloodNiconeon.exe' }
if (-not $OutDir) { $OutDir = Join-Path $PSScriptRoot 'measurements' }

# Keep the shareable report independent of paths, titles and raw logs.
# Take numeric fields from the first natural end, not extra idle seconds.
function Get-PlaybackSummary([string]$Trace) {
    $events = @($Trace -split '\r?\n' | Where-Object { $_ -cmatch '^event=' })
    if (@($events -cmatch '^event=start ').Count -ne 1 -or @($events -cmatch '^event=close ').Count -ne 1 -or
        $events[0] -cnotmatch '^event=start ' -or $events[-1] -cnotmatch '^event=close ') {
        throw 'Expected a single complete playback session. Check the local log.'
    }
    $ends = @($events -cmatch '^event=end ')
    $last = if ($ends.Count -gt 0) { $ends[0] } else { $events[-1] }
    $commit = $null
    $versionFile = Join-Path $info.WorkingDirectory 'COMMIT.txt'
    if (Test-Path -LiteralPath $versionFile -PathType Leaf) {
        $version = [IO.File]::ReadAllText($versionFile).Trim()
        if ($version -cmatch '^[a-f0-9]{40}$') { $commit = $version }
    }
    $result = [ordered]@{
        schema_version = 1
        commit = $commit
        input_kind = $(if ($Demo) { 'demo' } else { 'file' })
        configured_fps = $CommentFPS
        avoid_overlap = [bool]$AvoidOverlap
        end_reached = ($ends.Count -gt 0)
        audio_active = $false
        underruns = 0
        video = $null
        observed_speed = $null
    }
    if ($Trace -cmatch '(?m)^video=(CPU|GPU)\r?$') { $result.video = $Matches[1] }
    if ($Trace -cmatch '(?m)^picture=staged width=(\d+) height=(\d+) matrix=(\d+) range=(\d+)\r?$') {
        $result.width = [int]$Matches[1]
        $result.height = [int]$Matches[2]
        $result.matrix = [int]$Matches[3]
        $result.range = [int]$Matches[4]
    }
    foreach ($key in 'rate_pct','elapsed_ms','media_ms','length_ms','presents','uploaded','p95_ms',
                        'peak_lag_ms','comment_frames','visible_max','cues') {
        if ($last -cnotmatch " $key=(\d+)(?: |$)") { throw "Missing numeric field $key." }
        $result[$key] = [long]$Matches[1]
    }
    foreach ($row in $events) {
        if ($row -cmatch ' audio_master=true ' -and $row -cmatch ' played=[1-9][0-9]* ') {
            $result.audio_active = $true
        }
        if ($row -cmatch ' underruns=(\d+) ') {
            $result.underruns = [math]::Max([long]$result.underruns,[long]$Matches[1])
        }
    }
    $edits = @($events -cmatch '^event=(?:speed|speed-refused|pause|seek) ')
    if ($edits.Count -eq 0 -and $result.elapsed_ms -gt 0 -and $events[0] -cmatch ' media_ms=0 ') {
        $result.observed_speed = [math]::Round($result.media_ms / $result.elapsed_ms, 4)
    }
    return $result
}

$exePath = (Get-Item -LiteralPath $Exe -ErrorAction Stop).FullName
if ($Demo) {
    $mediaArgument = '--demo'
} else {
    if (-not $Video -or $Video.StartsWith('\\')) { throw 'Choose a local file.' }
    $item = Get-Item -LiteralPath $Video -ErrorAction Stop
    if ($item.PSIsContainer -or $item.FullName.StartsWith('\\') -or $item.FullName.Contains('"')) {
        throw 'Choose a local file.'
    }
    $mediaArgument = '"' + $item.FullName + '"'
}
[void][IO.Directory]::CreateDirectory($OutDir)
$stamp = (Get-Date).ToString('yyyyMMdd-HHmmss-fff')
$value = $Speed.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture)
if ([decimal]::Round($Speed, 2) -ne $Speed) { throw 'Speed must use at most two decimal places.' }
$prefix = Join-Path $OutDir "$stamp-${value}x-${CommentFPS}fps"
if ($AvoidOverlap) { $prefix += "-readable" }
# Never reuse the normal profile, fetch comments or share a login.
$profile = Join-Path ([IO.Path]::GetTempPath()) ('NiconeonMeasure-' + [guid]::NewGuid().ToString('N'))
$root = Join-Path $profile 'NiconeonBlood'
[void][IO.Directory]::CreateDirectory($root)
$settings = @{version=1;offline=$true;fps=$CommentFPS;avoid_overlap=[bool]$AvoidOverlap} | ConvertTo-Json -Compress
[IO.File]::WriteAllText((Join-Path $root 'settings.json'), $settings)
[IO.File]::WriteAllText((Join-Path $root 'file-panel.json'), '{"version":1,"show":false}')
$info = New-Object System.Diagnostics.ProcessStartInfo
$info.FileName = $exePath
$info.WorkingDirectory = [IO.Path]::GetDirectoryName($exePath)
$info.Arguments = '--profile-dir "' + $profile + '" ' + $mediaArgument
$info.UseShellExecute = $false
$info.RedirectStandardOutput = $true
$info.CreateNoWindow = $true
$info.EnvironmentVariables['BLOOD_POC_SPEED'] = $value
$info.EnvironmentVariables['BLOOD_POC_SECONDS'] = "$Seconds"
$info.EnvironmentVariables['BLOOD_POC_COMMENTS'] = $(if ($NoComments) {'0'} else {'1'})
$info.EnvironmentVariables['BLOOD_SOFTWARE'] = $(if ($Software) {'1'} else {'0'})
$info.EnvironmentVariables['BLOOD_TRACE'] = '1'
$info.EnvironmentVariables['BLOOD_NATIVE_READER'] = '1'
$info.EnvironmentVariables.Remove('BLOOD_POC_VIDEO')
$player = [Diagnostics.Process]::Start($info)
$clock = [Diagnostics.Stopwatch]::StartNew()
$text = $player.StandardOutput.ReadToEndAsync()
$rows = New-Object 'System.Collections.Generic.List[object]'
$lastCpu = 0.0
$lastTime = 0.0
$cores = [Environment]::ProcessorCount
$timedOut = $false
try {
    while (-not $player.WaitForExit(500)) {
        $player.Refresh()
        if ($player.HasExited) { break }
        try {
            $t = $clock.Elapsed.TotalSeconds
            $cpu = $player.TotalProcessorTime.TotalSeconds
            $oneCore = 100 * ($cpu - $lastCpu) / ($t - $lastTime)
            $rows.Add([pscustomobject]@{
                seconds=[math]::Round($t,3)
                cpu_pct_machine=[math]::Round($oneCore/$cores,2)
                cpu_pct_single_core=[math]::Round($oneCore,2)
                rss_mib=[math]::Round($player.WorkingSet64/1MB,2)
                private_mib=[math]::Round($player.PrivateMemorySize64/1MB,2)
                handles=$player.HandleCount
                threads=$player.Threads.Count
            })
            $lastCpu = $cpu
            $lastTime = $t
        } catch {
            if ($player.HasExited) { break }
            throw
        }
        if ($clock.Elapsed.TotalSeconds -gt ($Seconds + 60)) {
            $timedOut = $true
            [void]$player.CloseMainWindow()
            if (-not $player.WaitForExit(12000)) { break }
        }
    }
    $rows | Export-Csv -LiteralPath "$prefix.csv" -NoTypeInformation -Encoding UTF8
    if ($player.HasExited -and $text.Wait(10000)) {
        [IO.File]::WriteAllText("$prefix.log", $text.Result)
        Write-Output "PID $($player.Id) exit $($player.ExitCode), log $prefix.log"
        if ($player.ExitCode -ne 0) { throw 'The player did not exit normally. Check the local log.' }
        $summary = Get-PlaybackSummary $text.Result
        [IO.File]::WriteAllText("$prefix.json", ($summary | ConvertTo-Json))
        Write-Output "Summary $prefix.json"
        if ($RequireAudio -and (-not $summary.audio_active -or $summary.underruns -gt 0)) {
            throw 'Expected active sound with no queue underruns. Check audio_active and underruns in the JSON report.'
        }
    } else {
        throw "Check player PID $($player.Id) and close its window. Trace incomplete."
    }
    Write-Output "Samples $prefix.csv"
    if ($timedOut) { throw 'Playback did not exit on schedule. Check the player window and trace.' }
} finally {
    $player.Dispose()
}
