"""LAN21 parser contract for orthogonal bounded operator and traversal lanes."""
from pathlib import Path
import struct
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from rewind_replay_verify import ReplayRefusal, fnv64, replay_header
from rewind_profile_audit import _scope as classify_path


def ferry_packet(words, mode=1, count=2):
    header = bytearray(104)
    struct.pack_into("<4sBBBBQfIQ", header, 0, b"RWF1", 1, mode, 1, 0, 1903, 0, len(words), 238)
    struct.pack_into("<QQQQIB", header, 40, 7, 8, 9, 1, 120, count)
    struct.pack_into("<Q", header, 32, fnv64(header[:32], header[40:], words))
    return bytes(header) + words


class FerryScope(unittest.TestCase):
    def test_disjoint_lanes_and_dock_count(self):
        duo = replay_header(ferry_packet(bytes((2, 0x42, 0x82))))
        self.assertEqual((duo.kind, duo.earliest, duo.room, duo.mode, duo.frames),
                         ("FERRY", 21, 801, 1, 3))
        self.assertEqual(replay_header(ferry_packet(bytes((0x20, 2, 0)), mode=0)).mode, 0)
        for words, mode in ((bytes((0xc0,)), 1), (bytes((0x42,)), 0), (bytes((0x83,)), 1)):
            with self.assertRaisesRegex(ReplayRefusal, "Invalid replay envelope") as ctx:
                replay_header(ferry_packet(words, mode=mode))
            self.assertEqual(ctx.exception.status, "MALFORMED")

    def test_only_exact_managed_names_include_this_scope(self):
        root = "ga-doi-ben/room-801/layout-0000000000001234/replays/"
        filename = "room-801-1-000000000000abcd-01.rewind"
        self.assertEqual(classify_path(root + filename).slot,
                         "f:801:1:000000000000abcd:0000000000001234:-")
        self.assertIsNone(classify_path(root + filename.replace("801", "802")))
        self.assertIsNone(classify_path(root + filename.replace("-1-", "-2-")))
        self.assertIsNone(classify_path(root + "career-progress.bin"))


if __name__ == "__main__":
    unittest.main()
