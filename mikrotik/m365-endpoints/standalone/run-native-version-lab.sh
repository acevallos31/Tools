#!/usr/bin/env bash
# Isolated lab only; scoped temporary forwarding. No global policy changes.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
    "") probe=native-version-probe.rsc; marker='^LIVE API VERSION=' ;;
    --feed) probe=native-feed-download.rsc; marker='^LIVE FEED COMPLETE ' ;;
    *) echo "Usage: $0 [--feed]"; exit 2 ;;
esac
[[ $# -le 1 ]] || exit 2
[[ $(hostname -s) == docker02 && $(id -u) == 0 ]] || { echo "Run as root on Docker02"; exit 1; }
exec 9>/run/lock/m365-native-egress.lock
flock -n 9 || { echo "Another lab egress test is running"; exit 1; }
[[ $(sysctl -n net.ipv4.ip_forward) == 1 ]] || { echo "IPv4 forwarding not enabled"; exit 1; }
[[ $(sysctl -n net.ipv6.conf.all.forwarding) == 0 ]] || { echo "Unexpected IPv6 forwarding"; exit 1; }
ip -4 -o addr show dev eth1 | grep -Fq '192.168.250.2/29' || exit 1
iptables -w -C FORWARD -j DOCKER-USER
[[ $(iptables -w -S FORWARD | head -n 1) == "-P FORWARD DROP" ]] || { echo "Unexpected FORWARD policy"; exit 1; }
[[ $(iptables -w -S DOCKER-USER) == "-N DOCKER-USER" ]] || { echo "DOCKER-USER already has rules; review before proceeding"; exit 1; }
chain=M365_NATIVE_EGRESS
tag=M365-NATIVE-EGRESS-LAB
if iptables -w -t nat -S POSTROUTING | grep -F "$tag" >/dev/null; then
    echo "Previous tagged NAT rule exists. Inspect before continuing."
    exit 1
fi
if iptables -w -S "$chain" >/dev/null 2>&1; then
    echo "Previous test chain exists. Inspect before continuing."
    exit 1
fi
api=$(python3 -c 'import ipaddress,socket; a=sorted({x[4][0] for x in socket.getaddrinfo("endpoints.office.com",443,socket.AF_INET,socket.SOCK_STREAM)}); assert len(a)==1 and ipaddress.ip_address(a[0]).is_global and not ipaddress.ip_address(a[0]).is_multicast; print(a[0])')
ip -4 route get "$api" | grep -q ' dev eth0 ' || { echo "Unexpected API route"; exit 1; }
curl -4 --noproxy '*' --resolve "endpoints.office.com:443:$api" -fsSI --connect-timeout 5 --max-time 15 https://endpoints.office.com/ >/dev/null
echo "Verified HTTPS endpoint: $api"
worker=$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' m365-endpoints-endpoint-manager-1)
worker=$(python3 -c 'import ipaddress,sys; a=sys.argv[1].split(); assert len(a)==1; ip=ipaddress.IPv4Address(a[0]); assert ip.is_private and not ip.is_loopback and not ip.is_unspecified; print(ip)' "$worker")
worker_if=$(ip -4 route get "$worker" | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1);exit}}')
[[ $worker_if =~ ^(br-[0-9a-f]{12}|docker0)$ ]] || { echo "Unexpected worker network"; exit 1; }
docker exec m365-endpoints-endpoint-manager-1 python service.py health || { echo "Managed worker not healthy; investigate before testing"; exit 1; }
echo "Preserving existing managed REST path via $worker_if ($worker)"
install -d -m 700 /root/chr-lab
idfile=/root/chr-lab/m365-native-client-id.txt
if [[ ! -e "$idfile" ]]; then
    (umask 077; python3 -c 'import uuid; print(uuid.uuid4(),end="")' > "$idfile")
fi
python3 -c 'import pathlib,uuid,sys; s=pathlib.Path(sys.argv[1]).read_text(); assert str(uuid.UUID(s))==s' "$idfile"
tmp=$(mktemp -d)
owned=0
cleanup() {
    if [[ $owned == 1 ]]; then
        iptables -w -t nat -D POSTROUTING -o eth0 -s 192.168.250.1/32 -d "$api/32" -p tcp --dport 443 -m comment --comment "$tag" -j MASQUERADE 2>/dev/null || true
        iptables -w -D DOCKER-USER -i eth1 -j "$chain" 2>/dev/null || true
        iptables -w -D DOCKER-USER -o eth1 -j "$chain" 2>/dev/null || true
        iptables -w -F "$chain" 2>/dev/null || true
        iptables -w -X "$chain" 2>/dev/null || true
        if iptables -w -S "$chain" >/dev/null 2>&1 || iptables -w -t nat -C POSTROUTING -o eth0 -s 192.168.250.1/32 -d "$api/32" -p tcp --dport 443 -m comment --comment "$tag" -j MASQUERADE 2>/dev/null; then
            echo "WARNING: temporary host rules remain; inspect manually"
        else
            echo "Temporary host egress rules removed"
        fi
    fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
sed -e "s/__API_IPV4__/$api/g" -e "s/native-version-probe.rsc/$probe/g" native-egress-lab.rsc > "$tmp/native-egress-lab.rsc"
scp -O "$idfile" "$probe" "$tmp/native-egress-lab.rsc" admin@192.168.250.1:/
iptables -w -N "$chain"
owned=1
iptables -w -A "$chain" -i eth1 -o eth0 -s 192.168.250.1/32 -d "$api/32" -p tcp --dport 443 -m conntrack --ctstate NEW,ESTABLISHED -j ACCEPT
iptables -w -A "$chain" -i eth0 -o eth1 -s "$api/32" -d 192.168.250.1/32 -p tcp --sport 443 -m conntrack --ctstate ESTABLISHED -j ACCEPT
# Return only the existing managed REST flow to Docker's normal policy.
iptables -w -A "$chain" -i "$worker_if" -o eth1 -s "$worker/32" -d 192.168.250.1/32 -p tcp --dport 443 -m conntrack --ctstate NEW,ESTABLISHED -j RETURN
iptables -w -A "$chain" -i eth1 -o "$worker_if" -s 192.168.250.1/32 -d "$worker/32" -p tcp --sport 443 -m conntrack --ctstate ESTABLISHED -j RETURN
iptables -w -A "$chain" -j DROP
iptables -w -I DOCKER-USER 1 -i eth1 -j "$chain"
iptables -w -I DOCKER-USER 1 -o eth1 -j "$chain"
iptables -w -t nat -I POSTROUTING 1 -o eth0 -s 192.168.250.1/32 -d "$api/32" -p tcp --dport 443 -m comment --comment "$tag" -j MASQUERADE
echo "Temporary forwarding restricted to lab interface and $api:443."
rc=0
echo "Starting interactive SSH probe; enter the CHR password when prompted."
timeout --foreground --kill-after=10s 120s ssh -o ConnectTimeout=5 admin@192.168.250.1 '/import file-name=native-egress-lab.rsc' | tee "$tmp/probe.log" || rc=$?
if [[ $rc == 0 ]] && ! grep -q "$marker" "$tmp/probe.log"; then
    echo "No successful probe marker; probe not accepted"
    rc=1
fi
iptables -w -L "$chain" -nvx
echo "SSH result: $rc"
echo "If interrupted, inspect CHR for remaining routes/static DNS tagged $tag."
exit "$rc"
