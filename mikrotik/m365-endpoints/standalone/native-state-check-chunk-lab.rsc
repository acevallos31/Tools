# Lab state integrity: reclassify reviewed candidate and verify exact static list membership.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    # Explicit bounded file reads; independent of the optional contents property.
    :local readFile do={
        :local pathArg $1
        :local maxBytes $2
        :local fileIds [/file find where name=$pathArg]
        :if ([:len $fileIds] != 1) do={ :error ("File missing: " . $pathArg) }
        :local fileId [:pick $fileIds 0]
        :local fileSize [/file get $fileId size]
        :if (($fileSize < 1) || ($fileSize > $maxBytes)) do={ :error ("Invalid file size: " . $pathArg) }
        :local offsetBytes 0
        :local assembled ""
        :while ($offsetBytes < $fileSize) do={
            :local requested ($fileSize - $offsetBytes)
            :if ($requested > 4096) do={ :set requested 4096 }
            :local result [/file read file=$pathArg offset=$offsetBytes chunk-size=$requested as-value]
            :local piece ($result->"data")
            :if (([:typeof $piece] != "str") || ([:len $piece] != $requested)) do={ :error ("Chunk read failed file=" . $pathArg . " offset=" . $offsetBytes . " expected=" . $requested . " actual=" . [:len $piece] . " type=" . [:typeof $piece]) }
            :set assembled ($assembled . $piece)
            :set offsetBytes ($offsetBytes + [:len $piece])
        }
        :if (([:len $assembled] != $fileSize) || ([/file get $fileId size] != $fileSize)) do={ :error ("File size changed: " . $pathArg) }
        :return $assembled
    }
    :local versionFile [/file find where name="m365-native-reviewed-version.txt"]
    :if ([:len $versionFile] != 1) do={ :error "Missing explicit reviewed version" }
    :local version [$readFile "m365-native-reviewed-version.txt" 10]
    :if (([:len $version] != 10) || (!($version ~ "^[0-9]+\$"))) do={ :error "Invalid reviewed version" }
    :local ownerTag ("M365-NATIVE-STAGE:" . $version)
    :local listBase ("M365_NATIVE_STAGE_" . $version . "_")
    :local denied {{"lo"=0;"hi"=16777215};{"lo"=167772160;"hi"=184549375};{"lo"=1681915904;"hi"=1686110207};{"lo"=2130706432;"hi"=2147483647};{"lo"=2851995648;"hi"=2852061183};{"lo"=2886729728;"hi"=2887778303};{"lo"=3221225472;"hi"=3221225727};{"lo"=3221225984;"hi"=3221226239};{"lo"=3227017984;"hi"=3227018239};{"lo"=3232235520;"hi"=3232301055};{"lo"=3323068416;"hi"=3323199487};{"lo"=3325256704;"hi"=3325256959};{"lo"=3405803776;"hi"=3405804031};{"lo"=3758096384;"hi"=4026531839};{"lo"=4026531840;"hi"=4294967295}}
    :local files [/file find where name="m365-native-live-feed.json"]
    :if ([:len $files] != 1) do={ :error "Expected one m365-native-live-feed.json file" }
    :local fid [:pick $files 0]
    :local bytes [/file get $fid size]
    :if (($bytes < 2) || ($bytes > 58000)) do={ :error "Unsupported snapshot size" }
    :local raw [$readFile "m365-native-live-feed.json" 58000]
    :if ([:len $raw] != $bytes) do={ :error ("Incomplete snapshot read expected=" . $bytes . " actual=" . [:len $raw] . " type=" . [:typeof $raw]) }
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
    :local matched 0
    :foreach group,count in=$counts do={
        :local listName ($listBase . $group)
        :local rows [/ip firewall address-list find where list=$listName]
        :if ([:len $rows] != $count) do={ :error ("REPAIR_REQUIRED count mismatch: " . $listName) }
        :foreach entryId in=$rows do={
            :local addrText [:tostr [/ip firewall address-list get $entryId address]]
            :local oldKey ($group . ":" . $addrText)
            :if (([/ip firewall address-list get $entryId comment] != $ownerTag) || ([/ip firewall address-list get $entryId dynamic]) || ([/ip firewall address-list get $entryId disabled]) || (($seen->$oldKey) != true)) do={ :error ("REPAIR_REQUIRED unexpected row: " . $oldKey) }
            :if ([:len [/ip firewall address-list find where list=$listName and address=$addrText]] != 1) do={ :error "REPAIR_REQUIRED duplicate row" }
            :set matched ($matched + 1)
        }
    }
    :if ($matched != $total) do={ :error "REPAIR_REQUIRED total mismatch" }
    :local digest [:convert $raw from=raw to=hex transform=sha512]
    :if (([:len $digest] != 128) || (!($digest ~ "^[0-9a-fA-F]+\$"))) do={ :error "Unexpected SHA512 encoding" }
    :local manifest ("M365-NATIVE-STATE-V1:" . $version . ":" . $digest . ":" . $total)
    :local stateName "m365-native-state-lab.txt"
    :local stateFile [/file find where name=$stateName]
    :if ([:len $stateFile] != 1) do={ :error "REPAIR_REQUIRED missing state file" }
    :local storedManifest [$readFile "m365-native-state-lab.txt" 512]
    :if ($storedManifest != $manifest) do={ :error "REPAIR_REQUIRED manifest mismatch" }
    :put ("CHUNK READ PASS bytes=" . [:len $raw])
    :put ("STATE INTEGRITY PASS version=" . $version . " entries=" . $matched)
    :put "Read-only verification; no configuration changes."
}
