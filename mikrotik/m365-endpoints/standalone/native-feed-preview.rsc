# Read-only native classification proof of concept: Exchange + Common.
# Input is the compact public API snapshot copied into the isolated lab.
# No firewall writes, no scheduler, no TLS/network test in this phase.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :local files [/file find where name="m365-native-feed.json"]
    :if ([:len $files] != 1) do={ :error "Expected one m365-native-feed.json file" }
    :local fid [:pick $files 0]
    :local bytes [/file get $fid size]
    :if (($bytes < 2) || ($bytes > 58000)) do={ :error "Unsupported snapshot size" }
    :local raw [/file get $fid contents]
    :if ([:len $raw] != $bytes) do={ :error "Incomplete snapshot read" }
    :local records [:deserialize from=json value=$raw options=json.no-string-conversion]
    :if (([:typeof $records] != "array") || ([:len $records] = 0)) do={ :error "Invalid snapshot" }
    :local ids [:toarray ""]
    :local seen [:toarray ""]
    :local counts {"Exchange_TCP80"=0;"Exchange_TCP443"=0;"Common_TCP80"=0;"Common_TCP443"=0}
    :local requiredCount 0
    :local ipv6Count 0
    :local urlCount 0
    :foreach row in=$records do={
        :local rid ($row->"id")
        :local area ($row->"serviceArea")
        :local required ($row->"required")
        :local category ($row->"category")
        :if (([:typeof $rid] != "num") || ($rid < 1)) do={ :error "Invalid endpoint ID" }
        :local idKey [:tostr $rid]
        :if (($ids->$idKey) = true) do={ :error "Duplicate endpoint ID" }
        :set ($ids->$idKey) true
        :if (($area != "Exchange") && ($area != "Common")) do={ :error "Unexpected area" }
        :if ([:typeof $required] != "bool") do={ :error "Invalid required flag" }
        :if (($category != "Optimize") && ($category != "Allow") && ($category != "Default")) do={ :error "Invalid category" }
        :if ($required) do={
            :set requiredCount ($requiredCount + 1)
            :local allow80 false
            :local allow443 false
            :local tcp ($row->"tcpPorts")
            :if ([:typeof $tcp] = "str") do={
                :foreach port in=[:toarray $tcp] do={
                    :local part [:tostr $port]
                    :local low 0
                    :local high 0
                    :local dash [:find $part "-"]
                    :if ([:typeof $dash] = "num") do={
                        :set low [:tonum [:pick $part 0 $dash]]
                        :set high [:tonum [:pick $part ($dash + 1) [:len $part]]]
                    } else={
                        :set low [:tonum $part]
                        :set high $low
                    }
                    :if (([:typeof $low] != "num") || ([:typeof $high] != "num") || ($low < 1) || ($high > 65535) || ($high < $low)) do={ :error "Invalid TCP range" }
                    :if (($low <= 80) && ($high >= 80)) do={ :set allow80 true }
                    :if (($low <= 443) && ($high >= 443)) do={ :set allow443 true }
                }
            }
            :foreach fqdn in=($row->"urls") do={ :set urlCount ($urlCount + 1) }
            :foreach net in=($row->"ips") do={
                :local addr [:tostr $net]
                :if ([:typeof [:find $addr ":"]] = "num") do={
                    :set ipv6Count ($ipv6Count + 1)
                } else={
                    # Classification only: full public-network and CIDR validation is a later gate.
                    :if (!($addr ~ "^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+/[0-9]+")) do={ :error "Unexpected IPv4 representation" }
                    :foreach proto in={"TCP80";"TCP443"} do={
                        :if ((($proto = "TCP80") && $allow80) || (($proto = "TCP443") && $allow443)) do={
                            :local group ($area . "_" . $proto)
                            :local key ($group . ":" . $addr)
                            :if (($seen->$key) != true) do={
                                :set ($seen->$key) true
                                :set ($counts->$group) (($counts->$group) + 1)
                                :put ("CANDIDATE " . $group . " " . $addr)
                            }
                        }
                    }
                }
            }
        }
    }
    :local total 0
    :foreach group,count in=$counts do={
        :put ($group . "=" . $count)
        :set total ($total + $count)
    }
    :if ($total = 0) do={ :error "No eligible IPv4 endpoints" }
    :put ("BYTES=" . $bytes . " RECORDS=" . [:len $records] . " REQUIRED=" . $requiredCount)
    :put ("IPV6_REFERENCES=" . $ipv6Count . " URL_REFERENCES=" . $urlCount)
    :put ("TOTAL=" . $total)
    :put "PREVIEW COMPLETE - no configuration changes"
}
