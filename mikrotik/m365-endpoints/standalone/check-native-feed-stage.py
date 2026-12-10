#!/usr/bin/env python3
"""Compare exact native staged entries to the reviewed managed snapshot."""
import ipaddress
import json
from pathlib import Path
from generator import ports
from lab_sync import Router

version="2026113000"
cfg=json.loads(Path("/run/lab-config.json").read_text())
router=Router(cfg["router"],cfg.get("user","m365-lab"),Path("/run/lab-password").read_text().strip(),"/run/lab-ca.crt")
if router.identity()!="CHR-LAB":
    raise SystemExit("Expected isolated CHR-LAB")
prefix=f"M365_NATIVE_STAGE_{version}_"
tag=f"M365-NATIVE-STAGE:{version}"
expected=set()
for row in json.loads(Path(f"/state/Exchange/{version}/review.json").read_text()):
    if row["required"] and row["serviceArea"] in {"Exchange","Common"}:
        for port in (80,443):
            if port in ports(row.get("tcpPorts")):
                for value in row.get("ips",[]):
                    net=ipaddress.ip_network(value)
                    if net.version==4:
                        expected.add((prefix+row["serviceArea"]+f"_TCP{port}",str(net)))
rows=router.list()
actual=[r for r in rows if r.get("list","").startswith(prefix)]
pairs={(r["list"],str(ipaddress.ip_network(r["address"]))) for r in actual}
valid=all(r.get("comment")==tag and r.get("dynamic") in (False,"false") and r.get("disabled") in (False,"false") for r in actual)
managed=sum(r.get("comment")==f"M365TOOLS:CHR:{version}:API" for r in rows)
print("Expected:",len(expected),"Actual:",len(actual),"Unique:",len(pairs),"Managed API:",managed)
print("Missing:",sorted(expected-pairs))
print("Unexpected:",sorted(pairs-expected))
ok=len(actual)==len(expected)==45 and pairs==expected and valid and managed==45
print("PASS" if ok else "FAIL")
raise SystemExit(int(not ok))
