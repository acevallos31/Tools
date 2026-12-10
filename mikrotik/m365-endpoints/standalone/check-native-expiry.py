#!/usr/bin/env python3
"""Read-only DNS cache/lease timing diagnostics for the isolated native lab."""
import json
import subprocess
import time
from pathlib import Path
from lab_sync import Router

cfg=json.loads(Path("/run/lab-config.json").read_text())
router=Router(cfg["router"],cfg.get("user","m365-lab"),Path("/run/lab-password").read_text().strip(),"/run/lab-ca.crt")
if router.identity()!="CHR-LAB":
    raise SystemExit("Expected CHR-LAB")
names={"M365_NATIVE_TEST_EXACT","M365_NATIVE_TEST_ALIAS","M365_NATIVE_TEST_SUFFIX"}
def sample(label):
    print("\n===== "+label+" =====",flush=True)
    try:
        cache=router.request("GET","/ip/dns/cache/all")
        relevant=[{k:r.get(k) for k in ("name","type","data","ttl","static")} for r in cache if "m365-lab.test" in str(r.get("name",""))]
        print("Cache:",json.dumps(relevant),flush=True)
    except Exception as exc:
        print("Cache read failed:",str(exc),flush=True)
    rows=[r for r in router.list() if r.get("list") in names]
    print("Native entries:",len(rows),flush=True)
    print(json.dumps(rows),flush=True)
    return len(rows)

sample("BEFORE ANY QUERY")
for host in ("exact.m365-lab.test","alias.m365-lab.test","child.suffix.m365-lab.test"):
    print("\n===== QUERY "+host+" =====",flush=True)
    subprocess.run(["dig","@192.168.250.1",host,"A","+time=12","+tries=1","+noall","+comments","+answer"],check=True)
start=time.monotonic()
for offset in (0,5,15,25,40,60):
    time.sleep(max(0,start+offset-time.monotonic()))
    remaining=sample(f"T+{offset}s (no further DNS queries)")
print("Expiration by 60 seconds:", "PASS" if remaining==0 else "FAIL",flush=True)
