# Isolated lab only: bounded scheduled integrity checks. No endpoint or policy writes.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/system scheduler find where name="m365-native-integrity-lab" and disabled=no]] != 0) do={ :error "Prior lab scheduler still active" }
    :local name "m365-native-integrity-lab-v2"
    :if ([:len [/system scheduler find where name=$name]] != 0) do={ :error "Existing lab scheduler; inspect first" }
    /import file-name=native-state-check-lab.rsc
    /system scheduler add name=$name interval=15s start-date=[/system clock get date] start-time=[/system clock get time] policy=ftp,read,write,test on-event={
        :local name "m365-native-integrity-lab-v2"
        :local sid [/system scheduler find where name=$name and comment="M365-NATIVE-SCHEDULER-LAB-V2"]
        :if ([:len $sid] != 1) do={ :error "Unexpected scheduler ownership" }
        :if ([/system identity get name] != "CHR-LAB") do={
            /system scheduler disable $sid
            :error "Unexpected identity"
        }
        :local count [/system scheduler get $sid run-count]
        :onerror err in={
            :local fileId [/file find where name="m365-native-live-feed.json"]
            :if ([:len $fileId] != 1) do={ :error "Catalog missing" }
            :local fid [:pick $fileId 0]
            :local raw [/file get $fid contents]
            :log info ("M365-NATIVE-LAB-V2 READ expected=" . [/file get $fid size] . " actual=" . [:len $raw] . " type=" . [:typeof $raw])
            /import file-name=native-state-check-lab.rsc
            :log info ("M365-NATIVE-LAB-V2 INTEGRITY PASS run=" . $count)
        } do={
            :log error ("M365-NATIVE-LAB-V2 INTEGRITY FAIL run=" . $count . " " . $err)
            /system scheduler disable $sid
            :error "Integrity check failed"
        }
        :if ($count >= 3) do={
            /system scheduler disable $sid
            :log info "M365-NATIVE-LAB-V2 SCHEDULER STOPPED"
        }
    } comment="M365-NATIVE-SCHEDULER-LAB-V2"
    :put "LAB SCHEDULER INSTALLED: 15s interval, stops after 3 runs or first error"
    :put "No API queries, no address-list changes."
}
