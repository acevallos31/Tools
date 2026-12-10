#!/usr/bin/env python3
"""Read-only verification of two bounded lease creation/expiry cycles."""
import json
import subprocess
import time
from pathlib import Path
from lab_sync import Router

cfg=json.loads(Path("/run/lab-config.json").read_text())
router=Router(cfg["router"],cfg.get("user","m365-lab"),Path("/run/lab-password").read_text().strip(),"/run/lab-ca.crt")
if router.identity()!="CHR-LAB":
    raise SystemExit("Expected isolated CHR-LAB")
expected={"192.0.2.10","192.0.2.11"}
def sample():
    rows=router.list()
    lease=[r for r in rows if r.get("list")=="M365_NATIVE_LEASE_TEST"]
    native=[r for r in rows if r.get("list")=="M365_NATIVE_TEST_ALIAS"]
    cache=[r for r in router.request("GET","/ip/dns/cache/all") if r.get("name","").rstrip(".") in {"alias.m365-lab.test","target.m365-lab.test"}]
    return lease,native,cache

def query():
    result=subprocess.run(["dig","@192.168.250.1","alias.m365-lab.test","A","+time=5","+tries=1","+short"],capture_output=True,text=True,check=True)
    print(result.stdout.strip(),flush=True)
    if not expected.issubset(set(result.stdout.splitlines())):
        raise RuntimeError("Unexpected DNS response")

for cycle in (1,2):
    lease,native,cache=sample()
    if lease or cache:
        raise SystemExit("INCONCLUSIVE: fixture cache or lease not empty at baseline")
    print(f"===== CYCLE {cycle} =====",flush=True)
    query()
    query()
    start=time.monotonic()
    positive=False
    for offset in (2,4,6,8,12,20,30,40):
        time.sleep(max(0,start+offset-time.monotonic()))
        lease,native,cache=sample()
        print(json.dumps({"cycle":cycle,"elapsed":offset,"native":len(native),"bounded":len(lease),"cache":len(cache),"leases":[{"ip":r["address"],"timeout":r.get("timeout")} for r in lease]}),flush=True)
        if {r["address"].removesuffix("/32") for r in lease}==expected and len(lease)==2:
            positive=True
        if offset>=12 and lease:
            raise SystemExit("FAIL: bounded lease survives the CNAME TTL")
    if not positive or lease or cache:
        raise SystemExit("FAIL: lease creation or clean expiry not established")
    print(f"PASS CYCLE {cycle}",flush=True)
print("PASS: two independent bounded lease cycles",flush=True)
