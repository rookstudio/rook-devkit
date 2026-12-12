# Rook Devkit launcher for Windows PowerShell.
#
# The toolchain is intentionally one Bash implementation so Linux, macOS and
# Windows cannot drift. This wrapper finds Git for Windows' Bash and passes the
# arguments as POSIX paths. Run it from PowerShell:
#
#   .\tools\rook.ps1 doctor
#   .\tools\rook.ps1 new-game Acme.Game --source C:\src\rook --output C:\src
#
# Git for Windows is required. WSL users should run ./tools/rook inside WSL.

$ErrorActionPreference = "Stop"
# Use the automatic $args array instead of an advanced parameter binding: options
# such as --help must reach the Bash CLI unchanged.
$Arguments = @($args)

function Find-GitBash {
    $candidates = @()
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA)) {
        if ([string]::IsNullOrWhiteSpace($base)) { continue }
        $candidates += Join-Path $base "Git\bin\bash.exe"
        $candidates += Join-Path $base "Git\usr\bin\bash.exe"
        $candidates += Join-Path $base "Programs\Git\bin\bash.exe"
        $candidates += Join-Path $base "Programs\Git\usr\bin\bash.exe"
    }

    $command = Get-Command bash.exe -ErrorAction SilentlyContinue
    if ($null -ne $command) {
        $candidates = @($command.Source) + $candidates
    }

    foreach ($candidate in $candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        if ($candidate -match '\\System32\\bash\.exe$') { continue }
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }
    return $null
}

function Convert-ToPosixPath([string] $Value) {
    if ([string]::IsNullOrEmpty($Value)) { return $Value }
    if ($Value -match '^[A-Za-z]:[\\/]') {
        $drive = $Value.Substring(0, 1).ToLowerInvariant()
        $rest = $Value.Substring(2).Replace('\', '/')
        return "/$drive$rest"
    }
    if ($Value -match '^\\\\') {
        return $Value.Replace('\', '/')
    }
    return $Value.Replace('\', '/')
}

$bash = Find-GitBash
if ($null -eq $bash) {
    [Console]::Error.WriteLine(
        "rook: Git for Windows Bash was not found. Install Git for Windows " +
        "(https://git-scm.com/download/win) or run the tool inside WSL."
    )
    exit 127
}

$root = Split-Path -Parent $PSScriptRoot
$converted = @()
foreach ($argument in $Arguments) {
    $converted += Convert-ToPosixPath $argument
}

$script = Convert-ToPosixPath (Join-Path $root "tools/rook")
$bashArguments = @($script) + $converted
& $bash @bashArguments
exit $LASTEXITCODE
