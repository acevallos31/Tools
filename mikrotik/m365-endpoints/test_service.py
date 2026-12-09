import json
import tempfile
import unittest
from pathlib import Path
from service import arguments, healthy

class ServiceTests(unittest.TestCase):
    def test_preview_default(self):
        args=arguments({"version":"2026113000","hosts":["outlook.cloud.microsoft"]})
        self.assertNotIn("--apply",args)
    def test_apply_explicit(self):
        args=arguments({"version":"2026113000","hosts":["outlook.cloud.microsoft"],"apply":True,"router":"https://chr.lab.example","identity":"CHR-LAB"})
        self.assertIn("--apply",args)
        self.assertIn("/run/lab-password",args)
    def test_reject_unknown_fields(self):
        with self.assertRaises(ValueError):
            arguments({"version":"2026113000","hosts":["x"],"password":"secret"})
    def test_health(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"health"
            self.assertFalse(healthy(p,100))
            for status,ts,expected in [("synced",95,True),("preview",95,True),("cycle_failed",95,False),("synced",30,False),("synced",101,False)]:
                p.write_text(json.dumps({"status":status,"timestamp":ts}))
                self.assertEqual(healthy(p,100),expected)
