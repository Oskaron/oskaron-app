# Oskaron for Windows (works in Command Prompt and PowerShell):
#   powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/Oskaron/oskaron-app/main/install.ps1 | iex"
#
# Installs into %LOCALAPPDATA%\Oskaron (no administrator rights needed):
#   - llama.cpp: official programs from github.com/ggml-org/llama.cpp (fixed version below)
#   - the Oskaron chat page from github.com/Oskaron/oskaron-app
#   - the command "oskaron", which starts Oskaron Nano and opens the chat page in your browser
# The model (0.6 GB) is downloaded from huggingface.co/Oskaron once, on the first start.
# Everything runs on your computer. Remove everything by deleting %LOCALAPPDATA%\Oskaron.
#
# Some computers only allow signed programs (Smart App Control, AppLocker, company rules). llama.cpp
# is not signed, so Windows may block it. Then "oskaron" offers Ollama (a signed program) instead.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $LlamaVersion = 'b12864'
    $UiBase = if ($env:OSKARON_UI_BASE) { $env:OSKARON_UI_BASE } else { 'https://raw.githubusercontent.com/Oskaron/oskaron-app/main' }
    $Dir = Join-Path $env:LOCALAPPDATA 'Oskaron'
    $Build = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'win-cpu-arm64' } else { 'win-cpu-x64' }

    # 0. Checks for a computer that has never been prepared
    if ([Environment]::OSVersion.Version.Major -lt 10) { throw 'Oskaron needs Windows 10 or newer.' }
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Oskaron needs a 64-bit Windows.' }
    if ($PSVersionTable.PSVersion.Major -lt 5) { throw 'Oskaron needs Windows PowerShell 5 or newer (included in Windows 10).' }
    # Older Windows 10 versions do not use TLS 1.2 by default, which GitHub requires
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
    New-Item -ItemType Directory -Force $Dir | Out-Null
    try {
        $free = (Get-Item $Dir).PSDrive.Free
        if ($null -ne $free -and $free -lt 1.5GB) { throw ('Not enough free disk space: ' + [math]::Round($free / 1GB, 1) + ' GB free, about 1.5 GB are needed (program 0.1 GB, model 0.6 GB).') }
    } catch [System.Management.Automation.RuntimeException] { if ($_.Exception.Message -like 'Not enough*') { throw } }

    function Get-Download($from, $to) {
        for ($try = 1; $try -le 3; $try++) {
            try { Invoke-WebRequest $from -OutFile $to -UseBasicParsing; return }
            catch {
                if ($try -eq 3) { throw ("Could not download $from`nCheck your internet connection, proxy or firewall, then run the command again.`n(" + $_.Exception.Message + ')') }
                Start-Sleep -Seconds (2 * $try)
            }
        }
    }

    # 1. llama.cpp
    Write-Host ">>> Downloading llama.cpp $LlamaVersion ($Build) from github.com/ggml-org/llama.cpp ..."
    $zip = Join-Path $env:TEMP "oskaron-llama-$LlamaVersion.zip"
    Get-Download "https://github.com/ggml-org/llama.cpp/releases/download/$LlamaVersion/llama-$LlamaVersion-bin-$Build.zip" $zip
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
        else { Get-Download "$UiBase/$f" (Join-Path $ui $f) }
    }

    # 3. The command "oskaron" (the script below is written as it is; only the two paths are filled in)
    $start = @'
# Starts Oskaron Nano on this computer and opens the chat page. Stop with Ctrl+C.
# "oskaron --ollama" uses Ollama instead of llama.cpp (for computers that block llama.cpp).
# "oskaron --check" tests this computer (Windows, disk space, runtime, program, internet) and changes nothing.
$Server = '__SERVER__'
$Ui = '__UI__'
$Cache = Join-Path (Split-Path $Ui -Parent) 'models'
$Model = if ($env:OSKARON_MODEL) { $env:OSKARON_MODEL } else { 'Oskaron/Oskaron-Nano-300M-GGUF:BF16' }
$port = if ($env:OSKARON_PORT) { $env:OSKARON_PORT } else { '8080' }
$url = "http://127.0.0.1:$port"
$ollamaApi = 'http://127.0.0.1:11434'
$ollamaModel = if ($env:OSKARON_OLLAMA_MODEL) { $env:OSKARON_OLLAMA_MODEL } else { "hf.co/$Model" }

function Find-Ollama {
    $c = Get-Command ollama -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'
    if (Test-Path $p) { return $p }
    return $null
}

