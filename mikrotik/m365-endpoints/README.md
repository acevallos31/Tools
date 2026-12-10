# MikroTik Microsoft 365 Endpoint Tools

Version 0.2.0-rc3 (persistent lab deployment candidate). RouterOS 7; Windows PowerShell with curl.exe.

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
The rc2 synchronizer was validated against RouterOS CHR 7.24.8 in an isolated lab (see evidence below). The Windows diagnostics and production firewall policy have not been validated. RC3 persistent container startup, healthcheck and manual restart recovery have also been validated in the lab.

## API probe and field validation (2026-12-09)
Run `probe-api.rsc` manually after replacing its UUID placeholder with a persistent installation-specific UUID. This is a read-only diagnostic, not a scheduler. A RouterOS 7.24.6 RB2011 field test of the two constituent queries succeeded with TLS validation: Worldwide version 2026113000, Exchange plus Common, 50 records, 22,740 bytes. The version endpoint returned an object, not an array. The combined packaged probe has not yet been run. The response included required URL-only records 69, 184 and 193, so IP-only synchronization is insufficient. Do not publish raw customer logs. Router-originated DNS/NTP over policy-based IPsec may require specific routes with a protected local preferred source; verify failover and retain leak prevention. Different corporate resolvers can return different CDN addresses even within the same DNS service. Do not change DNS provider or DHCP merely to accommodate the allowlist. The fetch user-output size limit must be considered before expanding service areas. The original probe is read-only; see lab synchronization below.

## Central generator (experimental)
Python 3.11+; standard library only. Run on a central host, not on a low-memory router.

```bash
python3 -m unittest -v test_generator
python3 generator.py --state ./m365-state --areas Exchange
```
For all workloads use `--areas Exchange SharePoint Skype`. Keep the state directory private and persistent; it holds the installation UUID and versioned snapshots. Do not commit it. Schedule at most hourly after validation, with a single process per state directory. The generator downloads endpoints only for uncached versions and checks the version again before saving. It creates stage.rsc and review.json, retains previous snapshots, and never connects to a router. Stage lists separate required public IPv4 ranges by service and TCP 80 or 443; other ports, IPv6, exact domains and wildcard domains are retained in review.json only. The generated stage.rsc now skips existing list/address pairs; use a fresh state directory to regenerate older cached files. It does not remove old versions or modify firewall rules. Use lab_sync.py for DNS observations, scoped reconciliation and rollback. Run unit tests locally before use. Same-resolver DNS queries may still return different CDN IPs; preserve corporate DNS policies.

## 0.2.0-rc1: isolated lab workflow
This release is a candidate, not a production deployment. It supports IPv4 and TCP 80/443 only. Other ports (including QUIC/UDP 443), IPv6, optional records and URL patterns remain in review.json. IP-based rules cannot identify the hostname on shared CDNs.

### Run on Linux or Docker
Install Python 3.11+ and dnsutils (dig). From this directory:
```bash
python3 -m unittest discover -v
python3 generator.py --state ./m365-state --areas Exchange
```
Docker:
```bash
docker compose build
docker compose run --rm endpoint-manager python -m unittest discover -v
docker compose run --rm endpoint-manager
```
The container uses a non-root UID, a named state volume and no published ports. It runs once and exits. To refresh automatically, schedule this last command hourly with a single-instance lock (e.g. flock on the host); do not run concurrent jobs against the same state. This refreshes the official snapshots only, not router rules. DNS needs independent refresh scheduling based on its much shorter TTL; the rc2 worker below provides an opt-in continuous lab mode.

### Preview DNS and reconciliation
Use the version printed by generator.py; the value below is the field-test version, not a hardcoded current version. Replace resolver placeholders with your approved resolver addresses, or omit both --resolver options to use the operating system resolver. Example native Linux commands:
```bash
VERSION=2026113000
python3 lab_sync.py --review "m365-state/Exchange/$VERSION/review.json" \
    --version "$VERSION" --scope CHR \
    --host res.public.onecdn.static.microsoft \
    --host browser.events.data.microsoft.com
```
Add repeated --resolver arguments to query several resolvers. Only explicitly provided FQDNs matching required Microsoft API records are resolved; wildcard suffixes are never expanded or scanned. All public A records in the observed CNAME chain are considered, TTL is constrained by that chain, and no fallback to a public resolver occurs. A DNS policy may return a public block-page IP; these observations require review and cannot independently certify legitimate Microsoft ownership. Query results are a sample, not a complete view of all client responses. Do not redirect client DNS or change Umbrella identification.

### Apply on isolated CHR only
Use a CHR snapshot with no connection to production networks, an HTTPS www-ssl certificate trusted by the management host (or --ca with the issuing CA), and a dedicated lab account. Restrict management access to the lab host. RouterOS REST uses www-ssl; never enable HTTP or disable certificate validation. Use the same preview command with --apply --router https://chr.lab.example --identity CHR-LAB --user m365-lab --ca /path/to/lab-ca.pem. The password is prompted, or may be read from a protected --password-file outside Git. Explicitly confirm the router identity. Never enable these services on a production device just for this test.

