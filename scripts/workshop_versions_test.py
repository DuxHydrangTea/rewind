"""Fast parser/path regressions; actual archived runs are checked separately."""
import json
from pathlib import Path
import tempfile
import unittest

from rewind_profile_fs import Refusal
from workshop_versions_format import classify, read_selected, Malformed


class WorkshopFormatTest(unittest.TestCase):
    def room(self, **change):
        return json.dumps(dict(version=5, cells=[0]*220, devices=[0]*220,
                               spawn=162, exit=177, checkpoint=170,
                               switch_cell=-1, gate_cell=-1, **change)).encode()

    def test_room_label_is_not_proof(self):
        result = classify(self.room(inputs=[2]))
        self.assertEqual(result.format, "ROOM_V5")
        self.assertTrue(result.has_receipt)
        self.assertEqual(result.requires, ("ROOM_V5",))

    def test_duplicate_and_depth(self):
        with self.assertRaises(Malformed):
            classify(self.room().replace(b'"version": 5', b'"version": 5, "version": 9'))
        with self.assertRaises(Malformed):
            classify(b'{"version":5,"x":' + b'['*9 + b'8' + b']'*9 + b'}')

    def test_future_wire_is_unknown_not_known_unsupported(self):
        future = classify(self.room().replace(b'"version": 5', b'"version": 91'))
        self.assertEqual(future.format, "ROOM_V91")
        self.assertFalse(future.known)

    def test_input_never_follows_symlink_components_or_reads_shelf(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            real = root/"real"
            real.mkdir()
            selected = real/"room.json"
            selected.write_bytes(self.room())
            (root/"alias").symlink_to(real, target_is_directory=True)
            (root/"linked.json").symlink_to(selected)
            self.assertEqual(read_selected(str(selected)), self.room())
            for path in (root/"linked.json", root/"alias"/"room.json", real):
                with self.subTest(path=path), self.assertRaises((OSError, Refusal)):
                    read_selected(str(path))

    def test_truncated_and_false_pack_magic(self):
        for bad in (b"RPK1", b"RPK2"+b"\0"*100, b"RPX1"+b"\0"*100):
            with self.subTest(data=bad), self.assertRaises(Malformed):
                classify(bad)

    def test_exact_pin_changes_known_matrix_to_unknown(self):
        from workshop_versions import capabilities
        genuine = capabilities("rewind-lan-16")
        self.assertEqual(genuine["formats"]["ROOM_V9"], "SUPPORTED")
        self.assertEqual(genuine["formats"]["ROOM_V9_MIX"], "UNSUPPORTED")
        self.assertEqual(capabilities("rewind-lan-4")["formats"]["ROOM_V5"], "UNKNOWN")
        replaced = capabilities("rewind-lan-16", "0"*64)
        self.assertEqual(set(replaced["formats"].values()), {"UNKNOWN"})


if __name__ == "__main__":
    unittest.main()
