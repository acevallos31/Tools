# Isolated permission experiment; no file content is logged or changed.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected one lab NIC" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/system scheduler find where name~"^m365-native-integrity-lab" and disabled=no]] != 0) do={ :error "Previous integrity scheduler active" }
    :if ([:len [/system scheduler find where name~"^m365-native-perm-lab-"]] != 0) do={ :error "Previous permission probes exist; inspect before retry" }
    /import file-name=native-state-check-chunk-lab.rsc
    /system scheduler add name="m365-native-perm-lab-base" comment="M365-NATIVE-PERM-LAB" interval=15s start-date=[/system clock get date] start-time=[/system clock get time] policy=ftp,read,write,test on-event={
        :local sid [/system scheduler find where name="m365-native-perm-lab-base" and comment="M365-NATIVE-PERM-LAB"]
        :if ([:len $sid] != 1) do={ :error "Unexpected scheduler ownership" }
        :local labelArg "base"
        :onerror err in={
            :if ([/system identity get name] != "CHR-LAB") do={ :error "Unexpected router identity" }
            :local fileIds [/file find where name="m365-native-live-feed.json"]
            :if ([:len $fileIds] != 1) do={ :error "Catalog missing" }
            :local fid [:pick $fileIds 0]
            :local expected [/file get $fid size]
            :local raw [/file get $fid contents]
            :log info ("M365-PERM-LAB " . $labelArg . " CONTENTS expected=" . $expected . " actual=" . [:len $raw] . " type=" . [:typeof $raw])
            :local chunkOk false
            :onerror readErr in={
                :local result [/file read file="m365-native-live-feed.json" offset=0 chunk-size=4096 as-value]
                :local piece ($result->"data")
                :log info ("M365-PERM-LAB " . $labelArg . " CHUNK actual=" . [:len $piece] . " type=" . [:typeof $piece])
                :if (([:typeof $piece] = "str") && ([:len $piece] = 4096)) do={ :set chunkOk true }
            } do={ :log warning ("M365-PERM-LAB " . $labelArg . " CHUNK FAIL " . $readErr) }
            :if ($chunkOk) do={
                /import file-name=native-state-check-chunk-lab.rsc
                :log info ("M365-PERM-LAB " . $labelArg . " INTEGRITY PASS")
            } else={
                :log warning ("M365-PERM-LAB " . $labelArg . " INTEGRITY NOT TESTED")
            }
        } do={ :log error ("M365-PERM-LAB " . $labelArg . " FAIL " . $err) }
        /system scheduler disable $sid
        :log info ("M365-PERM-LAB " . $labelArg . " STOPPED")
    }
    /system scheduler add name="m365-native-perm-lab-sensitive" comment="M365-NATIVE-PERM-LAB" interval=15s start-date=[/system clock get date] start-time=[/system clock get time] policy=ftp,read,write,test,sensitive on-event={
        :local sid [/system scheduler find where name="m365-native-perm-lab-sensitive" and comment="M365-NATIVE-PERM-LAB"]
        :if ([:len $sid] != 1) do={ :error "Unexpected scheduler ownership" }
        :local labelArg "sensitive"
        :onerror err in={
            :if ([/system identity get name] != "CHR-LAB") do={ :error "Unexpected router identity" }
            :local fileIds [/file find where name="m365-native-live-feed.json"]
            :if ([:len $fileIds] != 1) do={ :error "Catalog missing" }
            :local fid [:pick $fileIds 0]
            :local expected [/file get $fid size]
            :local raw [/file get $fid contents]
            :log info ("M365-PERM-LAB " . $labelArg . " CONTENTS expected=" . $expected . " actual=" . [:len $raw] . " type=" . [:typeof $raw])
            :local chunkOk false
            :onerror readErr in={
                :local result [/file read file="m365-native-live-feed.json" offset=0 chunk-size=4096 as-value]
                :local piece ($result->"data")
                :log info ("M365-PERM-LAB " . $labelArg . " CHUNK actual=" . [:len $piece] . " type=" . [:typeof $piece])
                :if (([:typeof $piece] = "str") && ([:len $piece] = 4096)) do={ :set chunkOk true }
            } do={ :log warning ("M365-PERM-LAB " . $labelArg . " CHUNK FAIL " . $readErr) }
            :if ($chunkOk) do={
                /import file-name=native-state-check-chunk-lab.rsc
                :log info ("M365-PERM-LAB " . $labelArg . " INTEGRITY PASS")
            } else={
                :log warning ("M365-PERM-LAB " . $labelArg . " INTEGRITY NOT TESTED")
            }
        } do={ :log error ("M365-PERM-LAB " . $labelArg . " FAIL " . $err) }
        /system scheduler disable $sid
        :log info ("M365-PERM-LAB " . $labelArg . " STOPPED")
    }
    /system scheduler add name="m365-native-perm-lab-policy" comment="M365-NATIVE-PERM-LAB" interval=15s start-date=[/system clock get date] start-time=[/system clock get time] policy=ftp,read,write,test,policy on-event={
        :local sid [/system scheduler find where name="m365-native-perm-lab-policy" and comment="M365-NATIVE-PERM-LAB"]
        :if ([:len $sid] != 1) do={ :error "Unexpected scheduler ownership" }
        :local labelArg "policy"
        :onerror err in={
            :if ([/system identity get name] != "CHR-LAB") do={ :error "Unexpected router identity" }
            :local fileIds [/file find where name="m365-native-live-feed.json"]
            :if ([:len $fileIds] != 1) do={ :error "Catalog missing" }
            :local fid [:pick $fileIds 0]
            :local expected [/file get $fid size]
            :local raw [/file get $fid contents]
            :log info ("M365-PERM-LAB " . $labelArg . " CONTENTS expected=" . $expected . " actual=" . [:len $raw] . " type=" . [:typeof $raw])
            :local chunkOk false
            :onerror readErr in={
                :local result [/file read file="m365-native-live-feed.json" offset=0 chunk-size=4096 as-value]
                :local piece ($result->"data")
                :log info ("M365-PERM-LAB " . $labelArg . " CHUNK actual=" . [:len $piece] . " type=" . [:typeof $piece])
                :if (([:typeof $piece] = "str") && ([:len $piece] = 4096)) do={ :set chunkOk true }
            } do={ :log warning ("M365-PERM-LAB " . $labelArg . " CHUNK FAIL " . $readErr) }
            :if ($chunkOk) do={
                /import file-name=native-state-check-chunk-lab.rsc
                :log info ("M365-PERM-LAB " . $labelArg . " INTEGRITY PASS")
            } else={
                :log warning ("M365-PERM-LAB " . $labelArg . " INTEGRITY NOT TESTED")
            }
        } do={ :log error ("M365-PERM-LAB " . $labelArg . " FAIL " . $err) }
        /system scheduler disable $sid
        :log info ("M365-PERM-LAB " . $labelArg . " STOPPED")
    }
    /system scheduler add name="m365-native-perm-lab-both" comment="M365-NATIVE-PERM-LAB" interval=15s start-date=[/system clock get date] start-time=[/system clock get time] policy=ftp,read,write,test,sensitive,policy on-event={
        :local sid [/system scheduler find where name="m365-native-perm-lab-both" and comment="M365-NATIVE-PERM-LAB"]
        :if ([:len $sid] != 1) do={ :error "Unexpected scheduler ownership" }
        :local labelArg "both"
        :onerror err in={
            :if ([/system identity get name] != "CHR-LAB") do={ :error "Unexpected router identity" }
            :local fileIds [/file find where name="m365-native-live-feed.json"]
            :if ([:len $fileIds] != 1) do={ :error "Catalog missing" }
            :local fid [:pick $fileIds 0]
            :local expected [/file get $fid size]
            :local raw [/file get $fid contents]
            :log info ("M365-PERM-LAB " . $labelArg . " CONTENTS expected=" . $expected . " actual=" . [:len $raw] . " type=" . [:typeof $raw])
            :local chunkOk false
            :onerror readErr in={
                :local result [/file read file="m365-native-live-feed.json" offset=0 chunk-size=4096 as-value]
                :local piece ($result->"data")
                :log info ("M365-PERM-LAB " . $labelArg . " CHUNK actual=" . [:len $piece] . " type=" . [:typeof $piece])
                :if (([:typeof $piece] = "str") && ([:len $piece] = 4096)) do={ :set chunkOk true }
            } do={ :log warning ("M365-PERM-LAB " . $labelArg . " CHUNK FAIL " . $readErr) }
            :if ($chunkOk) do={
                /import file-name=native-state-check-chunk-lab.rsc
                :log info ("M365-PERM-LAB " . $labelArg . " INTEGRITY PASS")
            } else={
                :log warning ("M365-PERM-LAB " . $labelArg . " INTEGRITY NOT TESTED")
            }
        } do={ :log error ("M365-PERM-LAB " . $labelArg . " FAIL " . $err) }
        /system scheduler disable $sid
        :log info ("M365-PERM-LAB " . $labelArg . " STOPPED")
    }
    :put "Four bounded permission probes installed; each disables itself after first run."
    :put "No external requests, catalog writes or firewall changes."
}
