# Live native Exchange/Common catalog download and read-only classification.
# The output file is a candidate, not a version-certified or active snapshot.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Default route not permitted for this probe" }
    :local idFile [/file find where name="m365-native-client-id.txt"]
    :if ([:len $idFile] != 1) do={ :error "Configure persistent unique client UUID file" }
    :local clientId [/file get [:pick $idFile 0] contents]
    :if (([:len $clientId] != 36) || (!($clientId ~ "^[0-9a-fA-F]+-[0-9a-fA-F]+-[0-9a-fA-F]+-[0-9a-fA-F]+-[0-9a-fA-F]+\$"))) do={ :error "Invalid client UUID" }
    :if (([:pick $clientId 8 9] != "-") || ([:pick $clientId 13 14] != "-") || ([:pick $clientId 18 19] != "-") || ([:pick $clientId 23 24] != "-")) do={ :error "Invalid UUID structure" }
    :local outputName "m365-native-live-feed.json"
    :if ([:len [/file find where name=$outputName]] != 0) do={ :error "Live snapshot already exists; retain and review it before another download" }
    :local url ("https://endpoints.office.com/endpoints/worldwide?ServiceAreas=Exchange&ClientRequestId=" . $clientId)
    :local response [/tool fetch url=$url ip-type=ipv4 src-address=192.168.250.1 check-certificate=yes http-max-redirect-count=0 idle-timeout=20s output=user as-value]
    :if (($response->"status") != "finished") do={ :error "Fetch failed" }
    :local raw ($response->"data")
    :local bytes [:len $raw]
    :if (($bytes < 2) || ($bytes > 58000)) do={ :error "Unsupported snapshot size" }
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
    :if ([:len [/file find where name=$outputName]] != 0) do={ :error "Live snapshot filename collision" }
    /file add name=$outputName type=file contents=$raw
    :local saved [/file find where name=$outputName]
    :if ([:len $saved] != 1) do={ :error "Candidate file missing" }
    :if ([/file get [:pick $saved 0] contents] != $raw) do={ :error "Candidate readback mismatch; inspect file" }
    :put ("LIVE FEED COMPLETE bytes=" . $bytes . " records=" . [:len $records] . " candidates=" . $total)
    :put ("Candidate file=" . $outputName . "; no address-list or policy changes")
}
