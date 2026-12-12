import subprocess
from pathlib import Path

import pytest


@pytest.fixture
def run_bash(tmp_path):
    library = Path(__file__).resolve().parents[1] / "gukebox.sh"

    def run(script, *args):
        return subprocess.run(
            ["bash", "-c", 'source "$0" || exit 99\n' + script, library, *args],
            cwd=tmp_path,
            check=False,
            capture_output=True,
            text=True,
            timeout=6,
        )

    return run
