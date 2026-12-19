"""Fresh cover and inner-panel captures on one disposable Duo simulator."""
from contextlib import redirect_stderr
import json
import os
from pathlib import Path
import runpy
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


def native_tools():
    # The caller created this exact UDID. Avoid duoctl's redundant booted
    # device listing and put a deadline on each separate host service call.
    tools = runpy.run_path(str(Path(shutil.which('duoctl')).resolve()), run_name='reader_panel')

    def run(args, check=True, capture=True):
        print('Duo host:', *args[:6], file=sys.stderr, flush=True)
        return subprocess.run(args, check=check, text=True, capture_output=capture, timeout=45)

    tools['helper'].__globals__['run'] = run
    return tools


def panel_state(tools, udid, expected=None):
    for attempt in range(4):
        try:
            state = tools['state'](udid)
            if (state['udid'] == udid and state.get('hingeAngle') is not None
                    and (expected is None or state['activeScreen'] == expected)):
                return state
        except (tools['DuoError'], subprocess.SubprocessError) as exc:
            print('Waiting for a live Duo panel:', exc, file=sys.stderr, flush=True)
        time.sleep(2)
    raise RuntimeError('No active Duo panel with a measured hinge angle')


def display(udid, action, *args):
    tools = native_tools()
    if action == 'state':
        return panel_state(tools, udid)
    if action == 'rotate':
        state = panel_state(tools, udid)
        for orientation in tools['DEVICE_ORIENTATIONS']:
            if state['orientation'] == args[0]:
                return state
            tools['helper'](udid, 'orientation', orientation)
            time.sleep(1)
            state = panel_state(tools, udid)
        assert state['orientation'] == args[0], state
        return state
    # Sweep once. Retry only the read-back if both LCDs go dark during
    # the handover or devicectl stalls. Never repeat the physical action.
    target = tools['POSTURES'][action]
    current = panel_state(tools, udid)['hingeAngle']
    if abs(current - target) > 1:
        tools['helper'](udid, 'hinge-sweep', current, target, float(args[1]))
        time.sleep(1)
    return panel_state(tools, udid, 'cover' if action == 'close' else 'inner')


if __name__ == '__main__':
    if sys.argv[1] == 'ready':
        print(ready(os.environ['DUOCTL_UDID']))
    elif sys.argv[1] == 'finish':
        request(Path(os.environ['DUO_XC_DIR']), 'finish')
    else:
        # ci_run combines both streams into the JSON value file.
        with open('screenshots/operations/panel.log', 'a') as log, redirect_stderr(log):
            state = display(os.environ['DUOCTL_UDID'], *sys.argv[1:])
        print(json.dumps(state))
