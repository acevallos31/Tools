#!/usr/bin/env bash
# Read-only preflight. No routing, firewall or container changes.
set -euo pipefail
if [ "$(hostname -s)" != docker02 ]; then
    echo "Run on the isolated lab's Docker02 host."
    exit 1
fi
echo "===== LAB LINKS ====="
ip -br addr show eth0
ip -br addr show eth1
ip -4 route show
echo "===== FORWARDING ====="
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding
echo "===== FIREWALL BACKEND ====="
if command -v iptables >/dev/null; then
    iptables --version
    iptables -S FORWARD
    iptables -S DOCKER-USER 2>/dev/null || true
    iptables -t nat -S POSTROUTING
fi
if command -v nft >/dev/null; then
    nft list tables
fi
echo "===== API RESOLUTION ====="
getent ahostsv4 endpoints.office.com | awk '{print $1}' | sort -u
echo "===== API TLS (HEAD only, no credentials) ====="
curl -4 -sS -I --connect-timeout 5 --max-time 15 https://endpoints.office.com/ || true
echo "===== LAB SERVICE ====="
docker ps --filter name=m365-endpoints
echo "Read-only preflight complete."
