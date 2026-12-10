import unittest
from lab_sync import reconcile, timeout_seconds
from test_lab_sync import FakeRouter, V, S, ROWS
from worker import cycle

class RenewRouter(FakeRouter):
    def refresh(self, ident, timeout):
        for row in self.rows:
            if row[".id"]==ident:
                row["timeout"]=timeout
                return row
        raise ValueError("Missing entry")

class WorkerTests(unittest.TestCase):
    def test_duration(self):
        self.assertEqual(timeout_seconds("1m30s"),90)
        self.assertEqual(timeout_seconds("4s"),4)
        with self.assertRaises(ValueError):
            timeout_seconds("none")
    def test_renew(self):
        router=RenewRouter()
        item={"list":f"M365_LAB_{S}_{V}_COMMON_TCP443_DNS","address":"23.210.73.78","comment":f"M365TOOLS:{S}:{V}:DNS","expires_at":120}
        reconcile(router,[item],V,S,lambda:100)
        router.rows[-1]["timeout"]="3s"
        result=reconcile(router,[item],V,S,lambda:105,renew=True)
        self.assertEqual(result["refreshed"],1)
        self.assertEqual(router.rows[-1]["timeout"],"14s")
        self.assertEqual(len(router.rows),2)
    def test_no_renew_without_fresh_ttl(self):
        router=RenewRouter()
        item={"list":f"M365_LAB_{S}_{V}_COMMON_TCP443_DNS","address":"23.210.73.78","comment":f"M365TOOLS:{S}:{V}:DNS","expires_at":120}
        reconcile(router,[item],V,S,lambda:100)
        self.assertEqual(reconcile(router,[item],V,S,lambda:119,renew=True)["expired"],1)
    def test_dns_error_no_write(self):
        router=FakeRouter()
        result=cycle(ROWS,V,S,[],[],router,planner=lambda *a:([],[{"error":"NXDOMAIN"}]))
        self.assertEqual(result["status"],"dns_error_no_write")
        self.assertEqual(len(router.rows),1)
    def test_preview(self):
        result=cycle(ROWS,V,S,[],[],planner=lambda *a:([{}],[]))
        self.assertEqual(result["status"],"preview")

if __name__=="__main__":
    unittest.main()