Only M365_LAB_<scope>_<version>_<service>_TCP<port>_API/DNS lists are written; no firewall rules, routes, services or DHCP/DNS configuration are edited. The tool never activates these lists. API entries persist; observed DNS entries get a remaining TTL at write time with a safety margin; already expired observations are skipped. Existing DNS entries are not extended by default; rc2 adds opt-in renewal from fresh observations. Very short TTLs and REST latency can make coverage incomplete. Run one instance at a time. Repeated runs skip existing entries, retain older versions and do not delete unrelated data. DNS errors block apply. Rollback on failure is compensating cleanup of acknowledged additions, not a transaction: inspect the lists after a lost connection/response. Manual rollback removes only tagged entries in the exact scope and version:
```bash
python3 lab_sync.py --rollback --version "$VERSION" --scope CHR \
    --router https://chr.lab.example --identity CHR-LAB --user m365-lab --ca /path/to/lab-ca.pem
```
Before rollback ensure no test rule references the affected lists. Prior snapshots remain available for manual selection; no automatic rule switching is implemented.

### Lab acceptance checklist
1. Verify Python tests and container build. Generate live API snapshot and inspect review.json.
2. Preview DNS with two approved resolvers; compare A records, CNAME and TTL with dig.
3. Apply only to CHR, inspect /ip firewall address-list print detail where list~"M365_LAB_". Verify production-like manual test entries remain unchanged.
4. Repeat apply; API entries must not duplicate. DNS may reappear after expiration; verify expiration with short TTLs.
5. Test failure compensation and explicit rollback, verify other lists remain intact.
6. Confirm real application behavior and plan source/port-scoped rules separately. Production deployment, multi-router rollout, full protocol coverage and continuous client-DNS learning remain out of scope of this candidate.

CI uses GitHub-hosted runners, not the corporate LAN. The public repo must not host an internal self-hosted runner with access to secrets or devices. REST synchronization has passed the isolated CHR tests below; failure compensation is still simulated and application-level coverage is not yet established.

## 0.2.0-rc2: continuous lab worker
The Docker field test of rc1 passed 15/15 unit tests, live API download, unchanged-version caching and real DNS queries with three different resolvers. The observed TTLs ranged from 4 to 20 seconds. No customer identifiers or raw logs are included.

The worker runs continuously, checks the Microsoft API hourly, retains new version snapshots for review, and keeps the explicitly approved version pinned. It never switches active firewall rules. DNS polling is independent of API polling. The interval is a best effort, not a deadline; slow DNS or REST requests may exceed it. No DNS answer or stale observation is intentionally renewed. Fresh matching answers may extend an owned entry via RouterOS REST PATCH; actual timeout mutability and expiry races must be validated on CHR. A failed DNS cycle skips writes, expired entries are not recreated without a fresh observation, and previous official snapshots are retained. On API check failure the worker skips that cycle and may resume using the explicitly pinned snapshot on subsequent cycles; logs indicate failure. Do not treat an old pinned version as current.

Preview a single cycle (read-only, no router):
```bash
docker compose run --rm endpoint-manager python worker.py \
  --state /state --version 2026113000 --scope CHR \
  --host res.public.onecdn.static.microsoft \
  --host browser.events.data.microsoft.com --once
```
Use the actual version generated in your state directory. To observe continuously omit --once; stop with Ctrl+C. Add repeated --resolver arguments for approved DNS servers. Use --interval 3 for initial lab tests, then tune based on DNS policy, load and measured latency. Do not query external DNS to bypass enterprise policy. Docker's resolver may not match site DNS.

For unattended lab writes only, add --apply --router HTTPS_ORIGIN --identity LAB_IDENTITY --user LAB_USER --password-file /run/secrets/lab_password and --ca /path/to/ca.pem if needed. Mount the files read-only outside Git and grant only the container UID read access. The worker checks identity each cycle and only writes to its scoped lab lists. No automatic active rule deployment, old-version deletion or production synchronization is implemented. A scope/version rollback must be performed after stopping the worker. Rollback after a failed cycle compensates acknowledged additions, not successful lease renewals. This is not a transaction. The worker holds an exclusive Linux file lock; stop it before running other state-mutating commands manually.

Even continuous polling cannot guarantee DNS answers seen by every client, especially CDN geo-routing, policy-specific answers, and TTL shorter than network latency. Before production use, evaluate direct observation of approved client DNS responses or an application-aware firewall/proxy. Shared IPs are not proof of service identity. Do not increase TTL artificially to hide coverage gaps.