# llama.cpp needs the Microsoft Visual C++ runtime. A computer that was never prepared may not have it.
function Test-Runtime {
    $sys = if (-not [Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) { Join-Path $env:SystemRoot 'Sysnative' } else { Join-Path $env:SystemRoot 'System32' }
    foreach ($d in 'vcruntime140.dll', 'vcruntime140_1.dll', 'msvcp140.dll') { if (-not (Test-Path (Join-Path $sys $d))) { return $false } }
    return $true
}

function Install-Runtime {
    Write-Host '>>> The Microsoft Visual C++ runtime is missing. llama.cpp needs it, and many new computers do not have it yet.'
    if ([Console]::IsInputRedirected) { return $false }
    $answer = Read-Host '>>> Download the official runtime from microsoft.com and install it? Windows will ask for permission. (y/n)'
    if ($answer -notmatch '^(y|j)') { return $false }
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { 'x64' }
    $setup = Join-Path $env:TEMP "vc_redist.$arch.exe"
    try {
        Invoke-WebRequest "https://aka.ms/vs/17/release/vc_redist.$arch.exe" -OutFile $setup -UseBasicParsing
        $r = Start-Process -FilePath $setup -ArgumentList '/install', '/quiet', '/norestart' -Verb RunAs -Wait -PassThru
        Remove-Item $setup -Force -ErrorAction SilentlyContinue
        return (Test-Runtime)
    } catch { Write-Host ('>>> The installation did not work: ' + $_.Exception.Message); return $false }
}

function Test-OllamaUp {
    try { Invoke-RestMethod "$ollamaApi/api/version" -TimeoutSec 2 | Out-Null; return $true } catch { return $false }
}

# "oskaron --check": reads only, changes nothing. The user name is hidden so the output can be sent as it is.
function Hide-User($t) {
    $t = [string]$t
    foreach ($v in @($env:USERPROFILE, $env:USERNAME)) { if ($v -and $v.Length -ge 3) { $t = [regex]::Replace($t, [regex]::Escape($v), '<user>', 'IgnoreCase') } }
    return $t
}

function Write-Check($state, $name, $detail) {
    $mark = switch ($state) { 'ok' { '[ok]  ' } 'warn' { '[!]   ' } default { '[FAIL]' } }
    Write-Host ($mark + ' ' + $name + ': ' + (Hide-User $detail))
    if ($state -eq 'fail') { $script:checkFailed++ }
}

function Invoke-Check {
    $script:checkFailed = 0
    Write-Host '>>> Oskaron check. It only reads and changes nothing. Your user name is hidden in the output.'
    $v = [Environment]::OSVersion.Version
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'ARM64' } elseif ([Environment]::Is64BitOperatingSystem) { 'x64' } else { '32-bit' }
    Write-Check $(if ($v.Major -ge 10 -and $arch -ne '32-bit') { 'ok' } else { 'fail' }) 'Windows' ("version $v, $arch (needs Windows 10 or newer, 64-bit)")
    Write-Check $(if ($PSVersionTable.PSVersion.Major -ge 5) { 'ok' } else { 'fail' }) 'PowerShell' ([string]$PSVersionTable.PSVersion)
    try {
        $free = (Get-Item (Split-Path $Ui -Parent)).PSDrive.Free
        Write-Check $(if ($free -ge 1.5GB) { 'ok' } else { 'warn' }) 'Free disk space' ([math]::Round($free / 1GB, 1).ToString() + ' GB (about 1.5 GB are needed for the first start)')
    } catch { Write-Check 'warn' 'Free disk space' ('could not be read: ' + $_.Exception.Message) }
    $rt = Test-Runtime
    Write-Check $(if ($rt) { 'ok' } else { 'fail' }) 'Microsoft Visual C++ runtime' $(if ($rt) { 'found' } else { 'missing (oskaron offers to install it, or use: oskaron --ollama)' })
    if (Test-Path $Server) {
        $sig = (Get-AuthenticodeSignature $Server).Status
        Write-Check 'ok' 'llama-server.exe' ('found, signature: ' + $sig + $(if ($sig -ne 'Valid') { ' (the llama.cpp programs are not signed; only a problem if this computer allows signed programs only)' } else { '' }))
        if ($rt) {
            try {
                $out = (& $Server --version 2>&1 | Select-Object -First 3) -join ' '
                if ($LASTEXITCODE -eq 0 -or $out -match 'version') { Write-Check 'ok' 'llama-server.exe starts' ($out -replace '\s+', ' ') }
                else { Write-Check 'fail' 'llama-server.exe starts' ('exit code ' + $LASTEXITCODE + ' ' + $out) }
            } catch { Write-Check 'fail' 'llama-server.exe starts' ('Windows does not allow it: ' + $_.Exception.Message.Trim() + ' (use: oskaron --ollama)') }
        } else { Write-Check 'warn' 'llama-server.exe starts' 'not tested, the runtime is missing' }
    } else { Write-Check 'fail' 'llama-server.exe' 'not found, run the install command again' }
    try {
        $sac = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction Stop).VerifiedAndReputablePolicyState
        $txt = switch ($sac) { $null { 'not active on this Windows' } 0 { 'off' } 1 { 'ON (only signed or well-known programs are allowed)' } 2 { 'evaluation mode' } default { "value $sac" } }
        Write-Check $(if ($sac -eq 1) { 'warn' } else { 'ok' }) 'Smart App Control' $txt
    } catch { Write-Check 'ok' 'Smart App Control' 'not present on this Windows' }
    try {
        New-Item -ItemType Directory -Force $Cache | Out-Null
        $probe = Join-Path $Cache ('probe-' + [guid]::NewGuid().ToString('N') + '.tmp')
        Set-Content -Path $probe -Value 'x'; Remove-Item $probe -Force
        Write-Check 'ok' 'Model folder can be written' $Cache
    } catch { Write-Check 'fail' 'Model folder can be written' ($Cache + ' : ' + $_.Exception.Message.Trim()) }
    foreach ($h in 'https://github.com', 'https://huggingface.co') {
        try { $r = Invoke-WebRequest $h -Method Head -UseBasicParsing -TimeoutSec 15; Write-Check 'ok' ('Internet: ' + $h) ('HTTP ' + [int]$r.StatusCode) }
        catch { Write-Check 'fail' ('Internet: ' + $h) ($_.Exception.Message.Trim() + ' (internet, proxy or firewall)') }
    }
    try {
        $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, [int]$port); $l.Start(); $l.Stop()
        Write-Check 'ok' ('Port ' + $port) 'free'
    } catch { Write-Check 'warn' ('Port ' + $port) 'in use. Close the other program or set OSKARON_PORT to another number.' }
    $o = Find-Ollama
    if ($o) { $ov = try { (& $o --version 2>&1 | Where-Object { "$_" -match 'version' } | Select-Object -First 1) } catch { 'cannot be started: ' + $_.Exception.Message.Trim() }; Write-Check 'ok' 'Ollama (the fallback)' ("$o $ov") }
    else { Write-Check 'warn' 'Ollama (the fallback)' 'not installed (oskaron offers to install it if llama.cpp is blocked)' }
    Write-Host ''
    if ($script:checkFailed -eq 0) { Write-Host '>>> Nothing is in the way. If it still does not work, send this whole output with your question to oskaron.ai@gmail.com.' }
    else { Write-Host ('>>> ' + $script:checkFailed + ' problem(s) found. Send this whole output with your question to oskaron.ai@gmail.com.') }
}

