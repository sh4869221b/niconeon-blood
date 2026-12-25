# Windows PowerShell 5.1 or PowerShell 7. Process-local environment only.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Video,
    [string]$Exe = (Join-Path $PSScriptRoot 'BloodNiconeon.exe'),
    [ValidateRange(0.5,2.0)][decimal]$Speed = 1,
    [ValidateSet(0,30,60,120)][int]$CommentFPS = 0,
    [ValidateRange(5,3600)][int]$Seconds = 60,
    [switch]$NoComments,
    [switch]$AvoidOverlap,
    [switch]$Software,
    [string]$OutDir = (Join-Path $PSScriptRoot 'measurements')
)
$ErrorActionPreference = 'Stop'
$exePath = (Get-Item -LiteralPath $Exe -ErrorAction Stop).FullName
$videoPath = (Get-Item -LiteralPath $Video -ErrorAction Stop).FullName
if ($videoPath.StartsWith('\\') -or $videoPath.Contains('"')) { throw 'Choose a local file.' }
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
$info.Arguments = '--profile-dir "' + $profile + '" "' + $videoPath + '"'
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
        if ($text.Result -match 'event=close' -and $text.Result -notmatch 'event=start') {
            Write-Warning 'No successful playback start in trace.'
        }
    } else {
        Write-Warning "Check player PID $($player.Id) and close its window. Trace incomplete."
    }
    Write-Output "Samples $prefix.csv"
    if ($timedOut) { throw 'Playback did not exit on schedule. Check the player window and trace.' }
} finally {
    $player.Dispose()
}
