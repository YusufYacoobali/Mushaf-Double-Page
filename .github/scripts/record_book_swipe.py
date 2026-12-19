#!/usr/bin/env python3
"""Record the turn and send both touch endpoints to the same measured LCD."""
import os
import runpy
import shutil
import signal
import subprocess
import time
from pathlib import Path

native = runpy.run_path(str(Path(shutil.which('duoctl')).resolve()), run_name='reader_video')
udid = os.environ['DUOCTL_UDID']
active = [d for d in native['displays'](udid) if d.get('active')]
assert len(active) == 1 and not active[0].get('primary')
panel = active[0]
assert native['ui_size'](panel)[0] > native['ui_size'](panel)[1]
start = native['to_native'](panel, 540, 300)
end = native['to_native'](panel, 900, 300)
with open('screenshots/duo-video.log', 'w') as log:
    process = subprocess.Popen(['xcrun', 'simctl', 'io', udid, 'recordVideo',
                                f"--display={panel['displayId']}", '--codec=h264',
                                'screenshots/duo-half-open-book.mov'], stdout=log, stderr=subprocess.STDOUT)
    try:
        time.sleep(1.5)
        native['helper'](udid, 'swipe', panel['uniqueId'], *start, *end, .3)
        time.sleep(1.5)
    finally:
        if process.poll() is None:
            process.send_signal(signal.SIGINT)
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
