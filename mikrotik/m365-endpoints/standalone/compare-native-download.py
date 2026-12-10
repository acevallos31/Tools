#!/usr/bin/env python3
"""Compare downloaded RouterOS catalog against reviewed offline snapshot, no writes."""
import argparse
import json
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from generator import classify

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("reviewed",type=Path)
parser.add_argument("candidate",type=Path)
a=parser.parse_args()
def read(path):
    if path.stat().st_size>58000:
        raise ValueError("Snapshot too large")
    data=json.loads(path.read_text())
    stage,_=classify(data,"2026113000",{"Exchange"})
    return {row["id"]:row for row in data},stage
old,old_stage=read(a.reviewed)
new,new_stage=read(a.candidate)
missing=sorted(old.keys()-new.keys())
added=sorted(new.keys()-old.keys())
changed=sorted(i for i in old.keys() & new.keys() if old[i]!=new[i])
print("Reviewed records:",len(old),"Native download records:",len(new))
print("Missing IDs:",missing,"New IDs:",added,"Changed IDs:",changed)
print("IPv4/port staging equality:",old_stage==new_stage)
ok=not(missing or added or changed) and old_stage==new_stage
print("PASS: exact reviewed snapshot" if ok else "REVIEW REQUIRED: candidate differs; no activation")
raise SystemExit(int(not ok))
