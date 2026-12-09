# MikroTik Microsoft 365 Endpoint Tools

Version 0.1.0 (experimental). RouterOS 7; Windows PowerShell with curl.exe.

## Purpose
Supplement an existing application allowlist and diagnose CDN connectivity without opening general Internet access. No site-specific addressing or credentials are included.

## Quick start
- Review `supplemental-fqdn.rsc`. It runs in preview mode by default. Paste into RouterOS terminal or import a reviewed copy. Change applyChanges to true only after approval. Set listName to the existing destination address list used by your firewall. No firewall rules, DNS settings or schedulers are created. Existing entries (including disabled ones) are preserved.
- Run `powershell -File .\Test-M365.ps1` on an affected Windows client. To compare a specific resolver use `-DnsServer <resolver-IP>`. HTTPS probes use each returned IPv4 with the original hostname and normal TLS verification. HTTP 403/404 still establish HTTPS; they do not prove application functionality. Probes are bounded per IP, not per entire run.
- Verify the application's sign-in, attachments and mail flow. Compare client IPs with the router's actual permitted addresses and firewall counters. Check disabled entries separately.

## DNS independence
Works with the client's existing DNS by default, including Cisco Umbrella virtual appliances, Active Directory DNS, public or private resolvers. No DNS provider is hardcoded. RouterOS FQDN lists use the router's resolver, which can return different CDN addresses from the client. This script does not fix that mismatch automatically. Do not change corporate DNS or bypass Umbrella to make the tests pass. A RouterOS DNS FWD rule with match-subdomain and address-list is an optional future design only when the relevant client DNS queries traverse the router, with approved forwarding and access controls. It is not a transparent replacement for Umbrella.

## Rollback
Remove only entries created by this release, after checking the list name:
```routeros
/ip firewall address-list remove [find where list="APP_MICROSOFT365" and comment="M365-TOOLS-FQDN-v0.1" and dynamic=no]
```
Do not remove the entire application list. Existing established sessions may persist.

## API roadmap
Microsoft's public endpoint web service supports /version and /endpoints for Worldwide. Generate and persist a unique client UUID per installation. Poll version hourly, download only when changed, validate and stage changes centrally, retain prior versions. Preserve service areas, required/optional flags, TCP/UDP ports and categories. Wildcards are not literal FQDNs: do not strip the wildcard and assume coverage. Some required URLs have no published IPs. Shared CDN IPs do not enforce application identity. Telemetry endpoints should be reviewed under organizational privacy policy. IPv6 requires separate handling. No automatic firewall deployment is included in this release.

## References
- https://learn.microsoft.com/microsoft-365/enterprise/microsoft-365-ip-web-service
- https://learn.microsoft.com/en-us/microsoft-365/enterprise/managing-office-365-endpoints
- https://manual.mikrotik.com/docs/network-management/dns/
- https://manual.mikrotik.com/docs/firewall-and-quality-of-service/firewall/address-lists/

## Validation status
Manual predecessor used during troubleshooting; this packaged revision has not been executed on RouterOS or Windows. Test on a lab router before enabling changes in production.

## API probe and field validation (2026-12-09)
Run `probe-api.rsc` manually after replacing its UUID placeholder with a persistent installation-specific UUID. This is a read-only diagnostic, not a scheduler. A RouterOS 7.24.6 RB2011 field test of the two constituent queries succeeded with TLS validation: Worldwide version 2026113000, Exchange plus Common, 50 records, 22,740 bytes. The version endpoint returned an object, not an array. The combined packaged probe has not yet been run. The response included required URL-only records 69, 184 and 193, so IP-only synchronization is insufficient. Do not publish raw customer logs. Router-originated DNS/NTP over policy-based IPsec may require specific routes with a protected local preferred source; verify failover and retain leak prevention. Different corporate resolvers can return different CDN addresses even within the same DNS service. Do not change DNS provider or DHCP merely to accommodate the allowlist. The fetch user-output size limit must be considered before expanding service areas. Automatic synchronization remains unimplemented.

## Central generator (experimental)
Python 3.11+; standard library only. Run on a central host, not on a low-memory router.

```bash
python3 -m unittest -v test_generator
python3 generator.py --state ./m365-state --areas Exchange
```
For all workloads use `--areas Exchange SharePoint Skype`. Keep the state directory private and persistent; it holds the installation UUID and versioned snapshots. Do not commit it. Schedule at most hourly after validation, with a single process per state directory. The generator downloads endpoints only for uncached versions and checks the version again before saving. It creates stage.rsc and review.json, retains previous snapshots, and never connects to a router. Stage lists separate required public IPv4 ranges by service and TCP 80 or 443; other ports, IPv6, exact domains and wildcard domains are retained in review.json only. The output is for review and isolated lab import only; it is not an idempotent import, does not remove old entries and must not be attached to production rules without approval. No automatic DNS collection or router deployment is implemented. Unit tests are supplied but execution has not been verified. Run them locally before use. Same-resolver DNS queries may still return different CDN IPs; preserve corporate DNS policies.
