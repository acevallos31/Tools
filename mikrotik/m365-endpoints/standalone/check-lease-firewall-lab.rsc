# Isolated CHR experiment: explicit firewall timeout versus packet matching.
# Both paths DROP; no synthetic ICMP packet should leave the router.
# No changes to MANAGED or native DNS discovery lists.
{
    :local tag "M365-NATIVE-MATCH-TEST"
    :local testList "M365_NATIVE_MATCH_TEST"
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected management address" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected single isolated Ethernet" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/ip route find where dst-address="192.0.2.10/32"]] != 0) do={ :error "Test route already exists" }
    :if ([:len [/ip firewall filter find where chain=output]] != 0) do={ :error "Existing output policy; inspect before proceeding" }
    :if ([:len [/ip firewall address-list find where list=$testList]] != 0) do={ :error "Test list already exists" }
    :local failed false
    :do {
        /ip firewall filter add chain=output protocol=icmp dst-address=192.0.2.10 dst-address-list=$testList action=drop comment="M365-NATIVE-MATCH-TEST-HIT"
        /ip firewall filter add chain=output protocol=icmp dst-address=192.0.2.10 action=drop comment="M365-NATIVE-MATCH-TEST-MISS"
        :local hit [:pick [/ip firewall filter find where comment="M365-NATIVE-MATCH-TEST-HIT"] 0]
        :local miss [:pick [/ip firewall filter find where comment="M365-NATIVE-MATCH-TEST-MISS"] 0]
        /ip route add dst-address=192.0.2.10/32 gateway=192.168.250.2 comment=$tag
        /ip firewall address-list add list=$testList address=192.0.2.10 timeout=9s comment=$tag
        :local start [:timestamp]
        :local sawHit false
        :local sawMiss false
        :local lateHit false
        :local sawZero false
        :for i from=1 to=25 do={
            :local before [:pick [/ip firewall address-list find where list=$testList] 0]
            :local ttlBefore "absent"
            :if ([:len [:tostr $before]] > 0) do={
                :do { :set ttlBefore [:tostr [/ip firewall address-list get $before timeout]] } on-error={ :set ttlBefore "race" }
            }
            :local h0 [/ip firewall filter get $hit packets]
            :local m0 [/ip firewall filter get $miss packets]
            :local elapsed ([:timestamp] - $start)
            :local reply [/ping address=192.0.2.10 src-address=192.168.250.1 count=1 interval=200ms]
            :local dh ([/ip firewall filter get $hit packets] - $h0)
            :local dm ([/ip firewall filter get $miss packets] - $m0)
            :local after [:len [/ip firewall address-list find where list=$testList]]
            :put ("elapsed=" . $elapsed . " ttl-before=" . $ttlBefore . " rows-after=" . $after . " hit=" . $dh . " miss=" . $dm)
            :if ($dh > 0) do={ :set sawHit true }
            :if ($dm > 0) do={ :set sawMiss true }
            :if (($ttlBefore = "0s") || ($ttlBefore = "00:00:00")) do={ :set sawZero true }
            :if (($elapsed >= 9s) && ($dh > 0)) do={ :set lateHit true }
            :if (($dh + $dm) != 1) do={ :error "Unexpected ICMP counter delta" }
            :delay 500ms
        }
        :put ("observed-hit=" . $sawHit . " observed-miss=" . $sawMiss . " observed-zero=" . $sawZero . " hit-after-nominal-9s=" . $lateHit)
        :if ((!$sawHit) || (!$sawMiss)) do={ :set failed true }
    } on-error={
        :put "TEST FAILED OR COUNTERS UNAVAILABLE; inspect output"
        :set failed true
    }
    # Remove route first so no test packet can escape after removing guards.
    /ip route remove [find where comment=$tag and dst-address="192.0.2.10/32"]
    /ip firewall address-list remove [find where list=$testList and comment=$tag]
    /ip firewall filter remove [find where comment="M365-NATIVE-MATCH-TEST-HIT" and chain=output]
    /ip firewall filter remove [find where comment="M365-NATIVE-MATCH-TEST-MISS" and chain=output]
    :put "Temporary test configuration removed."
    :if ($failed) do={ :error "Inconclusive packet matching test" }
}
