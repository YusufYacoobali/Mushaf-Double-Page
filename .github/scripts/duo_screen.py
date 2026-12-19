"""Fresh cover and inner-panel captures on one disposable Duo simulator."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time
import tempfile
from uuid import uuid4

from PIL import Image, ImageOps
from duo_native_input import atomic, wait_for


def ready(udid):
    root = Path.home() / 'Library/Developer/CoreSimulator/Devices' / udid / 'data/Containers/Data/Application'
    return wait_for(lambda: next(root.glob('*/Documents/duo-input-ready'), None),
                    'Duo XCTest screen driver', 180).parent


def request(folder, action, **kwargs):
    token = uuid4().hex
    reply = folder / 'duo-reply.json'
    atomic(folder / 'duo-command.json', json.dumps(dict(kwargs, id=token, action=action)))
    wait_for(lambda: reply.exists() and reply.read_text() == token, f'XCTest {action}', 45)
    return token


def capture(path, state):
    assert state['udid'] == os.environ['DUOCTL_UDID'], 'wrong Duo simulator'
    path.unlink(missing_ok=True)
    # XCUIScreen.main stays on the cover even after CoreMotion and the
    # foreground reader have switched to the inner screen on iOS 27.1.
    with tempfile.TemporaryDirectory() as tmp:
        if state['activeScreen'] == 'inner':
            source = Path(tmp) / 'panel.png'
            route = 'simctl io screenshot'
            subprocess.run(['xcrun', 'simctl', 'io', state['udid'], 'screenshot',
                            f'--display={state["displayId"]}', str(source)], check=True, timeout=110)
        else:
            assert state['activeScreen'] == 'cover'
            folder = Path(os.environ['DUO_XC_DIR'])
            token = request(folder, 'screen')
            source = folder / (token + '.png')
            route = 'XCUIScreen.main ' + token
        with Image.open(source) as image:
            size = ImageOps.exif_transpose(image).size
        width, height = state['sizePoints']
        assert size[0] * height == size[1] * width, f'wrong Duo panel: {size} vs {state}'
        shutil.copyfile(source, path)
        print(f'{route} panel={state["displayId"]} pixels={size} -> {path}', flush=True)


def display(udid, *args):
    # During a handover both LCDs can be inactive. Never send a second hinge
    # gesture just because the read-back raced the panel switch.
    for attempt in range(4):
        result = subprocess.run(['duoctl', '-d', udid, *args], capture_output=True, text=True, timeout=150)
        if result.returncode == 0:
            state = json.loads(result.stdout)
            if state['udid'] == udid and state.get('hingeAngle') is not None:
                return state
        elif 'no display is active' not in result.stderr:
            raise RuntimeError(result.stderr)
        time.sleep(2)
        if args[0] != 'rotate':
            args = ('state',)
    raise RuntimeError('No active Duo panel with a measured hinge angle')


if __name__ == '__main__':
    if sys.argv[1] == 'ready':
        print(ready(os.environ['DUOCTL_UDID']))
    elif sys.argv[1] == 'finish':
        request(Path(os.environ['DUO_XC_DIR']), 'finish')
    else:
        print(json.dumps(display(os.environ['DUOCTL_UDID'], *sys.argv[1:])))
