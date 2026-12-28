#!/bin/sh
# One-time local install. Nothing is downloaded when scanning a manuscript.
set -eu
cd "$(dirname "$0")"
prefix="$HOME/.local/share/AlmostPoetics/ja-unidic"
if [ ! -e "$prefix" ]; then
    uv venv --python 3.12 "$prefix"
fi
py="$prefix/bin/python"
"$py" -I -c 'import sys; sys.exit(0 if sys.version_info[:2]==(3,12) else "Expected Python 3.12 in the reader environment")'
uv pip install --python "$py" --require-hashes --only-binary fugashi -r requirements.txt
"$py" -I -X utf8 propose.py </dev/null
