#!/usr/bin/env python3
"""Record the turn and send both touch endpoints to the same measured LCD."""
import json
import os
from pathlib import Path
import signal
import subprocess
import time

from PIL import Image

from duo_screen import native_tools


def measured_touch_panel(state, inventory, png):
    # The inactive inner LCD's cached rotation can be stale. Only reuse its
    # physical ID and dimensions, with the rotation of the just-verified PNG.
    panel = next((p for p in inventory if p['displayId'] == state['displayId']
                  and p['uniqueId'] == state['displayUUID'] and not p.get('primary')), None)
    if panel is None:
        return None
    with Image.open(png) as image:
        rotation = {1: 'rot0', 6: 'rot90', 3: 'rot180', 8: 'rot270'}.get(image.getexif().get(274))
        if not rotation or list(image.size) != panel['bounds'][1]:
            return None
    return dict(panel, currentOrientation=rotation)


def book_panel(udid, native, directory):
    state = json.loads((directory / 'book-display.json').read_text())
    assert state['udid'] == udid and state['activeScreen'] == 'inner'
    assert state['orientation'] == 'landscape' and 60 <= state['hingeAngle'] <= 120
    panel = None
    inventory = directory / 'panels.json'
    if inventory.exists():
        panel = measured_touch_panel(state, json.loads(inventory.read_text()),
                                     directory / 'duo-half-open-book-max-100.png')
    if panel is None:
        # Do not wait indefinitely for another Device Hub inventory.
        print('Checking live Duo touch orientation', flush=True)
        result = subprocess.run(['xcrun', 'devicectl', 'device', 'info', 'displays',
                                 '-d', udid, '--json-output', '-'], text=True,
                                check=True, capture_output=True, timeout=45)
        active = [p for p in json.loads(result.stdout)['result']['displays']
                  if p.get('name', '').startswith('LCD') and p.get('active')]
        assert len(active) == 1 and not active[0].get('primary')
        panel = active[0]
        assert panel['displayId'] == state['displayId']
        assert not state.get('displayUUID') or panel['uniqueId'] == state['displayUUID']
    assert list(native['ui_size'](panel)) == state['sizePoints'] == [951, 669]
    print(f"Book swipe panel={panel['displayId']} rotation={panel['currentOrientation']}", flush=True)
    return panel


def main():
    native = native_tools()
    udid = os.environ['DUOCTL_UDID']
    panel = book_panel(udid, native, Path('screenshots'))
    start = native['to_native'](panel, 540, 300)
    end = native['to_native'](panel, 900, 300)
    # Resolve the already built helper before starting video. A slow recording
    # must not block the only swipe or cause an ambiguous gesture to be replayed.
    command = ['xcrun', 'simctl', 'spawn', udid, str(native['helper_path']()),
               'swipe', panel['uniqueId'], *map(str, (*start, *end, .3))]
    with open('screenshots/duo-video.log', 'w') as log:
        process = subprocess.Popen(['xcrun', 'simctl', 'io', udid, 'recordVideo',
                                    f"--display={panel['displayId']}", '--codec=h264',
                                    'screenshots/duo-half-open-book.mov'], stdout=log, stderr=subprocess.STDOUT)
        try:
            time.sleep(1.5)
            print('Sending one swipe to the inner touchscreen', flush=True)
            swipe = subprocess.Popen(command)
            try:
                swipe.wait(timeout=15)
                time.sleep(1.5)
            except subprocess.TimeoutExpired:
                print('Stopping video while waiting for simctl spawn', flush=True)
        finally:
            if process.poll() is None:
                process.send_signal(signal.SIGINT)
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        try:
            status = swipe.wait(timeout=60)
        except subprocess.TimeoutExpired:
            swipe.kill()
            swipe.wait()
            raise
        if status:
            raise subprocess.CalledProcessError(status, command)


if __name__ == '__main__':
    main()
