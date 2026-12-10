# Experimental bounded lease projection for the synthetic CNAME fixture only.
# Does not authorize traffic, change DNS, remove native rows or install a scheduler.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :local sourceList "M365_NATIVE_TEST_ALIAS"
    :local leaseList "M365_NATIVE_LEASE_TEST"
    :local leaseTag "M365-NATIVE-LEASE-TEST"
    :if ([:len [/ip firewall address-list find where list=$leaseList and comment!=$leaseTag]] != 0) do={ :error "Lease namespace collision" }
    :put "Observe for 120s; run check-native-lease-cycle.py from the lab client."
    :for tick from=1 to=120 do={
        :do {
            :local aliases [/ip dns cache all find where name="alias.m365-lab.test" and type="CNAME" and static=no]
            :if ([:len $aliases] = 1) do={
                :local aliasId [:pick $aliases 0]
                :local target [:tostr [/ip dns cache all get $aliasId data]]
                :local aliasTtl [:totime [/ip dns cache all get $aliasId ttl]]
                :if (($target = "target.m365-lab.test.") || ($target = "target.m365-lab.test")) do={
                    :foreach rec in=[/ip dns cache all find where name="target.m365-lab.test" and type="A" and static=no] do={
                        :local addr [:tostr [/ip dns cache all get $rec data]]
                        :local aTtl [:totime [/ip dns cache all get $rec ttl]]
                        :local lease $aTtl
                        :if ($aliasTtl < $lease) do={ :set lease $aliasTtl }
                        :if ((($addr = "192.0.2.10") || ($addr = "192.0.2.11")) && ($lease > 2s)) do={
                            :if ([:len [/ip firewall address-list find where list=$sourceList and address=$addr and dynamic=yes]] = 1) do={
                                :if ([:len [/ip firewall address-list find where list=$leaseList and address=$addr]] = 0) do={
                                    /ip firewall address-list add list=$leaseList address=$addr timeout=($lease - 2s) comment=$leaseTag
                                    :put ("LEASE " . $addr . " timeout=" . ($lease - 2s))
                                }
                            }
                        }
                    }
                }
            }
        } on-error={ :put "CACHE READ OR LEASE WRITE FAILED; no fallback authorization" }
        :if (($tick = 1) || (($tick % 5) = 0)) do={
            :put ("tick=" . $tick . " native=" . [:len [/ip firewall address-list find where list=$sourceList]] . " bounded=" . [:len [/ip firewall address-list find where list=$leaseList]])
        }
        :delay 1s
    }
    :put "Done; inspect remaining leases. No scheduler installed."
}
