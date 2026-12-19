"""Run the production decoder on real clips. No network or mobile SDK needed."""
import ctypes as c
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "packages/quran_pcm_audio/ios/Classes/MP3/MushafMp3.c"
FIXTURES = ROOT / "test/fixtures/gapless"


def packets(path):
    """Independent splitter for these specific MPEG-1, 44.1 kHz fixtures."""
    data = path.read_bytes()
    pos = 0
    if data.startswith(b"ID3"):
        pos = 10 + sum(b << (7 * (3-i)) for i, b in enumerate(data[6:10]))
    result = []
    while data[pos:pos+2] in (b"\xff\xfb", b"\xff\xfa"):
        header = data[pos+2]
        rate = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192,
                224, 256, 320][header >> 4]
        size = 144000 * rate // 44100 + ((header >> 1) & 1)
        if not rate or header & 12 or pos+size > len(data):
            raise ValueError(path)
        result.append(data[pos:pos+size])
        pos += size
    if not result:
        raise ValueError(path)
    return result


class ContinuousMP3(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.folder = Path(cls.tmp.name)
        library = cls.folder / ("codec.dll" if os.name == "nt" else "codec.so")
        compiler = os.getenv("CC", "gcc" if os.name == "nt" else "cc")
        subprocess.run([compiler, "-O2", "-std=c11", "-shared", "-fPIC", str(SOURCE),
                        "-o", str(library), "-lm"], check=True)
        lib = cls.lib = c.CDLL(str(library))
        lib.mushaf_mp3_create.restype = c.c_void_p
        lib.mushaf_mp3_begin.argtypes = [c.c_void_p, c.c_char_p, c.c_int, c.c_char_p]
        lib.mushaf_mp3_read.argtypes = [c.c_void_p, c.POINTER(c.c_int16), c.c_int]
        lib.mushaf_mp3_overlap.argtypes = [c.c_void_p]
        lib.mushaf_mp3_destroy.argtypes = [c.c_void_p]
        lib.mushaf_mp3_destroy.restype = None

    @classmethod
    def tearDownClass(cls):
        if sys.platform == "win32":
            import _ctypes
            _ctypes.FreeLibrary(cls.lib._handle)
        cls.tmp.cleanup()

    def decode(self, paths, start=112001, previous=None, verses=None):
        handle = self.lib.mushaf_mp3_create()
        self.assertTrue(handle)
        samples = (c.c_int16 * 6912)()
        parts, overlaps = [], []
        try:
            for i, path in enumerate(paths):
                verse = start+i if verses is None else verses[i]
                prior = os.fsencode(previous) if previous and i == 0 else None
                ready = self.lib.mushaf_mp3_begin(handle, os.fsencode(path), verse, prior)
                overlaps.append(self.lib.mushaf_mp3_overlap(handle))
                if not ready:
                    parts.append(None)  # platform decoder
                    continue
                pcm = bytearray()
                while True:
                    n = self.lib.mushaf_mp3_read(handle, samples, 3456)
                    self.assertGreaterEqual(n, 0, path)
                    if not n:
                        break
                    pcm.extend(bytes(samples)[:4*n])
                self.assertTrue(pcm)
                parts.append(pcm)
        finally:
            self.lib.mushaf_mp3_destroy(handle)
        return parts, overlaps

    def test_exact_pcm_with_and_without_overlap(self):
        for name, duplicate in (("husary", 0), ("shaatree", 0), ("minshawy_mujawwad", 1)):
            with self.subTest(name=name):
                paths = sorted(FIXTURES.glob(name+"-112*.mp3"))
                self.assertEqual(len(paths), 4)
                frames = [packets(path) for path in paths]
                actual, overlaps = self.decode(paths)
                self.assertIsNone(actual[0])  # first packet requires unavailable history
                self.assertEqual(overlaps, [0] + [duplicate*1152]*3)
                if duplicate:
                    for a, b in zip(frames, frames[1:]):
                        self.assertEqual(a[-1], b[0])
                # Decode 2-4 as a single file, primed from 1. The first duplicate
                # is part of a cold start but was already output in normal playback.
                joined = self.folder / "joined.mp3"
                joined.write_bytes(b"".join(frames[1] + frames[2][duplicate:] + frames[3][duplicate:]))
                reference = self.decode([joined], 112002, paths[0])[0][0]
                self.assertEqual(len(reference), 4608*sum(map(len, frames[1:])) - 9216*duplicate)
                self.assertTrue(reference[4608*duplicate:] == b"".join(actual[1:]))
                for i in range(1, 4):
                    cold = self.decode([paths[i]], 112001+i, paths[i-1])[0][0]
                    self.assertTrue(cold[4608*duplicate:] == actual[i])

    def test_known_ancillary_byte_at_a_real_packet_boundary(self):
        # Frame 280 has 334 bytes available, but 281 refers back only 333.
        # The same encoder layout occurs on both sides inside this recording.
        prior = FIXTURES / "minshawy_mujawwad-112002.mp3"
        original = FIXTURES / "minshawy_mujawwad-112003.mp3"
        frames = packets(original)
        first, second = self.folder / "first.mp3", self.folder / "second.mp3"
        first.write_bytes(b"".join(frames[:281]))
        second.write_bytes(b"".join(frames[281:]))
        whole = self.decode([original], 112003, prior)[0][0]
        split, overlaps = self.decode([first, second], 112003, prior)
        self.assertEqual(overlaps, [0, 0])
        self.assertTrue(whole == b"".join(split))

    def test_reset_and_unverified_pairs(self):
        a, b, d, _ = sorted(FIXTURES.glob("husary-112*.mp3"))
        for verses in ([112001, 112001], [112001, 112003], [112001, 113001], [0, 112002]):
            self.assertEqual(self.decode([a, b], verses=verses)[0], [None, None])
        for following in (a, d, FIXTURES/"shaatree-112002.mp3", FIXTURES/"alafasy-112002.mp3"):
            self.assertEqual(self.decode([a, following])[0], [None, None])
        self.assertEqual(self.decode([a, b, d], verses=[112001, 0, 112003])[0], [None]*3)
        self.assertEqual(self.decode([b], 112002, self.folder/"absent")[0], [None])
        broken = self.folder / "truncated.mp3"
        broken.write_bytes(b"".join(packets(b))[:-5])
        self.assertEqual(self.decode([a, broken, d])[0], [None]*3)

    @unittest.skipUnless(os.getenv("DOSSARY_86"), "optional 17 local EveryAyah files")
    def test_dossary_tariq(self):
        paths = [Path(os.environ["DOSSARY_86"]) / f"086{i:03}.mp3" for i in range(1, 18)]
        frames = [packets(path) for path in paths]
        self.assertEqual(frames[0][-10:], frames[1][:10])
        raw = b"".join(packet for i, clip in enumerate(frames)
                       for packet in clip[10 if i == 1 else 0:])
        self.assertEqual(hashlib.sha256(raw).hexdigest(),
                         "498b11c7dc7f5e9a3b8c6fab8405c881684bbbb8d1598a3572cd9a5c8f079e64")
        reference = self.folder / "086.mp3"
        reference.write_bytes(raw)
        pcm = self.decode([reference], 86001)[0][0]
        actual, overlaps = self.decode(paths, 86001)
        self.assertEqual(overlaps, [0, 11520] + [0]*15)
        self.assertEqual(len(pcm), 3088512*4)
        self.assertTrue(pcm == b"".join(actual))
        cold = self.decode([paths[1]], 86002, paths[0])[0][0]
        start = len(actual[0]) - 11520*4
        self.assertTrue(cold == pcm[start:start+len(cold)])


if __name__ == "__main__":
    unittest.main()
