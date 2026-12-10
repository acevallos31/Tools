#!/usr/bin/env python3
"""Run inside the existing managed lab container via python - on stdin.
Read-only REST verification; DNS queries intentionally exercise native learning.
"""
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
failed=0
names=[]
for host,suffix in (("exact.m365-lab.test","EXACT"),("alias.m365-lab.test","ALIAS"),("child.suffix.m365-lab.test","SUFFIX")):
    name="M365_NATIVE_TEST_"+suffix
    names.append(name)
    for attempt in ("first","repeat"):
        print(f"===== {host} {attempt} =====",flush=True)
        result=subprocess.run(["dig","@192.168.250.1",host,"A","+time=12","+tries=1","+short"],capture_output=True,text=True)
        print(result.stdout,end="",flush=True)
        answers=set(result.stdout.splitlines()) & expected
        rows=[r for r in router.list() if r.get("list")==name]
        learned={r["address"].removesuffix("/32") for r in rows}
        print(json.dumps(rows),flush=True)
        ok=result.returncode==0 and answers==expected and learned==expected and all(r.get("dynamic") in (True,"true","yes") for r in rows)
        print("PASS" if ok else "FAIL",flush=True)
        failed+=not ok
print("===== EXPIRATION (no additional fixture queries) =====",flush=True)
time.sleep(25)
rows=router.list()
remaining=[r for r in rows if r.get("list") in names]
print("Remaining native entries:",len(remaining))
print("Managed API entries:",sum(r.get("comment")=="M365TOOLS:CHR:2026113000:API" for r in rows))
if remaining:
    print(json.dumps(remaining))
    failed+=1
print("Result:", "PASS" if not failed else f"FAIL ({failed} checks)")
raise SystemExit(int(bool(failed)))
