#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
case "$(uname -sm)" in
  'Darwin arm64')
    command -v brew >/dev/null || { echo "install Homebrew first: https://brew.sh" >&2; exit 1; }
    brew install uv ffmpeg yt-dlp
    uv tool install --force "mlx-audio>=0.6.10" --prerelease=allow  # 0.6.10 added Cohere Transcribe 2
    ;;
  'Linux x86_64'|'Linux aarch64')
    if [[ $EUID == 0 ]] && command -v apt-get >/dev/null; then
      apt-get update
      DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates python3-venv ffmpeg
    fi
    for cmd in python3 ffprobe ffmpeg; do
      command -v "$cmd" >/dev/null || { echo "error: install Python 3.11+ with venv and ffmpeg first" >&2; exit 1; }
    done
    python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))' || { echo 'error: install Python 3.11 or newer' >&2; exit 1; }
    envdir="$HOME/.local/share/vidscribe"
    python3 -m venv "$envdir"
    "$envdir/bin/python" -m pip install --no-cache-dir 'numpy>=2,<3' 'onnxruntime>=1.28,<2' 'tokenizers>=0.21,<1' 'faster-whisper==1.2.1' 'yt-dlp[default]' pycountry
    "$envdir/bin/python" -I "$root/lib/install_linux.py"
    ;;
  *) echo 'vidscribe needs an Apple Silicon Mac or x86_64/arm64 Linux' >&2; exit 1;;
esac
mkdir -p "$HOME/.local/bin"
ln -sf "$root/bin/vidscribe" "$HOME/.local/bin/vidscribe"
echo "installed: ~/.local/bin/vidscribe (make sure ~/.local/bin is on PATH)"
echo "agent skill: run 'npx skills add SamuelZ12/vidscribe' in your project"