function Use-Ollama($why) {
    if ($why) { Write-Host ">>> $why" }
    $ollama = Find-Ollama
    if (-not $ollama) {
        Write-Host '>>> Ollama is not installed. It is a signed program from ollama.com that Windows normally allows.'
        if ([Console]::IsInputRedirected) { Write-Host '>>> Install Ollama from https://ollama.com/download and run "oskaron --ollama".'; return }
        $answer = Read-Host '>>> Download and start the Ollama installer now? It installs into your user folder. (y/n)'
        if ($answer -notmatch '^(y|j)') { Write-Host '>>> Nothing was installed. You can install Ollama later from https://ollama.com/download and then run "oskaron --ollama".'; return }
        $setup = Join-Path $env:TEMP 'OllamaSetup.exe'
        Write-Host '>>> Downloading the Ollama installer from ollama.com ...'
        Invoke-WebRequest 'https://ollama.com/download/OllamaSetup.exe' -OutFile $setup -UseBasicParsing
        Write-Host '>>> Starting the Ollama installer. Finish it, then this window continues.'
        Start-Process -FilePath $setup -Wait
        Remove-Item $setup -Force -ErrorAction SilentlyContinue
        $ollama = Find-Ollama
        if (-not $ollama) { Write-Host '>>> Ollama was not found after the installation. Install it from https://ollama.com/download and run "oskaron --ollama".'; return }
    }
    $started = $null
    if (-not (Test-OllamaUp)) {
        Write-Host '>>> Starting Ollama ...'
        $started = Start-Process -FilePath $ollama -ArgumentList 'serve' -WindowStyle Hidden -PassThru
        for ($i = 0; $i -lt 30 -and -not (Test-OllamaUp); $i++) { Start-Sleep -Seconds 1 }
        if (-not (Test-OllamaUp)) { Write-Host '>>> Ollama did not start.'; if ($started -and -not $started.HasExited) { Stop-Process -Id $started.Id -Force }; return }
    }
    $have = $false
    try { $have = [bool]((Invoke-RestMethod "$ollamaApi/api/tags").models | Where-Object { $_.name -eq $ollamaModel -or $_.name -eq "$ollamaModel`:latest" }) } catch {}
    if (-not $have) {
        Write-Host '>>> Downloading Oskaron Nano with Ollama (0.6 GB, once) ...'
        & $ollama pull $ollamaModel
        if ($LASTEXITCODE -ne 0) { Write-Host '>>> The download failed. Check your internet connection and try again.'; return }
    }
    # Ollama has no chat page of its own, so the Oskaron page is served from this window
    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add("http://127.0.0.1:$port/")
    try { $listener.Start() } catch { Write-Host ">>> Port $port is in use. Close the other Oskaron window or set OSKARON_PORT to another number."; return }
    try {
        $page = "$url/?api=$ollamaApi&model=" + [uri]::EscapeDataString($ollamaModel)
        Write-Host ">>> Oskaron is ready: $url  (stop with Ctrl+C)"
        if (-not $env:OSKARON_NO_BROWSER) { Start-Process $page }
        $types = @{ '/' = @('index.html', 'text/html; charset=utf-8'); '/index.html' = @('index.html', 'text/html; charset=utf-8'); '/logo.svg' = @('logo.svg', 'image/svg+xml') }
        while ($true) {
            $task = $listener.GetContextAsync()
            while (-not $task.AsyncWaitHandle.WaitOne(500)) { }
            $ctx = $task.Result
            $hit = $types[$ctx.Request.Url.AbsolutePath]
            if ($hit) {
                $bytes = [System.IO.File]::ReadAllBytes((Join-Path $Ui $hit[0]))
                $ctx.Response.ContentType = $hit[1]
                $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            } else { $ctx.Response.StatusCode = 404 }
            $ctx.Response.Close()
        }
    } finally {
        $listener.Stop()
        if ($started -and -not $started.HasExited) { Stop-Process -Id $started.Id -Force }
    }
}

