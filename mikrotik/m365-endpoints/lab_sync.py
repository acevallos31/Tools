#!/usr/bin/env python3
"""Isolated RouterOS CHR lab staging. No firewall rules or production list edits."""
import argparse
import base64
import getpass
import ipaddress
import json
import re
import ssl
import time
import subprocess
from pathlib import Path
from urllib.parse import urlsplit, quote
from urllib.request import Request, build_opener, HTTPSHandler, HTTPRedirectHandler

from generator import AREAS, classify, ports
from dns_observer import approved, observe

PREFIX = "M365_LAB_"
MENU = "/ip/firewall/address-list"
MAX_ENTRIES = 2000

def public_net(value):
    net = ipaddress.ip_network(value, strict=True)
    if net.version != 4 or net.prefixlen < 8 or not net.is_global or not net[-1].is_global or net.is_multicast or net.is_reserved:
        raise ValueError(f"Unsafe IPv4 network: {value}")
    return str(net.network_address) if net.prefixlen == 32 else str(net)

def namespace(version, scope):
    if not re.fullmatch(r"[0-9]{10}", version) or not re.fullmatch(r"[A-Z0-9]{1,12}", scope):
        raise ValueError("Invalid version or lab scope")
    return PREFIX + scope + "_" + version + "_"

def build_plan(records, version, scope, hosts=(), resolvers=(), query=observe, clock=time.time):
    prefix = namespace(version, scope)
    areas = {row["serviceArea"] for row in records}
    classify(records, version, areas)
    result = {}
    errors = []
    def put(row, port, address, expires=None):
        kind = "API" if expires is None else "DNS"
        name = f"{prefix}{row['serviceArea'].upper()}_TCP{port}_{kind}"
        key = (name, address)
        item = {"list": name, "address": address, "comment": f"M365TOOLS:{scope}:{version}:{kind}"}
        if expires is not None:
            item["expires_at"] = max(expires, result.get(key, {}).get("expires_at", 0))
        result[key] = item
    for row in records:
        if row["required"]:
            for port in {80,443} & ports(row.get("tcpPorts")):
                for value in row.get("ips", []):
                    if ipaddress.ip_network(value).version == 4:
                        put(row, port, public_net(value))
    if len(hosts) > 100 or len(resolvers) > 8:
        raise ValueError("DNS query limits exceeded")
    for host in sorted(set(hosts)):
        host = host.lower().rstrip(".")
        ids = approved(host, records)
        if not ids:
            raise ValueError(f"Host not required by API: {host}")
        matches = [row for row in records if row["id"] in ids and {80,443} & ports(row.get("tcpPorts"))]
        if not matches:
            raise ValueError(f"No supported TCP ports for {host}")
        for resolver in resolvers or [None]:
            try:
                started = int(clock())
                answers = query(host, resolver)
                if not answers:
                    raise ValueError("No acceptable IPv4 answers")
                for addr, ttl in answers.items():
                    address = public_net(addr)
                    if ipaddress.ip_network(addr).prefixlen != 32 or type(ttl) is not int or ttl <= 0:
                        continue
                    for row in matches:
                        for port in {80,443} & ports(row.get("tcpPorts")):
                            put(row, port, address, started + ttl)
            except (ValueError, OSError, subprocess.SubprocessError) as exc:
                errors.append({"host":host,"resolver":resolver,"error":str(exc)})
    if not result or len(result) > MAX_ENTRIES:
        raise ValueError("Empty plan or entry limit exceeded")
    return list(result.values()), errors

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        raise ValueError("HTTP redirects forbidden")

class Router:
    def __init__(self, base, username, password, ca=None):
        url = urlsplit(base)
        if url.scheme != "https" or not url.hostname or url.username or url.password or url.path not in ("","/") or url.query or url.fragment:
            raise ValueError("Router must be an HTTPS origin")
        self.base = base.rstrip("/") + "/rest"
        self.auth = "Basic " + base64.b64encode(f"{username}:{password}".encode()).decode()
        self.opener = build_opener(HTTPSHandler(context=ssl.create_default_context(cafile=ca)), NoRedirect())
    def request(self, method, path, payload=None):
        data = None if payload is None else json.dumps(payload).encode()
        req = Request(self.base + path, data=data, method=method,
                      headers={"Authorization":self.auth,"Content-Type":"application/json"})
        with self.opener.open(req, timeout=15) as response:
            raw = response.read(8_000_001)
        if len(raw) > 8_000_000:
            raise ValueError("Router response too large")
        return json.loads(raw) if raw else None
    def identity(self):
        rows = self.request("GET","/system/identity")
        return rows[0]["name"] if isinstance(rows,list) else rows["name"]
    def list(self):
        return self.request("GET", MENU)
    def add(self, payload):
        return self.request("PUT", MENU, payload)
    def refresh(self, ident, timeout):
        if not re.fullmatch(r"\*[A-Fa-f0-9]+", ident):
            raise ValueError("Invalid RouterOS record ID")
        return self.request("PATCH", MENU+"/"+quote(ident,safe="*"), {"timeout":timeout})
    def delete(self, ident):
        if not re.fullmatch(r"\*[A-Fa-f0-9]+", ident):
            raise ValueError("Invalid RouterOS record ID")
        return self.request("DELETE", MENU+"/"+quote(ident,safe="*"))