References: https://learn.microsoft.com/microsoft-365/enterprise/microsoft-365-ip-web-service and https://help.mikrotik.com/docs/spaces/ROS/pages/47579162/REST%20API.

## 0.2.0-rc3: persistent lab service

### Verified RC2 lab results (2026-12-09)
- 20/20 unit tests and successful GitHub-hosted CI.
- Linux Docker host: live API version retrieval, version caching, DNS resolution with three resolvers, continuous preview.
- RouterOS CHR 7.24.8: trusted private CA, HTTPS REST identity authentication, 45 official IPv4/port entries written, second import added 0 and preserved 45.
- Continuous lab synchronization: successful DNS additions and timeout refresh operations; 21–54 dynamic entries in 12 samples, official entries stayed at 45. A single CHR CPU sample was 7%; this is not a production hardware benchmark.
- Separate TTLTEST scope: 51 additions (45 API and 6 DNS); 6 temporary entries expired without worker renewal; 45 static entries remained.
- Scoped rollback returned Removed: 45. TTLTEST count became 0; primary scope retained 45 API and 35 DNS entries at the verification instant.
- These results establish address-list management, not Outlook connectivity, comprehensive DNS coverage or automatic firewall policy deployment. Raw customer logs and credentials are not published.

### Configure and start
Use the existing base Compose project and state volume. Copy lab-config.example.json outside the repository and set the actual reviewed version, hosts, optional approved resolvers, HTTPS origin, identity and scope. Default apply is false. For lab writes only set apply to true after verification. Do not store passwords in JSON. Prepare a public CA certificate and password file readable by UID 10001; protect the host secret directory. Set these three variables in an external Compose environment file:
```dotenv
M365_CONFIG_FILE=/path/to/lab-config.json
M365_CA_FILE=/path/to/lab-ca.crt
M365_PASSWORD_FILE=/path/to/rest-password
```
The YAML override uses the same service and persistent state as the base file, with restart unless-stopped, a 45-second stop grace period, and three 10 MB log files. The config is JSON (standard library; no extra YAML parser). Docker health checks the latest successful cycle is no older than 60 seconds; it does not verify client traffic or that all TTLs are covered. Docker does not restart a running unhealthy container automatically; investigate via logs. All three mount paths must exist, even for preview. Never expose ports.

From this repository directory:
```bash
docker compose build
docker compose run --rm endpoint-manager python -m unittest discover -v
docker compose --env-file /path/to/lab.env -f compose.yaml -f compose.lab.yaml config --quiet
```
Stop the previous foreground worker (Ctrl+C) only after tests pass and immediately before starting the permanent worker. Do not run two workers sharing the same state volume. No state deletion is needed.
```bash
docker compose --env-file /path/to/lab.env -f compose.yaml -f compose.lab.yaml up -d
docker compose --env-file /path/to/lab.env -f compose.yaml -f compose.lab.yaml ps
docker compose --env-file /path/to/lab.env -f compose.yaml -f compose.lab.yaml logs --tail 20
```
Stop with the same Compose options and `stop endpoint-manager`. To uninstall the service without deleting its snapshots, use `down` without `-v` after stopping it, and separately execute the documented scoped RouterOS rollback if desired. Never use `down -v` unless deliberate state destruction is intended. Restart after changing the external configuration; the pinned version will not be automatically changed. The permanent deployment passed the live healthcheck and manual restart test described below.

### Verified RC3 permanent service acceptance (2026-12-09)
- 24/24 local unit tests and successful GitHub Actions run #46 (48429214882).
- Compose configuration validation, foreground worker stopped before permanent service startup.
- Live HTTPS REST synchronization in lab mode, Docker health healthy, restart policy unless-stopped.
- Manual container restart: retained API snapshot 2026113000, resumed successful synchronization with no DNS errors in the observed logs, returned to healthy.
- One post-restart docker stats sample: 16.05 MiB memory (0.78% of the displayed 2 GiB limit), instantaneous CPU 0.00%. This is not a sustained-load benchmark.
- Automatic recovery from an actual process crash, Docker host reboot, long-duration monitoring, coverage under restricted client traffic and production deployment are not established by this test.

### Next acceptance gate: restricted-client traffic
Keep the existing lab management interface and service separate from a new test-client segment. Use a dedicated test client and a controlled upstream/NAT path that cannot reach corporate subnets. Do not attach a second interface to a production LAN with unreviewed forwarding. Preserve the client's approved DNS configuration. Compare actual client DNS answers and connection failures against the active official and dynamic lists, test HTTPS with certificate validation, authentication, inbox, attachments and mail flow with an authorized test account. Record missing destinations, TTL expiry and allowed/denied counters without publishing credentials or personal data. Establish an unrestricted lab baseline, then compare restrictive policy; do not claim hostname enforcement from shared CDN addresses. If coverage is insufficient, keep production policy unchanged and evaluate approved DNS-response observation or application-aware filtering.