if ($args -contains '--check') { Invoke-Check; exit ([int]($script:checkFailed -gt 0)) }
if ($args -contains '--ollama') { Use-Ollama $null; return }

if (-not (Test-Runtime)) {
    if (-not (Install-Runtime)) {
        Use-Ollama 'Without the Visual C++ runtime, llama.cpp cannot run on this computer. Oskaron can use Ollama instead, which brings everything it needs.'
        return
    }
}
Write-Host '>>> Starting Oskaron Nano (the first start downloads 0.6 GB) ...'
# The model is stored in the Oskaron folder, not in the user's .cache folder (which some computers do not allow writing to)
if (-not $env:LLAMA_CACHE) { try { New-Item -ItemType Directory -Force $Cache | Out-Null; $env:LLAMA_CACHE = $Cache } catch {} }
try {
    $p = Start-Process -FilePath $Server -ArgumentList @('-hf', $Model, '--alias', 'oskaron-nano', '--path', "`"$Ui`"", '--host', '127.0.0.1', '--port', $port, '-c', '2048') -NoNewWindow -PassThru
    $null = $p.Handle   # keeps the exit code readable after the program ends
} catch {
    Use-Ollama ('llama-server.exe could not be started (' + $_.Exception.Message.Trim() + '). Some computers only allow signed programs, and llama.cpp is not signed, so Windows may block it. Oskaron can use Ollama instead.')
    return
}
try {
    $ready = $false
    for ($i = 0; $i -lt 900 -and -not $p.HasExited; $i++) {
        try { Invoke-RestMethod "$url/health" -TimeoutSec 2 | Out-Null; $ready = $true; Write-Host ">>> Oskaron is ready: $url  (stop with Ctrl+C)"; if (-not $env:OSKARON_NO_BROWSER) { Start-Process $url }; break } catch { Start-Sleep -Seconds 1 }
    }
    $p.WaitForExit()
    # Windows codes for "a DLL is missing", "bad image", "access denied", "blocked by policy": llama.cpp cannot run here
    if (-not $ready -and @(-1073741515, -1073741701, -1073741790, -1073740760) -contains $p.ExitCode) {
        Use-Ollama ('llama-server.exe could not run on this computer (Windows code ' + $p.ExitCode + '). Oskaron can use Ollama instead.')
        return
    }
    if (-not $ready) {
        Write-Host ('>>> llama-server stopped before it was ready (exit code ' + $p.ExitCode + '). See the lines above.')
        Write-Host ('>>> If they say "failed to write file", check that ' + $Cache + ' can be written to (free disk space, antivirus, folder protection).')
        Write-Host '>>> If Windows blocked the program, run: oskaron --ollama'
    }
} finally {
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
}
'@
    $start = $start.Replace('__SERVER__', $server.Replace("'", "''")).Replace('__UI__', $ui.Replace("'", "''"))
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
