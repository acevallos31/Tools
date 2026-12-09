import unittest
from generator import classify

class TestClassification(unittest.TestCase):
    def test_scope(self):
        rows = [
            dict(id=1,serviceArea="Exchange",required=True,category="Optimize",tcpPorts="443",ips=["52.96.0.0/14"],urls=["*.outlook.com"]),
            dict(id=2,serviceArea="Common",required=False,category="Default",tcpPorts="80",ips=["13.107.6.171/32"]),
            dict(id=3,serviceArea="Common",required=True,category="Allow",tcpPorts="25",ips=["40.92.0.0/15"]),
        ]
        script, review = classify(rows,"2026113000",{"Exchange"})
        self.assertIn("52.96.0.0/14",script)
        self.assertNotIn("TCP80",script)
        self.assertNotIn("40.92.0.0/15",script)
        self.assertNotIn("*.outlook.com",script)
        self.assertEqual(len(review),3)
    def test_empty(self):
        with self.assertRaises(ValueError):
            classify([],"2026113000",{"Exchange"})
    def test_private(self):
        with self.assertRaises(ValueError):
            classify([dict(id=1,serviceArea="Exchange",required=True,category="Allow",tcpPorts="443",ips=["10.0.0.0/8"])],"2026113000",{"Exchange"})

if __name__ == "__main__":
    unittest.main()
