# Temporary narrow egress for isolated CHR; rendered by run-native-version-lab.sh.
{
    :local apiIp "__API_IPV4__"
    :local prefix ($apiIp . "/32")
    :local tag "M365-NATIVE-EGRESS-LAB"
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected single lab NIC" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/ip route find where dst-address=$prefix]] != 0) do={ :error "Destination route already exists" }
    :if ([:len [/ip dns static find where name="endpoints.office.com"]] != 0) do={ :error "Existing API DNS mapping" }
    :if ([:len [/ip route find where comment=$tag]] != 0) do={ :error "Previous test route exists" }
    :if ([:len [/ip dns static find where comment=$tag]] != 0) do={ :error "Previous test DNS entry exists" }
    :local failed false
    :onerror err in={
        /ip route add dst-address=$prefix gateway=192.168.250.2 comment=$tag
        /ip dns static add name=endpoints.office.com type=A address=$apiIp ttl=1m comment=$tag
        :if ([:tostr [:resolve "endpoints.office.com" type=ipv4]] != $apiIp) do={ :error "API mapping mismatch" }
        :put ("Restricted route to " . $prefix)
        /import file-name=native-version-probe.rsc
    } do={
        :put ("LIVE PROBE FAILED: " . $err)
        :set failed true
    }
    /ip route remove [find where comment=$tag and dst-address=$prefix]
    /ip dns static remove [find where comment=$tag and name="endpoints.office.com"]
    :put "Temporary CHR route and DNS mapping removed"
    :if ($failed) do={ :error "Native live probe failed" }
}
