<#
.SYNOPSIS
    Cleanly builds the Hugo site on Windows without triggering file-lock errors
    ("user-mapped section open" / "Access is denied") caused by VS Code, OneDrive,
    or Windows Defender holding handles on existing files inside public/.
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$HugoArgs
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $ProjectRoot

try {
    # Stop any leftover Hugo process holding handles on public/ or .hugo_build.lock
    Get-Process -Name hugo -ErrorAction SilentlyContinue | Stop-Process -Force

    # Wait briefly and retry deletion if OneDrive/Defender holds a transient lock
    foreach ($target in @("public", ".hugo_build.lock")) {
        $targetPath = Join-Path $ProjectRoot $target
        if (-not (Test-Path -LiteralPath $targetPath)) {
            continue
        }

        $removed = $false
        for ($attempt = 1; $attempt -le 5; $attempt++) {
            try {
                Remove-Item -LiteralPath $targetPath -Recurse -Force
                $removed = $true
                break
            }
            catch {
                if ($attempt -eq 5) {
                    throw "Failed to remove '$targetPath' after $attempt attempts: $($_.Exception.Message)"
                }
                Start-Sleep -Milliseconds 500
            }
        }
    }

    $argsToPass = @("--gc", "--minify")
    if ($HugoArgs) {
        $argsToPass += $HugoArgs
    }

    & hugo @argsToPass
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
}
finally {
    Pop-Location
}
