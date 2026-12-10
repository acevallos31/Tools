# Isolated offline transition rehearsal. No version promotion or live fetch.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected one lab NIC" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/ip firewall filter find where comment!="M365-NATIVE-TEST-GUARD"]] != 0) do={ :error "Unexpected filter policy" }
    :if (([:len [/ip firewall raw find]] != 0) || ([:len [/ip firewall mangle find]] != 0) || ([:len [/ip firewall nat find]] != 0)) do={ :error "Unexpected raw/mangle/NAT policy" }
    :if ([:len [/system scheduler find where name="m365-native-integrity-lab" and disabled=no]] != 0) do={ :error "Integrity scheduler still enabled" }
    :if ([:len [/ip firewall address-list find where list~"^M365_NATIVE_TRANSITION_TEST_"]] != 0) do={ :error "Test namespace not empty" }
    :local managedTag "M365TOOLS:CHR:2026113000:API"
    :if ([:len [/ip firewall address-list find where comment=$managedTag]] != 45) do={ :error "Managed baseline mismatch" }
    /import file-name=native-state-check-lab.rsc
    :local fid [/file find where name="m365-native-live-feed.json"]
    :if ([:len $fid] != 1) do={ :error "Missing baseline feed" }
    :local source [/file get [:pick $fid 0] contents]
    :local stage do={
        :local ownerTag "M365-NATIVE-TRANSITION-TEST"
        :local listBase "M365_NATIVE_TRANSITION_TEST_"
        :local denied {{"lo"=0;"hi"=16777215};{"lo"=167772160;"hi"=184549375};{"lo"=1681915904;"hi"=1686110207};{"lo"=2130706432;"hi"=2147483647};{"lo"=2851995648;"hi"=2852061183};{"lo"=2886729728;"hi"=2887778303};{"lo"=3221225472;"hi"=3221225727};{"lo"=3221225984;"hi"=3221226239};{"lo"=3227017984;"hi"=3227018239};{"lo"=3232235520;"hi"=3232301055};{"lo"=3323068416;"hi"=3323199487};{"lo"=3325256704;"hi"=3325256959};{"lo"=3405803776;"hi"=3405804031};{"lo"=3758096384;"hi"=4026531839};{"lo"=4026531840;"hi"=4294967295}}
        :local raw $1
        :local replacement $2
        :local replacedCount 0
        :if (($replacement != "10.0.0.0/8") && ($replacement != "13.107.18.10/31")) do={ :error "Unexpected fixture replacement" }
        :local bytes [:len $raw]
        :if (($bytes < 2) || ($bytes > 58000)) do={ :error "Unsupported snapshot size" }
        :local records [:deserialize from=json value=$raw options=json.no-string-conversion]
        :if (([:typeof $records] != "array") || ([:len $records] = 0)) do={ :error "Invalid snapshot" }
        :local ids [:toarray ""]
        :local seen [:toarray ""]
        :local counts {"Exchange_TCP80"=0;"Exchange_TCP443"=0;"Common_TCP80"=0;"Common_TCP443"=0}
        :local requiredCount 0
        :local candidates [:toarray ""]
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
                # Mutate only decoded IP-array elements, including repeated references.
                # The original catalog and manifest are never written.
                :local ips ($row->"ips")
                :if ([:typeof $ips] = "array") do={
                    :foreach idx,net in=$ips do={
                        :if ($net = "13.107.6.152/31") do={
                            :set ($ips->$idx) $replacement
                            :set replacedCount ($replacedCount + 1)
                        }
                    }
                    :set ($row->"ips") $ips
                }
                :foreach net in=($row->"ips") do={
                    :local addr [:tostr $net]
                    :if ([:typeof [:find $addr ":"]] = "num") do={
                        :set ipv6Count ($ipv6Count + 1)
                    } else={
                        :if (!($addr ~ "^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+/[0-9]+\$")) do={ :error "Unexpected IPv4 representation" }
                        :local slash [:find $addr "/"]
                        :local ipText [:pick $addr 0 $slash]
                        :local bits [:tonum [:pick $addr ($slash + 1) [:len $addr]]]
                        :local ipVal [:toip $ipText]
                        :if (([:typeof $ipVal] != "ip") || ([:tostr $ipVal] != $ipText) || ([:typeof $bits] != "num") || ($bits < 8) || ($bits > 32)) do={ :error "Invalid IPv4 prefix" }
                        :if (($ipText . "/" . $bits) != $addr) do={ :error "Noncanonical prefix" }
                        :local octets [:toarray ""]
                        :local startAt 0
                        :local ipNum 0
                        :for idx from=1 to=4 do={
                            :local endAt [:find $ipText "." $startAt]
                            :if ($idx = 4) do={ :set endAt [:len $ipText] }
                            :local oct [:tonum [:pick $ipText $startAt $endAt]]
                            :if (([:typeof $oct] != "num") || ($oct < 0) || ($oct > 255)) do={ :error "Invalid octet" }
                            :set ipNum (($ipNum * 256) + $oct)
                            :set startAt ($endAt + 1)
                        }
                        :local span (1 << (32 - $bits))
                        :if (($ipNum % $span) != 0) do={ :error "Host bits set" }
                        :local lastIp ($ipNum + $span - 1)
                        :foreach block in=$denied do={
                            :if (($ipNum <= ($block->"hi")) && ($lastIp >= ($block->"lo"))) do={ :error ("Special-use prefix rejected: " . $addr) }
                        }
                        :if ($bits = 32) do={ :set addr $ipText }
                        :foreach proto in={"TCP80";"TCP443"} do={
                            :if ((($proto = "TCP80") && $allow80) || (($proto = "TCP443") && $allow443)) do={
                                :local group ($area . "_" . $proto)
                                :local key ($group . ":" . $addr)
                                :if (($seen->$key) != true) do={
                                    :set ($seen->$key) true
                                    :set ($candidates->$key) {"group"=$group;"addr"=$addr}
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
        :if (([:len $records] > 500) || ($total > 1000)) do={ :error "Candidate exceeds lab bounds" }
        :foreach group,count in=$counts do={
            :if ($count < 1) do={ :error ("Empty expected group: " . $group) }
        }
        :if ($replacedCount < 1) do={ :error "Fixture prefix not found in required IP arrays" }
        :put ("FIXTURE REPLACEMENTS=" . $replacedCount)
        :if ($total != 43) do={ :error "Unexpected synthetic candidate count" }
        # Check every existing entry in the four reserved namespaces before any writes.
        :foreach group,count in=$counts do={
            :local listName ($listBase . $group)
            :foreach entryId in=[/ip firewall address-list find where list=$listName] do={
                :local addrText [:tostr [/ip firewall address-list get $entryId address]]
                :local oldKey ($group . ":" . $addrText)
                :if (([/ip firewall address-list get $entryId comment] != $ownerTag) || ([/ip firewall address-list get $entryId dynamic]) || ([/ip firewall address-list get $entryId disabled]) || (($seen->$oldKey) != true)) do={ :error "Stage namespace collision or unexpected row" }
                :if ([:len [/ip firewall address-list find where list=$listName and address=$addrText]] != 1) do={ :error "Duplicate existing stage row" }
            }
        }
        :local newIds [:toarray ""]
        :local existingCount 0
        :onerror err in={
            :foreach key,candidate in=$candidates do={
                :local listName ($listBase . ($candidate->"group"))
                :local addrText ($candidate->"addr")
                :if ([:len [/ip firewall address-list find where list=$listName and address=$addrText]] = 0) do={
                    :local newId [/ip firewall address-list add list=$listName address=$addrText comment=$ownerTag]
                    :set newIds ($newIds, $newId)
                } else={ :set existingCount ($existingCount + 1) }
            }
            :if (([:len $newIds] + $existingCount) != $total) do={ :error "Stage count mismatch" }
        } do={
            :foreach newId in=$newIds do={
                :do { /ip firewall address-list remove $newId } on-error={ :put "COMPENSATION FAILED - inspect stage" }
            }
            :error ("Stage failed: " . $err)
        }
        :put ("STAGE COMPLETE added=" . [:len $newIds] . " existing=" . $existingCount . " total=" . $total)
        :local matched 0
        :foreach group,count in=$counts do={
            :local listName ($listBase . $group)
            :local rows [/ip firewall address-list find where list=$listName]
            :if ([:len $rows] != $count) do={ :error "Candidate count mismatch" }
            :foreach row in=$rows do={
                :local addrText [:tostr [/ip firewall address-list get $row address]]
                :local oldKey ($group . ":" . $addrText)
                :if (([/ip firewall address-list get $row comment] != $ownerTag) || ([/ip firewall address-list get $row dynamic]) || ([/ip firewall address-list get $row disabled]) || (($seen->$oldKey) != true)) do={ :error "Candidate membership mismatch" }
                :if ([:len [/ip firewall address-list find where list=$listName and address=$addrText]] != 1) do={ :error "Candidate duplicate" }
                :set matched ($matched + 1)
            }
        }
        :if ($matched != $total) do={ :error "Candidate total mismatch" }
        :return {"added"=[:len $newIds];"existing"=$existingCount;"total"=$matched}
    }
    :local failed false
    :onerror err in={
        :local rejected false
        :onerror bad in={
            :local ignored [$stage $source "10.0.0.0/8"]
        } do={
            :put ("EXPECTED REJECTION: " . $bad)
            :if ([:typeof [:find [:tostr $bad] "Special-use prefix rejected: 10.0.0.0/8"]] = "num") do={ :set rejected true }
        }
        :if ((!$rejected) || ([:len [/ip firewall address-list find where list~"^M365_NATIVE_TRANSITION_TEST_"]] != 0)) do={ :error "Invalid feed rejection failed" }
        :put "PASS INVALID_CANDIDATE_NO_WRITE"
        :local first [$stage $source "13.107.18.10/31"]
        :if ((($first->"added") != 43) || (($first->"existing") != 0) || (($first->"total") != 43)) do={ :error "First stage mismatch" }
        :put "PASS SYNTHETIC_CANDIDATE added=43"
        :local again [$stage $source "13.107.18.10/31"]
        :if ((($again->"added") != 0) || (($again->"existing") != 43) || (($again->"total") != 43)) do={ :error "Repeat stage mismatch" }
        :put "PASS CANDIDATE_IDEMPOTENCE"
        /import file-name=native-state-check-lab.rsc
        :put "PASS BASELINE_PRESERVED"
    } do={
        :put ("TRANSITION TEST ERROR: " . $err)
        :set failed true
    }
    :foreach group in={"Exchange_TCP80";"Exchange_TCP443";"Common_TCP80";"Common_TCP443"} do={
        :local listName ("M365_NATIVE_TRANSITION_TEST_" . $group)
        :local ids [/ip firewall address-list find where list=$listName and comment="M365-NATIVE-TRANSITION-TEST" and dynamic=no]
        :if ([:len $ids] > 0) do={ /ip firewall address-list remove $ids }
    }
    :if ([:len [/ip firewall address-list find where list~"^M365_NATIVE_TRANSITION_TEST_"]] != 0) do={ :error "Residual candidate entries" }
    /import file-name=native-state-check-lab.rsc
    :if ([:len [/ip firewall address-list find where comment=$managedTag]] != 45) do={ :error "Managed count changed" }
    :if ($failed) do={ :error "Transition rehearsal incomplete; owned candidate cleaned" }
    :put "PASS SCOPED_CANDIDATE_CLEANUP"
    :put "TRANSITION REHEARSAL PASS 5/5"
}
