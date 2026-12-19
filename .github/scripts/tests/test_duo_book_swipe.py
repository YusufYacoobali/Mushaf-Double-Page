import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import record_book_swipe as swipe


class BookSwipeTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.screen = self.root / 'duo-half-open-book-max-100.png'
        state = dict(udid='sim', displayId=3, displayUUID='lcd', hingeAngle=90, activeScreen='inner',
                     orientation='landscape', sizePoints=[951, 669])
        self.panel = dict(displayId=3, uniqueId='lcd', primary=False, active=False, name='LCD2',
                          bounds=[[0, 0], [669, 951]], currentOrientation='rot0')
        (self.root / 'panels.json').write_text(json.dumps([self.panel]))
        (self.root / 'book-display.json').write_text(json.dumps(state))
        self.native = {'ui_size': lambda p: (951, 669) if p['currentOrientation'] in ('rot90', 'rot270')
                       else (669, 951)}

    @patch.object(swipe.subprocess, 'run')
    def test_fresh_png_orientation_supersedes_inactive_lcd_rotation(self, run):
        for tag, rotation in [(6, 'rot90'), (8, 'rot270')]:
            exif = Image.Exif()
            exif[274] = tag
            Image.new('RGB', (669, 951)).save(self.screen, exif=exif)
            panel = swipe.book_panel('sim', self.native, self.root)
            self.assertEqual(panel['currentOrientation'], rotation)
            run.assert_not_called()

    @patch.object(swipe.subprocess, 'run')
    def test_unknown_rotation_needs_bounded_live_query_matching_inner_lcd(self, run):
        Image.new('RGB', (951, 669)).save(self.screen)
        for uid in ['lcd', 'other']:
            panel = dict(self.panel, uniqueId=uid, active=True, currentOrientation='rot270')
            run.return_value = Mock(stdout=json.dumps({'result': {'displays': [panel]}}))
            if uid == 'lcd':
                self.assertEqual(swipe.book_panel('sim', self.native, self.root), panel)
                self.assertEqual(run.call_args.kwargs['timeout'], 45)
            else:
                with self.assertRaises(AssertionError):
                    swipe.book_panel('sim', self.native, self.root)