def key(row):
    return (row["list"], public_net(row["address"]))

def timeout_seconds(value):
    value = str(value or "")
    match = re.fullmatch(r"(?:(\d+)w)?(?:(\d+)d)?(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?", value)
    if not match or not value:
        raise ValueError("Unexpected timeout format")
    return sum(int(x or 0)*unit for x,unit in zip(match.groups(),(604800,86400,3600,60,1)))

def reconcile(router, plan, version, scope, clock=time.time, renew=False):
    prefix = namespace(version, scope)
    existing = {}
    for row in router.list():
        if row["list"].startswith(prefix):
            if row.get("comment") not in {f"M365TOOLS:{scope}:{version}:API",f"M365TOOLS:{scope}:{version}:DNS"} or row.get("disabled") in (True,"true","yes"):
                raise ValueError("Unexpected entry in owned lab namespace")
            k = key(row)
            if k in existing:
                raise ValueError("Duplicate lab entries; review manually")
            existing[k] = row
    added, skipped, expired, refreshed = [], 0, 0, 0
    try:
        for item in sorted(plan, key=lambda x: "expires_at" not in x):
            k = key(item)
            if not k[0].startswith(prefix):
                raise ValueError("Entry outside lab namespace")
            payload = {n:item[n] for n in ("list","address","comment")}
            if "expires_at" in item:
                remaining = int(item["expires_at"] - clock()) - 1
                if remaining <= 0:
                    expired += 1
                    continue
                payload["timeout"] = f"{remaining}s"
            if k in existing:
                if renew and "expires_at" in item:
                    row = existing[k]
                    if row.get("comment") != payload["comment"]:
                        raise ValueError("DNS ownership mismatch")
                    previous = timeout_seconds(row.get("timeout"))
                    if remaining > previous + 1:
                        router.refresh(row[".id"], payload["timeout"])
                        refreshed += 1
                        continue
                skipped += 1
                continue
            response = router.add(payload)
            ident = response[".id"]
            added.append((ident,k,payload["comment"]))
            existing[k] = response
    except Exception:
        # Compensate only acknowledged creates, never delete older snapshots.
        # A lost PUT response may leave an unacknowledged entry; inspect manually.
        try:
            current = {row[".id"]:row for row in router.list()}
            for ident,k,comment in reversed(added):
                row = current.get(ident)
                if row and row.get("comment") == comment and key(row) == k:
                    router.delete(ident)
        except Exception as exc:
            print("Compensating cleanup incomplete:",exc)
        raise
    return {"added":len(added),"existing":skipped,"expired":expired,"refreshed":refreshed}

def rollback(router, version, scope):
    prefix = namespace(version, scope)
    removed = 0
    for row in router.list():
        if row["list"].startswith(prefix) and row.get("comment") in {f"M365TOOLS:{scope}:{version}:API",f"M365TOOLS:{scope}:{version}:DNS"}:
            router.delete(row[".id"])
            removed += 1
    return removed

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--review",type=Path)
    p.add_argument("--version",required=True)
    p.add_argument("--scope",default="CHR")
    p.add_argument("--host",action="append",default=[])
    p.add_argument("--resolver",action="append",default=[])
    p.add_argument("--router")
    p.add_argument("--identity")
    p.add_argument("--user",default="m365-lab")
    p.add_argument("--ca")
    p.add_argument("--password-file",type=Path)
    p.add_argument("--renew",action="store_true",help="Renew observed DNS entries in lab only")
    mode=p.add_mutually_exclusive_group()
    mode.add_argument("--apply",action="store_true")
    mode.add_argument("--rollback",action="store_true")
    a=p.parse_args()
    namespace(a.version,a.scope)
    if not a.rollback:
        if not a.review:
            p.error("--review required")
        if a.review.parent.name != a.version or (a.review.parent/"COMPLETE").read_text().strip() != a.version:
            p.error("Review must be a complete matching generator snapshot")
        plan,errors=build_plan(json.loads(a.review.read_text()),a.version,a.scope,a.host,a.resolver)
        print(json.dumps({"entries":plan,"dns_errors":errors},indent=2))
        if errors:
            return 1
    if not (a.apply or a.rollback):
        return 0
    if not a.router or not a.identity:
        p.error("Explicit lab HTTPS origin and expected identity required")
    password=a.password_file.read_text().strip() if a.password_file else getpass.getpass("Lab router password: ")
    router=Router(a.router,a.user,password,a.ca)
    if router.identity()!=a.identity:
        raise ValueError("Router identity mismatch")
    if a.rollback:
        print("Removed:",rollback(router,a.version,a.scope))
    else:
        print(json.dumps(reconcile(router,plan,a.version,a.scope,renew=a.renew)))
    return 0

if __name__=="__main__":
    raise SystemExit(main())
