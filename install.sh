#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
envdir="$HOME/.local/share/vidscribe"
nvidia=0
if [[ $# == 1 && $1 == --nvidia ]]; then nvidia=1
elif (( $# )); then echo 'usage: ./install.sh [--nvidia]' >&2; exit 2; fi
[[ -L $envdir/cohere ]] && nvidia=1  # updates keep the NVIDIA install
if (( nvidia )) && [[ $(uname -sm) != 'Linux x86_64' ]]; then echo 'error: --nvidia needs x86_64 Linux' >&2; exit 1; fi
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
    python3 -I -c 'import sys; sys.exit(sys.version_info < (3, 11))' || { echo 'error: install Python 3.11 or newer' >&2; exit 1; }
    if [[ -L $envdir/bin/python && ! -x $envdir/bin/python ]]; then
      echo "error: broken Python environment. Move $envdir aside and rerun ./install.sh" >&2
      exit 1
    fi
    python3 -I -m venv "$envdir"
    "$envdir/bin/python" -I -m pip install --no-cache-dir 'numpy>=2,<3' 'onnxruntime>=1.28,<2' 'tokenizers>=0.21,<1' 'faster-whisper==1.2.1' 'yt-dlp[default]' pycountry
    if (( nvidia )); then
      "$envdir/bin/python" -I -m pip install --no-cache-dir 'torch==2.11.0' 'torchaudio==2.11.0' 'transformers==5.27.1'
      "$envdir/bin/python" -I "$root/lib/install_linux.py" --nvidia
    else
      "$envdir/bin/python" -I "$root/lib/install_linux.py"
    fi
    command -v deno >/dev/null || echo 'note: some YouTube URLs need Deno on PATH (https://deno.com/)' >&2
    ;;
  *) echo 'vidscribe needs an Apple Silicon Mac or x86_64/arm64 Linux' >&2; exit 1;;
esac
mkdir -p "$HOME/.local/bin"
ln -sf "$root/bin/vidscribe" "$HOME/.local/bin/vidscribe"
echo "installed: ~/.local/bin/vidscribe (make sure ~/.local/bin is on PATH)"
echo "agent skill: run 'npx skills add SamuelZ12/vidscribe' in your project"
