# Operating modes — architecture decision

Status: accepted direction, 2026-12-09. MANAGED RC3 has passed the lab synchronization and persistent-service tests; STANDALONE and HYBRID are planned, not implemented. None is certified for production application coverage.

## Mode contract

| Capability | STANDALONE | MANAGED | HYBRID |
| --- | --- | --- | --- |
| Continuous central service required | No | Yes for managed DNS renewal | No for local forwarding and DNS learning |
| Official feed | RouterOS fetch and staged validation | Existing central generator | Central reviewed distribution plus independently tested native fallback |
| DNS | Native client-query learning where supported | Existing approved resolver observation | Prefer native client-query learning; central observation is advisory or explicitly selected |
| Ownership | Native-only lists | Managed-only lists | Separate native and managed namespaces |
| Configuration | Local site parameters | External JSON | Explicit site parameters and ownership policy |

Use a common endpoint model: cloud instance, version, service area, required/optional, category, transport/port, address family, source, expiry and owner. Keep exact hostnames and wildcard patterns distinct. Initial supported data plane remains required IPv4 TCP 80/443. Other traffic requires explicit review.

## Independence and safety

- Never make the router's established forwarding, SD-WAN or VPN dependent on the management service.
- Keep the last validated official snapshot during feed outages. Record its version and freshness; do not claim it is current when stale. Query Microsoft version no more than hourly per installation. Native update must verify TLS, response structure and completeness before staging.
- DNS leases expire naturally; never extend them without fresh evidence. An outage can still interrupt application access when dynamic coverage disappears.
- Do not share writable list namespaces across engines. Hybrid must explicitly define which engine owns each list, avoid concurrent writers and test transitions with both healthy and failed management paths. Do not allow fail-open internet access.
- No silent DNS provider replacement, DHCP change, NAT redirect, DNS cache flush or public fallback. Preserve enterprise DNS policy, resolver identity and approved upstreams.
- Native FWD plus address-list learning is a candidate only when the router handles client DNS. It does not learn DNS responses merely traversing the router. DNS forwarders and shared CDN IPs do not establish application identity; validate CNAME, TTL, IPv6 behavior, policy block responses and cache hits. If clients query corporate resolvers directly, retain that topology and evaluate approved resolver-side observation or another application-aware approach.
- Never publish credentials, internal addresses or raw client logs. No new administration service in production without review. No changes to existing firewall policies during staging.

## Development and acceptance sequence

1. Preserve the tested RC3 service and its existing tests. Add new mode functionality without changing its behavior by default.
2. Native DNS proof of concept in isolated CHR: controlled upstream and dedicated client; exact approved hostname and a separately tested wildcard suffix; compare client DNS answer to dynamic address-list and timeout. Repeat cache hit, CNAME, multiple A records, zero/short TTL, NXDOMAIN and blocked response. Ensure TCP/UDP 53 access is restricted to the test subnet. No WAN-facing open resolver.
3. Native official feed proof of concept: reuse read-only probe and validate RouterOS JSON handling, fetch limits, clock and trust store; build versioned idempotent staging and rollback. Test without Docker. Exchange/Common first; larger workloads separately. Do not overwrite known-good snapshot on errors.
4. HYBRID: independently owned lists, manager unreachable test, native DNS continuity test, reviewed fallback and restoration of central management. No automatic rule switch before acceptance.
5. Restricted-client application baseline and comparison in CHR. Validate permitted Outlook functions and denied unrelated destinations; measure DNS coverage and failures.
6. Benchmark native and managed modes on representative low-resource RouterOS hardware with realistic traffic. Do not extrapolate CHR CPU to RB2011. Production approval and per-site change window are separate gates.

## Sources
- https://manual.mikrotik.com/docs/network-management/dns/
- https://manual.mikrotik.com/docs/firewall-and-quality-of-service/firewall/address-lists/
- https://manual.mikrotik.com/docs/cli-reference/ip/dns/
- https://learn.microsoft.com/microsoft-365/enterprise/managing-office-365-endpoints
- https://learn.microsoft.com/microsoft-365/enterprise/microsoft-365-ip-web-service
