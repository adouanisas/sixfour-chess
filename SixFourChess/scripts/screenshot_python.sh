# Sourced by the two screenshot commands from SixFourChess/.
if [[ -z "${PYTHON:-}" ]]; then
  PYTHON=python3
  if [[ -x .venv/bin/python ]]; then
    PYTHON=.venv/bin/python
  fi
fi
if ! command -v "$PYTHON" >/dev/null; then
  echo "Python not found: $PYTHON. Set PYTHON to a Python 3 executable with Pillow." >&2
  exit 1
fi
