# Windows smoke for the devkit CLI. Runs under Windows PowerShell with Git for
# Windows Bash and the .NET SDK installed. This is deliberately narrower than
# tests/check.sh: it proves the PowerShell wrapper, path conversion and the
# commands that do not need a Rook checkout.

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$rook = Join-Path $root "tools/rook.ps1"
$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("rook-devkit-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $temp | Out-Null

function Assert-Exit([string] $name) {
    if ($LASTEXITCODE -ne 0) {
        throw "$name failed with exit $LASTEXITCODE"
    }
}

try {
    & $rook version
    Assert-Exit "version"

    $doctorText = & $rook doctor --json
    if ($LASTEXITCODE -gt 1) {
        throw "doctor crashed with exit $LASTEXITCODE"
    }
    $doctor = $doctorText | ConvertFrom-Json
    # The runner has no launcher; that is the one expected failure on a bare host.
    $unexpected = @($doctor.checks | Where-Object {
        $_.status -eq "FAIL" -and $_.name -ne "contract-3 launcher"
    })
    if ($unexpected.Count -gt 0) {
        throw "doctor reported unexpected failure(s): $($unexpected.name -join ', ')"
    }

    & $rook friction init --project $temp
    Assert-Exit "friction init"
    & $rook friction add "Windows smoke seam" --project $temp --area tooling `
        --observed "Git Bash path conversion" --seam "one cross-platform CLI"
    Assert-Exit "friction add"
    $entries = (& $rook friction list --project $temp --json) | ConvertFrom-Json
    if ($entries.entries -ne 1) {
        throw "friction list returned $($entries.entries) entries"
    }

    $brief = Join-Path $temp "BRIEF.md"
    & $rook brief module --name "A&B" --output $brief
    Assert-Exit "brief"
    if (-not (Select-String -LiteralPath $brief -SimpleMatch "A&B" -Quiet)) {
        throw "brief did not preserve the literal name"
    }

    & $rook install-skills --dir (Join-Path $temp "skills")
    Assert-Exit "install-skills"
    if (-not (Test-Path (Join-Path $temp "skills/rook-orientation/SKILL.md"))) {
        throw "install-skills did not create rook-orientation"
    }

    & $rook verify --help
    Assert-Exit "verify --help"
}
finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "WINDOWS SMOKE GREEN"
