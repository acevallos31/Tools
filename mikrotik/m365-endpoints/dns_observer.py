"""Provider-independent DNS observations; never changes router configuration."""
import argparse
import fnmatch
import ipaddress
import json
import re
import subprocess
import time
from pathlib import Path

HOST = re.compile(r"(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")

def approved(name, records):
    name = name.lower().rstrip(".")
    if not HOST.fullmatch(name):
        raise ValueError("Invalid hostname")
    return sorted({row["id"] for row in records if row.get("required") is True
                   and any(fnmatch.fnmatchcase(name, pattern.lower().rstrip("."))
                           for pattern in row.get("urls", []))})

def parse_answer(output):
    result = {}
    for line in output.splitlines():
        fields = line.split()
        if len(fields) != 5 or fields[2:4] != ["IN", "A"]:
            continue
        addr = ipaddress.IPv4Address(fields[4])
        ttl = int(fields[1])
        if ttl < 0 or not addr.is_global or addr.is_multicast or addr.is_reserved:
            continue
        result[str(addr)] = min(ttl, result.get(str(addr), ttl))
    return result

def observe(name, resolver, query=subprocess.run):
    args = ["dig", "+time=3", "+tries=1", "+noall", "+comments", "+answer"]
    if resolver:
        args.append("@" + str(ipaddress.ip_address(resolver)))
    args.extend([name + ".", "A"])
    response = query(args, capture_output=True, text=True, timeout=10, check=True)
    if not re.search(r"status: NOERROR\b", response.stdout):
        raise ValueError("DNS response not NOERROR")
    # Limit A records to the requested hostname or its CNAME chain.
    aliases = {name.lower().rstrip(".")}
    rows = [line.split() for line in response.stdout.splitlines()]
    for _ in range(16):
        before = len(aliases)
        for row in rows:
            if len(row) == 5 and row[2:4] == ["IN", "CNAME"] and row[0].lower().rstrip(".") in aliases:
                aliases.add(row[4].lower().rstrip("."))
        if len(aliases) == before:
            break
    accepted = [" ".join(row) for row in rows if len(row) == 5 and row[0].lower().rstrip(".") in aliases]
    answers = parse_answer("\n".join(accepted))
    # Conservative minimum TTL across the observed CNAME chain.
    chain_ttls = [int(row[1]) for row in rows if len(row) == 5 and row[2:4] == ["IN", "CNAME"] and row[0].lower().rstrip(".") in aliases]
    if chain_ttls:
        answers = {ip: min(ttl, *chain_ttls) for ip, ttl in answers.items()}
    return answers

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review", type=Path, required=True)
    parser.add_argument("--host", action="append", required=True)
    parser.add_argument("--resolver", action="append", default=[])
    args = parser.parse_args()
    records = json.loads(args.review.read_text())
    if len(args.host) > 100 or len(args.resolver) > 8:
        parser.error("Limit: 100 hosts and 8 resolvers per run")
    report = []
    for host in sorted(set(args.host)):
        host = host.lower().rstrip(".")
        ids = approved(host, records)
        if not ids:
            parser.error(f"Not matched by required API URLs: {host}")
        for resolver in args.resolver or [None]:
            try:
                answers = observe(host, resolver)
                now = int(time.time())
                report.append(dict(host=host, resolver=resolver, endpoint_ids=ids,
                                   observed_at=now, answers=[dict(ip=ip,ttl=ttl,expires_at=now+ttl)
                                   for ip,ttl in sorted(answers.items())]))
            except (ValueError, subprocess.SubprocessError, OSError) as exc:
                report.append(dict(host=host,resolver=resolver,error=str(exc)))
    print(json.dumps(report, indent=2))
    return 1 if any("error" in row or not row.get("answers") for row in report) else 0

if __name__ == "__main__":
    raise SystemExit(main())
