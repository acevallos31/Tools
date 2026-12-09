import importlib.util
import struct
import unittest
from pathlib import Path

spec=importlib.util.spec_from_file_location("fixture",Path(__file__).parent/"standalone"/"dns_fixture.py")
fixture=importlib.util.module_from_spec(spec)
spec.loader.exec_module(fixture)

def query(name,typ=1):
    return struct.pack("!6H",1,0x0100,1,0,0,0)+fixture.encode(name)+struct.pack("!HH",typ,1)

class NativeFixtureTests(unittest.TestCase):
    def test_multiple_a(self):
        result=fixture.reply(query("exact.m365-lab.test"))
        self.assertEqual(struct.unpack("!6H",result[:12])[3],2)
        self.assertTrue(result.endswith(bytes([192,0,2,11])))
    def test_cname(self):
        result=fixture.reply(query("alias.m365-lab.test"))
        self.assertEqual(struct.unpack("!6H",result[:12])[3],3)
    def test_nxdomain(self):
        result=fixture.reply(query("missing.m365-lab.test"))
        self.assertEqual(struct.unpack("!6H",result[:12])[1]&15,3)
    def test_aaaa_empty(self):
        result=fixture.reply(query("exact.m365-lab.test",28))
        self.assertEqual(struct.unpack("!6H",result[:12])[3],0)
    def test_malformed(self):
        self.assertIsNone(fixture.reply(b"bad"))
