import unittest
from lab_sync import build_plan, reconcile, rollback, Router

V="2026113000"
S="CHR"
ROWS=[
    dict(id=1,serviceArea="Exchange",required=True,category="Optimize",tcpPorts="80,443",ips=["52.96.0.0/14"],urls=["outlook.cloud.microsoft"]),
    dict(id=69,serviceArea="Common",required=True,category="Default",tcpPorts="443",urls=["*.aria.microsoft.com"]),
    dict(id=193,serviceArea="Common",required=True,category="Default",tcpPorts="443",urls=["*.static.microsoft"]),
    dict(id=4,serviceArea="Common",required=False,category="Default",tcpPorts="443",urls=["*.example.org"]),
]
class FakeRouter:
    def __init__(self,fail=False):
        self.rows=[{".id":"*1","list":"APP_MICROSOFT365","address":"8.8.8.8","comment":"Manual"}]
        self.fail=fail
        self.counter=1
    def list(self):
        return self.rows.copy()
    def add(self,payload):
        if self.fail and self.counter>=2:
            raise RuntimeError("Simulated failure")
        self.counter+=1
        row=dict(payload,**{".id":f"*{self.counter:X}"})
        self.rows.append(row)
        return row
    def delete(self,ident):
        self.rows=[row for row in self.rows if row[".id"]!=ident]

class LabTests(unittest.TestCase):
    def make(self):
        return build_plan(ROWS,V,S,["res.public.onecdn.static.microsoft"],["192.0.2.1","192.0.2.2"],query=lambda h,r:{"23.210.73.78":10} if r.endswith("1") else {"23.204.115.213":20},clock=lambda:100)
    def test_plan(self):
        plan,errors=self.make()
        self.assertFalse(errors)
        self.assertEqual(len(plan),4)
        dns=[x for x in plan if "expires_at" in x]
        self.assertEqual({x["expires_at"] for x in dns},{110,120})
        self.assertTrue(all(x["list"].endswith("COMMON_TCP443_DNS") for x in dns))
    def test_repeat_and_rollback(self):
        router=FakeRouter()
        plan,_=self.make()
        self.assertEqual(reconcile(router,plan,V,S,lambda:101)["added"],4)
        self.assertEqual(reconcile(router,plan,V,S,lambda:102)["added"],0)
        self.assertEqual(rollback(router,V,S),4)
        self.assertEqual(len(router.rows),1)
    def test_expiry(self):
        router=FakeRouter()
        plan,_=self.make()
        result=reconcile(router,plan,V,S,lambda:121)
        self.assertEqual(result["expired"],2)
        self.assertEqual(result["added"],2)
    def test_failure_compensation(self):
        router=FakeRouter(fail=True)
        plan,_=self.make()
        with self.assertRaises(RuntimeError):
            reconcile(router,plan,V,S,lambda:101)
        self.assertEqual(len(router.rows),1)
    def test_collision(self):
        router=FakeRouter()
        plan,_=self.make()
        router.rows.append(dict(plan[0],comment="Manual",**{".id":"*2"}))
        with self.assertRaises(ValueError):
            reconcile(router,plan,V,S,lambda:101)
        self.assertEqual(len(router.rows),2)
    def test_unapproved(self):
        with self.assertRaises(ValueError):
            build_plan(ROWS,V,S,["evil.example.org"])
    def test_dns_failure(self):
        def bad(*a):
            raise ValueError("NXDOMAIN")
        plan,errors=build_plan(ROWS,V,S,["browser.pipe.aria.microsoft.com"],query=bad)
        self.assertEqual(len(plan),2)
        self.assertEqual(len(errors),1)
    def test_http_rejected(self):
        with self.assertRaises(ValueError):
            Router("http://example.org","u","p")

if __name__=="__main__":
    unittest.main()
