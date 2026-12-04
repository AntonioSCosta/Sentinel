#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Build', 'Benchmark', 'Capture')]
    [string] $Action,
    [string] $Editor,
    [string] $Player,
    [string] $Output,
    [string] $Ffmpeg,
    [ValidateSet('baseline', 'culling')]
    [string] $Profile = 'baseline',
    [switch] $Development,
    [switch] $Paired
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$exeName = 'SENTINEL-Unity-Evaluation-Lab-V1.exe'

function Invoke-Player([string[]] $PlayerArguments, [string] $ExpectedMarker) {
    if (-not (Test-Path -LiteralPath $Player -PathType Leaf)) { throw "Player not found: $Player" }
    if (Test-Path -LiteralPath $ExpectedMarker) { throw "Output already contains a completed run: $ExpectedMarker" }
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo.FileName = (Resolve-Path -LiteralPath $Player).Path
    $process.StartInfo.WorkingDirectory = Split-Path -Parent $process.StartInfo.FileName
    foreach ($argument in $PlayerArguments) { $process.StartInfo.ArgumentList.Add($argument) }
    try {
        $null = $process.Start()
        $process.WaitForExit()
        if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $ExpectedMarker -PathType Leaf)) {
            throw "Player did not complete successfully. Exit code $($process.ExitCode)."
        }
    }
    finally { $process.Dispose() }
}

switch ($Action) {
    'Build' {
        if (-not $Output) { $Output = Join-Path $project $(if ($Development) {'Build/Development'} else {'Build/Release'}) }
        $folder = [IO.Path]::GetFullPath($Output)
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        $exe = Join-Path $folder $exeName
        $log = Join-Path $folder 'editor-build.log'
        $mode = if ($Development) { @('-sentinelDevelopment') } else { @() }
        $common = @('-executeMethod', 'Sentinel.UnityEvaluation.LabBuild.Windows',
            '-buildTarget', 'StandaloneWindows64', '-sentinelOutput', $exe)
        if ($Editor) {
            if (-not (Test-Path -LiteralPath $Editor -PathType Leaf)) { throw "Editor not found: $Editor" }
            $process = [System.Diagnostics.Process]::new()
            $process.StartInfo.FileName = (Resolve-Path -LiteralPath $Editor).Path
            foreach ($value in (@('-batchmode', '-quit', '-projectPath', $project, '-logFile', $log) + $common + $mode)) {
                $process.StartInfo.ArgumentList.Add($value)
            }
            try {
                $null = $process.Start()
                $process.WaitForExit()
                $code = $process.ExitCode
            }
            finally { $process.Dispose() }
        }
        else {
            & unity run $project --editor-version 6000.3.29f1 --log-file $log --no-tail -- @common @mode
            $code = $LASTEXITCODE
        }
        if ($code -ne 0 -or -not (Test-Path -LiteralPath $exe -PathType Leaf) -or
            -not (Select-String -LiteralPath $log -Pattern 'SENTINEL_BUILD_OK ' -Quiet)) {
            throw "Unity did not confirm a successful build. Exit code ${code}. See $log."
        }
        foreach ($companion in @('UnityPlayer.dll', 'MonoBleedingEdge', ([IO.Path]::GetFileNameWithoutExtension($exe) + '_Data'))) {
            if (-not (Test-Path -LiteralPath (Join-Path $folder $companion))) {
                throw "Unity export is missing $companion."
            }
        }
        Get-Item -LiteralPath $exe
    }
    'Benchmark' {
        if (-not $Player) { $Player = Join-Path $project "Build/Release/$exeName" }
        if (-not $Output) { $Output = Join-Path $project "BenchmarkResults/$Profile-$(Get-Date -Format yyyyMMdd-HHmmss)" }
        $folder = [IO.Path]::GetFullPath($Output)
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        $arguments = @('--benchmark', '--profile', $Profile, '--output', $folder, '-logFile', (Join-Path $folder 'player.log'))
        if ($Paired) { $arguments += '--paired' }
        Invoke-Player $arguments (Join-Path $folder 'complete.txt')
        $summary = Import-Csv -LiteralPath (Join-Path $folder 'summary.csv')
        if ($summary.Count -ne 24) { throw "Expected 24 scenario rows, got $($summary.Count)." }
        Get-Item -LiteralPath (Join-Path $folder 'summary.csv')
    }
    'Capture' {
        if (-not $Player) { $Player = Join-Path $project "Build/Release/$exeName" }
        if (-not $Output) { $Output = Join-Path $project "ScreenCaptures/$(Get-Date -Format yyyyMMdd-HHmmss)" }
        $folder = [IO.Path]::GetFullPath($Output)
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        Invoke-Player @('--capture', '--output', $folder, '-logFile', (Join-Path $folder 'player.log')) (Join-Path $folder 'complete.txt')
        if ($Ffmpeg) {
            & $Ffmpeg -hide_banner -loglevel error -n -framerate 30 -i (Join-Path $folder 'frame-%04d.png') -c:v libx264 -pix_fmt yuv420p -movflags +faststart (Join-Path $folder 'demonstracao.mp4')
            if ($LASTEXITCODE) { throw 'FFmpeg failed to encode the recording.' }
        }
        Get-ChildItem -LiteralPath $folder -File | Where-Object Name -NotMatch '^frame-'
    }
}
