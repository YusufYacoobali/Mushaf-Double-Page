import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import duo_screen


class ScreenTests(unittest.TestCase):
    def test_transient_dark_panel_does_not_replay_hinge(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            source = folder / 'geometry.json'
            native = dict(closed=True, divisions=[], viewport=dict(width=466, height=678))
            source.write_text(json.dumps(dict(native=native)))
            self.assertIsNone(duo_screen.measured_panel('sim', 180, source, []))
            native.update(closed=False, viewport=dict(width=669, height=951))
            source.write_text(json.dumps(dict(native=native)))
            self.assertIsNone(duo_screen.measured_panel('sim', 90, source, []))
            state = duo_screen.measured_panel('sim', 180, source, [dict(primary=False, displayId=9, uniqueId='lcd')])
            self.assertEqual(state['displayId'], 9)
            self.assertEqual(state['activeScreen'], 'inner')
            tools = dict(hinge_angle=Mock(return_value=0), helper=Mock(), POSTURES={'open': 180})
            with patch.object(duo_screen, 'native_tools', return_value=tools), patch.object(duo_screen.time, 'sleep'), \
                    patch.object(duo_screen, 'panel_state', return_value=state):
                self.assertEqual(duo_screen.display('sim', 'open', '--duration', '1.5'), state)
                tools['helper'].assert_called_once_with('sim', 'hinge-sweep', 0, 180, 1.5)

    def test_xctest_rejects_stale_or_wrong_panel(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, DUOCTL_UDID='sim', DUO_XC_DIR=tmp), \
                patch.object(duo_screen, 'request', return_value='fresh'):
            state = dict(udid='sim', activeScreen='cover', sizePoints=[466, 678], displayId=1)
            png = Path(tmp) / 'reader.png'
            png.write_bytes(b'stale')
            with self.assertRaises(FileNotFoundError):
                duo_screen.capture(png, state)
            self.assertFalse(png.exists())
            source = Path(tmp) / 'fresh.png'
            Image.new('RGB', (669, 951)).save(source)
            with self.assertRaisesRegex(AssertionError, 'wrong Duo panel'):
                duo_screen.capture(png, state)
            Image.new('RGB', (932, 1356)).save(source)
            duo_screen.capture(png, state)
            self.assertEqual(source.read_bytes(), png.read_bytes())
            with self.assertRaisesRegex(AssertionError, 'wrong Duo simulator'):
                duo_screen.capture(png, dict(state, udid='other'))

    def test_cold_driver_uses_measured_cover_and_rejects_stale_or_wrong_panel(self):
        state = dict(udid='sim', activeScreen='cover', sizePoints=[466, 678], displayId=7)
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, DUOCTL_UDID='sim', DUO_XC_DIR=''), \
                patch.object(duo_screen.subprocess, 'run') as runner:
            png = Path(tmp) / 'cover.png'
            png.write_bytes(b'stale')
            with self.assertRaises(FileNotFoundError):
                duo_screen.capture(png, state)
            self.assertFalse(png.exists())

            def shot(command, **kwargs):
                self.assertEqual(command[:-1], ['xcrun', 'simctl', 'io', 'sim', 'screenshot', '--display=7'])
                Image.new('RGB', size).save(command[-1])

            runner.side_effect = shot
            size = (669, 951)
            with self.assertRaisesRegex(AssertionError, 'wrong Duo panel'):
                duo_screen.capture(png, state)
            size = (1398, 2034)
            duo_screen.capture(png, state)
            with Image.open(png) as screen:
                self.assertEqual(screen.size, size)

    def test_unfolded_bypasses_cover_and_targets_selected_display(self):
        def shot(command, **kwargs):
            self.assertEqual(command[:-1], ['xcrun', 'simctl', 'io', 'sim', 'screenshot', '--display=3'])
            Image.new('RGB', (669, 951)).save(command[-1])

        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, DUOCTL_UDID='sim'), \
                patch.object(duo_screen.subprocess, 'run', side_effect=shot):
            png = Path(tmp) / 'inner.png'
            state = dict(udid='sim', activeScreen='inner', sizePoints=[669, 951], displayId=3)
            duo_screen.capture(png, state)
            self.assertTrue(png.exists())
