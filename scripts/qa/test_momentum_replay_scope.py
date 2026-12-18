#!/usr/bin/env python3
"""Read-only audit admits only the exact engine-scoped Xưởng replay name."""
from pathlib import Path
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from rewind_profile_audit import _scope, Scope


class MomentumReplayScope(unittest.TestCase):
    def test_only_exact_export_paths(self):
        prefix = "xuong-quan-tinh/room-705/layout-1234567890abcdef"
        tape = "replays/room-705-0-fedcba9876543210-01.rewind"
        self.assertEqual(
            _scope(f"{prefix}/{tape}"),
            Scope("replays", "replay", "m:705:0:fedcba9876543210:1234567890abcdef:-"),
        )
        for bad in (
            f"{prefix}/{tape.replace('705', '704')}",
            f"{prefix}/{tape.replace('705-0', '705-1')}",
            f"{prefix}/{tape.replace('replays/', 'archive/')}",
            f"{prefix}/{tape}.bak",
            f"{prefix}/record-v3-0.bin",
            f"{prefix.replace('705', '706')}/{tape}",
            f"{prefix.replace('xuong-quan-tinh', 'dau-vong')}/{tape}",
            "xuong-quan-tinh/progress-v1-1234567890abcdef",
        ):
            self.assertIsNone(_scope(bad), bad)


if __name__ == "__main__":
    unittest.main()
