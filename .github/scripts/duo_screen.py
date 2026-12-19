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
                    'Duo XCTest screen driver', 300).parent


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
        # Cold hosted runners can time out installing the XCTest driver.
        # simctl can address either measured panel without activating a test
        # runner. Use a new file for every attempt, including permission checks.
        assert state['activeScreen'] in ('cover', 'inner'), 'unknown Duo panel'
        if state['activeScreen'] == 'inner' or not os.getenv('DUO_XC_DIR'):
            source = Path(tmp) / 'panel.png'
            route = 'simctl io screenshot'
            subprocess.run(['xcrun', 'simctl', 'io', state['udid'], 'screenshot',
                            f'--display={state["displayId"]}', str(source)], check=True, timeout=110)
        else:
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
    return runpy.run_path(str(Path(shutil.which('duoctl')).resolve()), run_name='reader_panel')


def measured_panel(udid, angle, source, displays):
    # Native ReaderRegionProbe is UIKit's view of the current window. Require
    # agreement with the independent CoreMotion measurement before capture.
    native = json.loads(source.read_text())['native']
    cover = native['closed']
    if cover != (angle <= 15):
        return None
    width, height = (native['viewport'][key] for key in ('width', 'height'))
    if sorted([width, height]) != ([466, 678] if cover else [669, 951]):
        return None
    if not cover and any(d['active'] for d in native['divisions']) != (60 <= angle <= 120):
        return None
    panel = next((d for d in displays if bool(d.get('primary')) == cover), None)
    # The iOS 27.1 Duo routes measured in run 50483476488. These are only
    # capture selectors. A different panel must fail the independent PNG test.
    return dict(udid=udid, hingeAngle=angle, activeScreen='cover' if cover else 'inner',
                displayId=panel['displayId'] if panel else (1 if cover else 3),
                displayUUID=panel['uniqueId'] if panel else None,
                selectorSource='devicectl' if panel else 'iOS 27.1 Duo route',
                orientation='portrait' if width < height else 'landscape',
                sizePoints=[width, height], measurement='CoreMotion + UIKit')


def panel_state(tools, udid, expected=None):
    if "DUO_GEOMETRY" not in os.environ:
        return tools['state'](udid)
    source = Path(os.environ['DUO_GEOMETRY'])
    inventory = Path('screenshots/panels.json')
    if not inventory.exists():
        # Query the LCD identifiers once, without launching another Device
        # Hub request on each hinge/rotation/gesture.
        try:
            result = subprocess.run(['xcrun', 'devicectl', 'device', 'info', 'displays',
                                     '-d', udid, '--json-output', '-'], text=True,
                                    capture_output=True, check=True, timeout=35)
            panels = [p for p in json.loads(result.stdout)['result']['displays']
                      if p.get('name', '').startswith('LCD')]
        except subprocess.SubprocessError as exc:
            print('Display inventory unavailable:', exc, file=sys.stderr, flush=True)
            panels = []
        inventory.write_text(json.dumps(panels, indent=2))
    panels = json.loads(inventory.read_text())
    angle = tools['hinge_angle'](udid)
    if angle is None:
        raise RuntimeError('Missing CoreMotion hinge angle')
    def settled():
        if not source.exists():
            return None
        state = measured_panel(udid, angle, source, panels)
        if state and (expected is None or expected == state['activeScreen']):
            return state
    return wait_for(settled, f'UIKit panel at {angle} degrees', 40)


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
            time.sleep(3)
            state = panel_state(tools, udid)
        assert state['orientation'] == args[0], state
        return state
    # Sweep once. Retry only the read-back if both LCDs go dark during
    # the handover or devicectl stalls. Never repeat the physical action.
    target = tools['POSTURES'][action]
    current = tools['hinge_angle'](udid)
    assert current is not None
    if abs(current - target) > 1:
        tools['helper'](udid, 'hinge-sweep', current, target, float(args[1]))
        time.sleep(3)
    return panel_state(tools, udid, 'cover' if action == 'close' else 'inner')


if __name__ == '__main__':
    if sys.argv[1] == 'ready':
        try:
            print(ready(os.environ['DUOCTL_UDID']))
        except RuntimeError as error:
            print(error, file=sys.stderr)
            sys.exit(124)
    elif sys.argv[1] == 'finish':
        request(Path(os.environ['DUO_XC_DIR']), 'finish')
    else:
        # ci_run combines both streams into the JSON value file.
        with open('screenshots/operations/panel.log', 'a') as log, redirect_stderr(log):
            state = display(os.environ['DUOCTL_UDID'], *sys.argv[1:])
        print(json.dumps(state))
