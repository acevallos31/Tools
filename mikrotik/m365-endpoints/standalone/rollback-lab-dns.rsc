# Remove only fixture configuration. Requires the initial lab DNS setting was no.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    /ip dns set allow-remote-requests=no
    /ip dns static remove [find where comment="M365-NATIVE-TEST"]
    /ip firewall filter remove [find where comment="M365-NATIVE-TEST-GUARD"]
    /ipv6 firewall filter remove [find where comment="M365-NATIVE-TEST-GUARD"]
    /ip firewall address-list remove [find where list="M365_NATIVE_TEST_EXACT"]
    /ip firewall address-list remove [find where list="M365_NATIVE_TEST_ALIAS"]
    /ip firewall address-list remove [find where list="M365_NATIVE_TEST_SUFFIX"]
    :put "Native DNS fixture removed; managed lists unchanged."
}
