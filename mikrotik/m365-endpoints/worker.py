#!/usr/bin/env python3
"""Continuous, preview-first lab worker. Explicitly pin the reviewed API version."""
import argparse
import fcntl
import json
import signal
import time
from pathlib import Path
from generator import AREAS, run, atomic_write
from lab_sync import Router, build_plan, reconcile, namespace

def cycle(records, version, scope, hosts, resolvers, router=None, planner=build_plan):
    entries, errors = planner(records, version, scope, hosts, resolvers)
    result = {"version":version,"entries":len(entries),"dns_errors":errors,
              "timestamp":int(time.time()),"mode":"preview" if router is None else "lab"}
    if errors:
        result["status"] = "dns_error_no_write"
    elif router is None:
        result["status"] = "preview"
    else:
        result.update(reconcile(router,entries,version,scope,renew=True))
        result["status"] = "synced"
    return result

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--state",type=Path,default=Path("/state"))
    p.add_argument("--version",required=True,help="Explicitly reviewed API version")
    p.add_argument("--areas",nargs="+",choices=sorted(AREAS),default=["Exchange"])
    p.add_argument("--scope",default="CHR")
    p.add_argument("--host",action="append",required=True)
    p.add_argument("--resolver",action="append",default=[])
    p.add_argument("--interval",type=float,default=3)
    p.add_argument("--once",action="store_true")
    p.add_argument("--health-file",type=Path)
    p.add_argument("--apply",action="store_true")
    p.add_argument("--router")
    p.add_argument("--identity")
    p.add_argument("--user",default="m365-lab")
    p.add_argument("--ca")
    p.add_argument("--password-file",type=Path)
    a=p.parse_args()
    def report(result):
        result.setdefault("timestamp",int(time.time()))
        if a.health_file:
            atomic_write(a.health_file,json.dumps(result))
        print(json.dumps(result),flush=True)
    namespace(a.version,a.scope)
    if not 2<=a.interval<=300:
        p.error("Interval must be 2-300 seconds")
    areas=set(a.areas)
    path=a.state/("-".join(sorted(areas)))/a.version
    if (path/"COMPLETE").read_text().strip()!=a.version:
        p.error("Missing approved snapshot")
    records=json.loads((path/"review.json").read_text())
    if a.apply and not all((a.router,a.identity,a.password_file)):
        p.error("Apply requires explicit HTTPS lab router, identity and protected password file")
    router=None
    if a.apply:
        router=Router(a.router,a.user,a.password_file.read_text().strip(),a.ca)
        if router.identity()!=a.identity:
            raise ValueError("Router identity mismatch")
    stop=False
    def shutdown(*_):
        nonlocal stop
        stop=True
    signal.signal(signal.SIGTERM,shutdown)
    signal.signal(signal.SIGINT,shutdown)
    # One worker per state volume. Do not run standalone generator concurrently.
    with (a.state/"worker.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        next_api=0
        while not stop:
            start=time.monotonic()
            if start>=next_api:
                next_api=start+3600
                try:
                    run(a.state,areas)
                except Exception as exc:
                    report({"status":"api_check_failed","error":str(exc)})
                    if a.once:
                        return 1
                    # No writes on this failed cycle.
                    time.sleep(a.interval)
                    continue
            try:
                if router is not None and router.identity()!=a.identity:
                    raise ValueError("Router identity mismatch")
                result=cycle(records,a.version,a.scope,a.host,a.resolver,router)
                report(result)
                if a.once:
                    return int(result["status"]=="dns_error_no_write")
            except Exception as exc:
                report({"status":"cycle_failed","error":str(exc)})
                if a.once:
                    return 1
            # No catch-up bursts; the cycle may exceed the interval.
            time.sleep(max(0.5,a.interval-(time.monotonic()-start)))
    return 0

if __name__=="__main__":
    raise SystemExit(main())
