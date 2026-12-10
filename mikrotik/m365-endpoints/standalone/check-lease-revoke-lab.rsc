# Explicit revocation experiment. Both paths drop; no traffic is authorized.
{
    :local tag "M365-REVOKE-LEASE-TEST"
    :local testList "M365_NATIVE_REVOKE_TEST"
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected one lab Ethernet" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/ip firewall filter find where chain=input and comment!="M365-NATIVE-TEST-GUARD"]] != 0) do={ :error "Unexpected input rules; inspect first" }
    :if ([:len [/ip firewall address-list find where list=$testList]] != 0) do={ :error "Test list already exists" }
    :local failed false
    :do {
        /ip firewall filter add chain=input in-interface=ether1 protocol=udp src-address=192.168.250.2 dst-address=192.168.250.1 src-port=49198 dst-port=49199 src-address-list=$testList action=drop comment="M365-REVOKE-LEASE-HIT"
        /ip firewall filter add chain=input in-interface=ether1 protocol=udp src-address=192.168.250.2 dst-address=192.168.250.1 src-port=49198 dst-port=49199 action=drop comment="M365-REVOKE-LEASE-MISS"
        :local hit [:pick [/ip firewall filter find where comment="M365-REVOKE-LEASE-HIT"] 0]
        :local miss [:pick [/ip firewall filter find where comment="M365-REVOKE-LEASE-MISS"] 0]
        :put "READY: start UDP sender on Docker02 now"
        :for i from=1 to=120 do={
            :if ([/ip firewall filter get $miss packets] = 0) do={ :delay 250ms }
        }
        :if ([/ip firewall filter get $miss packets] = 0) do={ :error "No incoming UDP baseline" }
        :put ("BASELINE MISS=" . [/ip firewall filter get $miss packets])
        /ip firewall address-list add list=$testList address=192.168.250.2 timeout=9s comment=$tag
        :local start [:timestamp]
        :local sawHit false
        :local sawMissAfter false
        :local lateHit false
        :local zeroHit false
        :local sawZero false
        :local revoked false
        :local hitAfterRevoke false
        :local missAfterRevoke false
        :for i from=1 to=80 do={
            :local elapsed ([:timestamp] - $start)
            :if ((!$revoked) && ($elapsed >= 7s)) do={
                /ip firewall address-list remove [find where list=$testList and comment=$tag and address="192.168.250.2"]
                :if ([:len [/ip firewall address-list find where list=$testList]] != 0) do={ :error "Explicit removal did not clear test list" }
                :set revoked true
                :put ("REVOKED elapsed=" . ([:timestamp] - $start))
            }
            :local ttlBefore "absent"
            :local ids [/ip firewall address-list find where list=$testList and comment=$tag]
            :if ([:len $ids] = 1) do={
                :do { :set ttlBefore [:tostr [/ip firewall address-list get [:pick $ids 0] timeout]] } on-error={ :set ttlBefore "race" }
            }
            :local h0 [/ip firewall filter get $hit packets]
            :local m0 [/ip firewall filter get $miss packets]
            :delay 250ms
            :local dh ([/ip firewall filter get $hit packets] - $h0)
            :local dm ([/ip firewall filter get $miss packets] - $m0)
            :if ($dh > 0) do={ :set sawHit true }
            :if ($revoked && ($dh > 0)) do={ :set hitAfterRevoke true }
            :if ($revoked && ($dm > 0)) do={ :set missAfterRevoke true }
            :if (($elapsed >= 9s) && ($dm > 0)) do={ :set sawMissAfter true }
            :if (($elapsed >= 9s) && ($dh > 0)) do={ :set lateHit true }
            :if (($ttlBefore = "0s") || ($ttlBefore = "00:00:00")) do={
                :set sawZero true
                :if ($dh > 0) do={ :set zeroHit true }
            }
            :put ("elapsed=" . $elapsed . " ttl-before=" . $ttlBefore . " hit=" . $dh . " miss=" . $dm)
        }
        :put ("observed-hit=" . $sawHit . " observed-miss-after-9s=" . $sawMissAfter . " observed-zero=" . $sawZero . " hit-while-zero-visible=" . $zeroHit . " hit-after-nominal-9s=" . $lateHit)
        :put ("explicit-revocation=" . $revoked . " hit-after-revoke=" . $hitAfterRevoke . " miss-after-revoke=" . $missAfterRevoke)
        :if ((!$sawHit) || (!$sawMissAfter) || (!$revoked) || $hitAfterRevoke || (!$missAfterRevoke) || $lateHit) do={ :set failed true }
    } on-error={
        :put "TEST INCONCLUSIVE; inspect counters and sender"
        :set failed true
    }
    /ip firewall address-list remove [find where list=$testList and comment=$tag]
    /ip firewall filter remove [find where chain=input and comment="M365-REVOKE-LEASE-HIT"]
    /ip firewall filter remove [find where chain=input and comment="M365-REVOKE-LEASE-MISS"]
    :put "Temporary input rules and test list removed."
    :if ($failed) do={ :error "Inconclusive input matching test" }
}
