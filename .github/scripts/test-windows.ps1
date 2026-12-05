# Tests the Windows installer the way a new user would use it: install, "oskaron --check", start, ask a question.
# Used by GitHub Actions (workflow "Test the installers"). It can also be run by hand from a clone of the repository:
#   powershell -ExecutionPolicy Bypass -File .github\scripts\test-windows.ps1
# Settings for local development only: OSKARON_TEST_EXTERNAL=1 uses a server that already runs on OSKARON_PORT
# and skips the installation.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$port = if ($env:OSKARON_PORT) { $env:OSKARON_PORT } else { '8080' }
$env:OSKARON_PORT = $port
$external = [bool]$env:OSKARON_TEST_EXTERNAL
$dir = Join-Path $env:LOCALAPPDATA 'Oskaron'
$log = Join-Path $env:TEMP 'oskaron-test.log'
$p = $null

function Step($t) { Write-Host ''; Write-Host "=== $t" }

try {
    if (-not $external) {
        Step '1. Install (the files of this repository are used instead of downloading them)'
        $env:OSKARON_UI_DIR = $root
        $env:OSKARON_NO_START = '1'
        $env:OSKARON_NO_BROWSER = '1'
        & (Join-Path $root 'install.ps1')
        foreach ($f in 'oskaron.ps1', 'oskaron.cmd', 'ui\index.html', 'ui\logo.svg') {
            if (-not (Test-Path (Join-Path $dir $f))) { throw "Missing after the installation: $f" }
        }
        if (-not (Get-ChildItem (Join-Path $dir 'llama') -Recurse -Filter 'llama-server.exe')) { throw 'llama-server.exe is missing after the installation.' }

        Step '2. oskaron --check'
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'oskaron.ps1') --check
        if ($LASTEXITCODE -ne 0) { throw '"oskaron --check" reported a problem on a clean computer.' }

        Step '3. Start (the first start downloads the model, about 0.6 GB)'
        $p = Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $dir 'oskaron.ps1') `
            -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
    } else { Step ("1-3. Skipped (OSKARON_TEST_EXTERNAL): using the server on port $port") }

    $ready = $false
    for ($i = 0; $i -lt 600; $i++) {   # up to about 20 minutes
        if ($p -and $p.HasExited) { break }
        try { Invoke-RestMethod "http://127.0.0.1:$port/health" -TimeoutSec 3 | Out-Null; $ready = $true; break } catch { Start-Sleep -Seconds 2 }
    }
    if (-not $ready) {
        Write-Host '--- output of oskaron.ps1 (last lines) ---'
        Get-Content $log, "$log.err" -ErrorAction SilentlyContinue | Select-Object -Last 80
        throw 'The server did not become ready.'
    }
    Write-Host "Server is ready on port $port."

    Step '4. Ask a question'
    $body = @{ model = 'oskaron-nano'; messages = @(@{ role = 'user'; content = 'Wer bist du?' }); temperature = 0; max_tokens = 60 } | ConvertTo-Json -Depth 5
    $r = Invoke-RestMethod "http://127.0.0.1:$port/v1/chat/completions" -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 180
    $answer = [string]$r.choices[0].message.content
    Write-Host "Answer: $answer"
    if ([string]::IsNullOrWhiteSpace($answer)) { throw 'The model gave an empty answer.' }

    Step '5. The chat page is served'
    $page = Invoke-WebRequest "http://127.0.0.1:$port/" -UseBasicParsing
    if ($page.StatusCode -ne 200 -or $page.Content -notmatch 'Oskaron') { throw 'The chat page was not served.' }
    Write-Host 'Chat page: HTTP 200'
    Write-Host ''
    Write-Host 'ALL TESTS PASSED'
} finally {
    if ($p -and -not $p.HasExited) { & taskkill.exe /T /F /PID $p.Id | Out-Null }
}
