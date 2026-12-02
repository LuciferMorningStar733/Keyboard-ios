"""Capture a simulator app stack during slow tests; never affects test results."""
import subprocess, time
from pathlib import Path
time.sleep(45)
try:
    ids = subprocess.check_output(['pgrep', '-x', 'RahmanKeyboard'], text=True).split()
    for pid in ids:
        path = Path('build') / f'stall-sample-{pid}.txt'
        subprocess.run(['sample', pid, '3', '-file', str(path)], timeout=20, check=False)
except (subprocess.SubprocessError, OSError):
    pass
