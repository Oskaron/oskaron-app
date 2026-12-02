# Oskaron

Run Oskaron Nano on your own computer, with the Oskaron chat page. One command installs everything
into your user folder and opens the chat in your browser. Everything runs locally; your chats stay on
your computer.

## Install

macOS:

```
curl -fsSL https://raw.githubusercontent.com/Oskaron/oskaron-app/main/install.sh | sh
```

Windows (Command Prompt or PowerShell):

```
powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/Oskaron/oskaron-app/main/install.ps1 | iex"
```

After that, start it any time with `oskaron` (on Windows in a new window). Stop it with Ctrl+C.

## What the installer does

1. Downloads [llama.cpp](https://github.com/ggml-org/llama.cpp) (official release, fixed version) into
   `~/.oskaron` (Windows: `%LOCALAPPDATA%\Oskaron`). Nothing is installed system-wide, no administrator rights.
2. Downloads the Oskaron chat page (`index.html`, `logo.svg`) from this repository.
3. Creates the command `oskaron`. It starts `llama-server` with
   [Oskaron Nano 300M](https://huggingface.co/Oskaron/Oskaron-Nano-300M-GGUF) and opens `http://127.0.0.1:8080`.
   The model (0.6 GB) is downloaded from Hugging Face on the first start.

The server listens only on your own computer (127.0.0.1). It also offers a chat API at
`http://127.0.0.1:8080/v1`.

## If Windows blocks the program

Some computers only allow signed programs (Smart App Control in Windows 11, AppLocker or rules set by a
company or school). The llama.cpp programs are not signed, so Windows may refuse to start `llama-server.exe`
and show a message like "An application control policy has blocked this file".

Then `oskaron` offers [Ollama](https://ollama.com/download) instead, which is signed. If Ollama is missing, it asks
before it downloads the official Ollama installer (it installs into your user folder). It then downloads
Oskaron Nano through Ollama and serves the same chat page from the terminal window. You can also choose this
way yourself at any time with `oskaron --ollama`.

If your computer blocks Ollama as well, an administrator has to allow it. Nothing else we offer can run there.

## Remove

- macOS: `rm -rf ~/.oskaron ~/.local/bin/oskaron`
- Windows: delete `%LOCALAPPDATA%\Oskaron` and remove it from your user `Path`. If you installed Ollama for it, you can remove it in Windows Settings under Apps.

The downloaded model stays in the local download cache.

## License

Apache License 2.0. llama.cpp is MIT licensed. Oskaron Nano is released under the Apache License 2.0.
