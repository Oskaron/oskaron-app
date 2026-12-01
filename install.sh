#!/bin/sh
# Oskaron for macOS:
#   curl -fsSL https://raw.githubusercontent.com/Oskaron/oskaron-app/main/install.sh | sh
#
# Installs into ~/.oskaron (nothing system-wide):
#   - llama.cpp: official programs from github.com/ggml-org/llama.cpp (fixed version below)
#   - the Oskaron chat page from github.com/Oskaron/oskaron-app
#   - the command "oskaron", which starts Oskaron Nano and opens the chat page in your browser
# The model (0.6 GB) is downloaded from huggingface.co/Oskaron once, on the first start.
# Everything runs on your computer. Remove everything with: rm -rf ~/.oskaron ~/.local/bin/oskaron

main() {
set -eu

LLAMA_VERSION="b12864"
UI_BASE="${OSKARON_UI_BASE:-https://raw.githubusercontent.com/Oskaron/oskaron-app/main}"
DIR="$HOME/.oskaron"

say() { echo ">>> $*"; }
fail() { echo "Error: $*" >&2; exit 1; }
command -v curl >/dev/null 2>&1 || fail "curl is missing."
command -v tar >/dev/null 2>&1 || fail "tar is missing."

case "$(uname -s)-$(uname -m)" in
    Darwin-arm64)   BUILD="macos-arm64" ;;
    Darwin-x86_64)  BUILD="macos-x64" ;;
    *) fail "This installer is for macOS. On Windows use install.ps1 (see the README)." ;;
esac

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 1. llama.cpp
say "Downloading llama.cpp $LLAMA_VERSION ($BUILD) from github.com/ggml-org/llama.cpp ..."
curl -fsSL "https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA_VERSION/llama-$LLAMA_VERSION-bin-$BUILD.tar.gz" -o "$TMP/llama.tar.gz"
rm -rf "$DIR/llama"
mkdir -p "$DIR/llama"
tar -xzf "$TMP/llama.tar.gz" -C "$DIR/llama"
SERVER="$(find "$DIR/llama" -type f -name llama-server | head -n 1)"
[ -n "$SERVER" ] || fail "llama-server was not found in the download."
chmod +x "$SERVER"

# 2. Oskaron chat page
say "Downloading the Oskaron chat page ..."
mkdir -p "$DIR/ui"
if [ -n "${OSKARON_UI_DIR:-}" ]; then
    cp "$OSKARON_UI_DIR/index.html" "$OSKARON_UI_DIR/logo.svg" "$DIR/ui/"
else
    curl -fsSL "$UI_BASE/index.html" -o "$DIR/ui/index.html"
    curl -fsSL "$UI_BASE/logo.svg" -o "$DIR/ui/logo.svg"
fi

# 3. The command "oskaron"
cat > "$DIR/oskaron" <<EOF
#!/bin/sh
# Starts Oskaron Nano on this computer and opens the chat page. Stop with Ctrl+C.
PORT="\${OSKARON_PORT:-8080}"
URL="http://127.0.0.1:\$PORT"
echo ">>> Starting Oskaron Nano (the first start downloads 0.6 GB) ..."
(
    i=0
    while [ "\$i" -lt 900 ]; do
        if curl -fs "\$URL/health" >/dev/null 2>&1; then
            echo ">>> Oskaron is ready: \$URL  (stop with Ctrl+C)"
            if [ -z "\${OSKARON_NO_BROWSER:-}" ]; then open "\$URL"; fi
            exit 0
        fi
        i=\$((i + 1)); sleep 1
    done
) &
exec "$SERVER" -hf Oskaron/Oskaron-Nano-300M-GGUF:BF16 --alias oskaron-nano \\
    --path "$DIR/ui" --host 127.0.0.1 --port "\$PORT" -c 2048 "\$@"
EOF
chmod +x "$DIR/oskaron"

mkdir -p "$HOME/.local/bin"
ln -sf "$DIR/oskaron" "$HOME/.local/bin/oskaron"
case ":$PATH:" in
    *":$HOME/.local/bin:"*) say "Installed. Start it any time with: oskaron" ;;
    *) say "Installed. Start it any time with: ~/.oskaron/oskaron" ;;
esac

# 4. Start now
if [ -z "${OSKARON_NO_START:-}" ]; then
    exec "$DIR/oskaron"
fi
}
main "$@"
