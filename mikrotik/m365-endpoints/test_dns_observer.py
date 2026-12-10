import unittest
from types import SimpleNamespace
from dns_observer import approved, observe, parse_answer

class DNSObserverTests(unittest.TestCase):
    def test_wildcard(self):
        records = [{"id":193,"required":True,"urls":["*.static.microsoft"]}]
        self.assertEqual(approved("res.public.onecdn.static.microsoft",records),[193])
        self.assertEqual(approved("static.microsoft.evil.example",records),[])
        self.assertEqual(approved("static.microsoft",records),[])
    def test_multiple_answers(self):
        self.assertEqual(parse_answer("a.example. 10 IN A 23.210.73.78\na.example. 5 IN A 23.210.73.78\na.example. 20 IN A 10.0.0.1"),{"23.210.73.78":5})
    def test_chain(self):
        def query(*args, **kwargs):
            return SimpleNamespace(stdout=";; status: NOERROR\na.example. 6 IN CNAME b.example.\nb.example. 30 IN A 23.210.73.78\nx.example. 30 IN A 8.8.8.8")
        self.assertEqual(observe("a.example",None,query),{"23.210.73.78":6})
    def test_failure(self):
        with self.assertRaises(ValueError):
            observe("a.example",None,lambda *a,**k:SimpleNamespace(stdout=";; status: NXDOMAIN"))

if __name__ == "__main__":
    unittest.main()
