#!/usr/bin/env python3
"""Generate review-only, versioned RouterOS staging lists from Microsoft 365."""
import argparse
import os
import tempfile
import ipaddress
import json
import re
import uuid
from pathlib import Path
from urllib.request import urlopen
from urllib.parse import urlencode

BASE = "https://endpoints.office.com"
AREAS = {"Exchange", "Common", "SharePoint", "Skype"}

def fetch(method, client, areas=None):
    args = {"ClientRequestId": client}
    if areas:
        args["ServiceAreas"] = ",".join(sorted(areas))
    with urlopen(f"{BASE}/{method}/worldwide?{urlencode(args)}", timeout=30) as response:
        raw = response.read(2_000_001)
    if len(raw) > 2_000_000:
        raise ValueError("Response too large")
    return json.loads(raw)

def ports(value):
    result = set()
    for part in (value or "").split(","):
        if not part.strip():
            continue
        ends = part.strip().split("-")
        if len(ends) not in (1, 2):
            raise ValueError("Invalid port range")
        lo, hi = int(ends[0]), int(ends[-1])
        if not 1 <= lo <= hi <= 65535:
            raise ValueError("Invalid port range")
        result.update(range(lo, hi + 1))
    return result

def classify(records, version, areas):
    if not isinstance(records, list) or not records:
        raise ValueError("Empty or invalid endpoint response")
    if not re.fullmatch(r"[0-9]{10}", version):
        raise ValueError("Invalid version")
    groups = {}
    review = []
    seen = set()
    for row in records:
        rid, area = row["id"], row["serviceArea"]
        if type(rid) is not int or rid in seen or area not in AREAS:
            raise ValueError("Invalid or duplicate endpoint")
        seen.add(rid)
        if area not in areas | {"Common"}:
            raise ValueError("Unexpected service area")
        if type(row["required"]) is not bool or row["category"] not in {"Optimize","Allow","Default"}:
            raise ValueError("Invalid metadata")
        tcp, udp = ports(row.get("tcpPorts")), ports(row.get("udpPorts"))
        # Preserve every source record for review, even excluded services/ports.
        review.append(row)
        if not row["required"]:
            continue
        for protocol, selected in (("TCP80", 80 in tcp), ("TCP443", 443 in tcp)):
            if not selected:
                continue
            name = f"M365_STAGE_{version}_{area.upper()}_{protocol}"
            entries = groups.setdefault(name, set())
            for value in row.get("ips", []):
                net = ipaddress.ip_network(value, strict=True)
                if net.version == 4:
                    if not net.is_global or net.prefixlen < 8 or not net[-1].is_global or net.is_multicast or net.is_reserved:
                        raise ValueError(f"Unsafe network: {net}")
                    entries.add(str(net))
            # Exact FQDN and wildcard values are report-only; DNS differs by client.
    if not any(groups.values()):
        raise ValueError("No usable IPv4 endpoints")
    lines = ["# Review-only staging lists. No firewall rules or removals."]
    for name, entries in sorted(groups.items()):
        for net in sorted(entries):
            address = str(ipaddress.ip_network(net).network_address) if net.endswith("/32") else net
            lines.append(f':if ([:len [/ip firewall address-list find where list="{name}" and address="{address}"]] = 0) do={{ /ip firewall address-list add list="{name}" address="{address}" comment="M365 API {version}" }}')
    return "\n".join(lines) + "\n", review

def version_of(meta):
    if isinstance(meta, list):
        meta = next(x for x in meta if x["instance"].lower() == "worldwide")
    version = str(meta["latest"])
    if meta["instance"].lower() != "worldwide" or not re.fullmatch(r"[0-9]{10}", version):
        raise ValueError("Unexpected API version response")
    return version

def atomic_write(path, content):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as tmp:
        tmp.write(content)
        tmp.flush()
        os.fsync(tmp.fileno())
    os.replace(tmp.name, path)

def run(state, areas):
    state.mkdir(parents=True, exist_ok=True)
    idfile = state / "client-id"
    if not idfile.exists():
        idfile.write_text(str(uuid.uuid4()), encoding="ascii")
    client = str(uuid.UUID(idfile.read_text().strip()))
    version = version_of(fetch("version", client))
    # Cache separately for each service-area selection.
    dest = state / ("-".join(sorted(areas))) / version
    if all((dest / name).is_file() for name in ("COMPLETE", "stage.rsc", "review.json")):
        print(f"Unchanged: {dest}")
        return
    records = fetch("endpoints", client, areas)
    if version_of(fetch("version", client)) != version:
        raise ValueError("Version changed during download; retry next run")
    script, review = classify(records, version, areas)
    dest.mkdir(parents=True, exist_ok=True)
    atomic_write(dest / "stage.rsc", script)
    atomic_write(dest / "review.json", json.dumps(review, indent=2))
    atomic_write(dest / "COMPLETE", version)
    print(f"Generated {dest}; review before importing")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state", type=Path, default=Path("m365-state"))
    parser.add_argument("--areas", nargs="+", choices=sorted(AREAS), default=["Exchange"])
    args = parser.parse_args()
    run(args.state, set(args.areas))
