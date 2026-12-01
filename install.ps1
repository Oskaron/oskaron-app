# Oskaron for Windows (works in Command Prompt and PowerShell):
#   powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/Oskaron/oskaron-app/main/install.ps1 | iex"
#
# Installs into %LOCALAPPDATA%\Oskaron (no administrator rights needed):
#   - llama.cpp: official programs from github.com/ggml-org/llama.cpp (fixed version below)
#   - the Oskaron chat page from github.com/Oskaron/oskaron-app
#   - the command "oskaron", which starts Oskaron Nano and opens the chat page in your browser
# The model (0.6 GB) is downloaded from huggingface.co/Oskaron once, on the first start.
# Everything runs on your computer. Remove everything by deleting %LOCALAPPDATA%\Oskaron.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $LlamaVersion = 'b12864'
    $UiBase = if ($env:OSKARON_UI_BASE) { $env:OSKARON_UI_BASE } else { 'https://raw.githubusercontent.com/Oskaron/oskaron-app/main' }
    $Dir = Join-Path $env:LOCALAPPDATA 'Oskaron'
    $Build = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'win-cpu-arm64' } else { 'win-cpu-x64' }

    # 1. llama.cpp
    Write-Host ">>> Downloading llama.cpp $LlamaVersion ($Build) from github.com/ggml-org/llama.cpp ..."
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $zip = Join-Path $env:TEMP "oskaron-llama-$LlamaVersion.zip"
    Invoke-WebRequest "https://github.com/ggml-org/llama.cpp/releases/download/$LlamaVersion/llama-$LlamaVersion-bin-$Build.zip" -OutFile $zip -UseBasicParsing
    $llama = Join-Path $Dir 'llama'
    if (Test-Path $llama) { Remove-Item -Recurse -Force $llama }
    Expand-Archive $zip $llama -Force
    Remove-Item $zip -Force
    $server = (Get-ChildItem $llama -Recurse -Filter 'llama-server.exe' | Select-Object -First 1).FullName
    if (-not $server) { throw 'llama-server.exe was not found in the download.' }

    # 2. Oskaron chat page
    Write-Host '>>> Downloading the Oskaron chat page ...'
    $ui = Join-Path $Dir 'ui'
    New-Item -ItemType Directory -Force $ui | Out-Null
    foreach ($f in 'index.html', 'logo.svg') {
        if ($env:OSKARON_UI_DIR) { Copy-Item (Join-Path $env:OSKARON_UI_DIR $f) (Join-Path $ui $f) -Force }
        else { Invoke-WebRequest "$UiBase/$f" -OutFile (Join-Path $ui $f) -UseBasicParsing }
    }

    # 3. The command "oskaron"
    $start = @"
# Starts Oskaron Nano on this computer and opens the chat page. Stop with Ctrl+C.
`$port = if (`$env:OSKARON_PORT) { `$env:OSKARON_PORT } else { '8080' }
`$url = "http://127.0.0.1:`$port"
Write-Host '>>> Starting Oskaron Nano (the first start downloads 0.6 GB) ...'
`$p = Start-Process -FilePath '$server' -ArgumentList @('-hf', 'Oskaron/Oskaron-Nano-300M-GGUF:BF16', '--alias', 'oskaron-nano', '--path', '"$ui"', '--host', '127.0.0.1', '--port', `$port, '-c', '2048') -NoNewWindow -PassThru
try {
    for (`$i = 0; `$i -lt 900 -and -not `$p.HasExited; `$i++) {
        try { Invoke-RestMethod "`$url/health" -TimeoutSec 2 | Out-Null; Write-Host ">>> Oskaron is ready: `$url  (stop with Ctrl+C)"; if (-not `$env:OSKARON_NO_BROWSER) { Start-Process `$url }; break } catch { Start-Sleep -Seconds 1 }
    }
    `$p.WaitForExit()
} finally {
    if (-not `$p.HasExited) { Stop-Process -Id `$p.Id -Force }
}
"@
    Set-Content -Path (Join-Path $Dir 'oskaron.ps1') -Value $start -Encoding UTF8
    Set-Content -Path (Join-Path $Dir 'oskaron.cmd') -Value "@powershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0oskaron.ps1`" %*" -Encoding ASCII

    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $userPath) { $userPath = '' }
    if (-not (($userPath -split ';') -contains $Dir)) {
        [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ';' + $Dir), 'User')
    }
    $env:Path = "$Dir;$env:Path"
    Write-Host '>>> Installed. Start it any time with: oskaron   (in a new window)'

    # 4. Start now
    if (-not $env:OSKARON_NO_START) { & (Join-Path $Dir 'oskaron.ps1') }
}
