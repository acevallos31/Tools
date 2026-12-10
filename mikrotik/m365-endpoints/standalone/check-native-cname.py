#!/usr/bin/env python3
"""Isolate single-query versus repeated-CNAME expiry; no REST writes or cache flush."""
import json
import subprocess
import time
from pathlib import Path
from lab_sync import Router

cfg=json.loads(Path("/run/lab-config.json").read_text())
router=Router(cfg["router"],cfg.get("user","m365-lab"),Path("/run/lab-password").read_text().strip(),"/run/lab-ca.crt")
if router.identity()!="CHR-LAB":
    raise SystemExit("Expected isolated CHR-LAB")
NAME="M365_NATIVE_TEST_ALIAS"
HOST="alias.m365-lab.test"
EXPECTED={"192.0.2.10","192.0.2.11"}

def sample():
    cache=router.request("GET","/ip/dns/cache/all")
    cache=[r for r in cache if r.get("name","").rstrip(".") in {HOST,"target.m365-lab.test"}]
    rows=[r for r in router.list() if r.get("list")==NAME]
    return cache,rows

def show(label):
    cache,rows=sample()
    print(json.dumps({"sample":label,"cache":[{"name":r.get("name"),"type":r.get("type"),"ttl":r.get("ttl")} for r in cache],
                      "entries":[{"id":r.get(".id"),"address":r.get("address"),"created":r.get("creation-time")} for r in rows]}),flush=True)
    return cache,rows

def query():
    out=subprocess.run(["dig","@192.168.250.1",HOST,"A","+time=12","+tries=1","+short"],capture_output=True,text=True,check=True)
    print(out.stdout.strip(),flush=True)
    if set(out.stdout.splitlines()) & EXPECTED != EXPECTED:
        raise RuntimeError("Unexpected DNS answer")

def run_case(repeat):
    label="REPEATED_CNAME" if repeat else "SINGLE_CNAME"
    print("===== "+label+" =====",flush=True)
    cache,rows=show("baseline")
    if cache or rows:
        print("INCONCLUSIVE: baseline not empty; no additional query sent",flush=True)
        return False
    query()
    if repeat:
        time.sleep(1)
        query()
    start=time.monotonic()
    _,rows=show("0s")
    learned={r["address"].removesuffix("/32") for r in rows}==EXPECTED and len(rows)==2
    for offset in (15,25,40,60,90):
        time.sleep(max(0,start+offset-time.monotonic()))
        cache,rows=show(f"{offset}s")
        if not cache and not rows:
            print("PASS" if learned else "FAIL: initial learning",flush=True)
            return learned
    print("FAIL: cache or address-list still present at 90s",flush=True)
    return False

results=[]
for repeat in (False,True):
    results.append(run_case(repeat))
    if not results[-1]:
        break
print("RESULT:", "PASS" if results==[True,True] else "INVESTIGATE",flush=True)
raise SystemExit(int(results!=[True,True]))
