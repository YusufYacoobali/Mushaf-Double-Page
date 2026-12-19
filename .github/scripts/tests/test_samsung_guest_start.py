from pathlib import Path
import sys
import unittest
from unittest.mock import Mock, call

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from prepare_samsung_foldable_avd import start_qa_adbd


class SamsungGuestStartupTests(unittest.TestCase):
    def test_reconnect_checks_if_emulator_daemon_already_restarted(self):
        closed = RuntimeError("adb: unable to connect for root: closed")
        command = Mock(side_effect=[closed, "", "0"])
        start_qa_adbd(command)
        self.assertEqual(command.call_args_list, [
            call("root", timeout=30), call("wait-for-device", timeout=30),
            call("shell", "id", "-u", timeout=10, check=False),
        ])

    def test_transport_retry_is_bounded_and_other_errors_are_fatal(self):
        closed = RuntimeError("adb: unable to connect for root: closed")
        command = Mock(side_effect=[closed, "", "2000", closed])
        with self.assertRaisesRegex(RuntimeError, "closed"):
            start_qa_adbd(command)
        self.assertEqual(command.call_count, 4)
        command = Mock(side_effect=RuntimeError("not a supported image"))
        with self.assertRaisesRegex(RuntimeError, "supported image"):
            start_qa_adbd(command)
        command.assert_called_once()
