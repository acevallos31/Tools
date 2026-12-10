# Controlled negative state tests. Isolated CHR only, no active policy references.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected single lab NIC" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/ip firewall filter find where comment!="M365-NATIVE-TEST-GUARD"]] != 0) do={ :error "Unexpected filter policy; stop" }
    :if (([:len [/ip firewall raw find]] != 0) || ([:len [/ip firewall mangle find]] != 0) || ([:len [/ip firewall nat find]] != 0)) do={ :error "Unexpected raw/mangle/NAT rules; stop" }
    :local listName "M365_NATIVE_STAGE_2026113000_Exchange_TCP80"
    :local addr "13.107.6.152/31"
    :local tag "M365-NATIVE-STAGE:2026113000"
    :local managedTag "M365TOOLS:CHR:2026113000:API"
    :if ([:len [/ip firewall address-list find where comment=$managedTag]] != 45) do={ :error "Unexpected managed API baseline" }
    :local ver [/file find where name="m365-native-reviewed-version.txt"]
    :if ([:len $ver] != 1) do={ :error "Missing reviewed version" }
    :if ([/file get [:pick $ver 0] contents] != "2026113000") do={ :error "Unexpected reviewed version" }
    :local matches [/ip firewall address-list find where list=$listName and address=$addr and comment=$tag and disabled=no and dynamic=no]
    :if ([:len $matches] != 1) do={ :error "Expected one enabled owned test row" }
    :local rowId [:pick $matches 0]
    :put "===== BASELINE ====="
    /import file-name=native-state-check-lab.rsc
    :local failed false
    :local disabledCaught false
    :local missingCaught false
    :onerror err in={
        :put "===== DISABLED ROW ====="
        /ip firewall address-list disable $rowId
        :onerror checkErr in={
            /import file-name=native-state-check-lab.rsc
        } do={
            :put ("EXPECTED REJECTION: " . $checkErr)
            :if ([:typeof [:find [:tostr $checkErr] "REPAIR_REQUIRED unexpected row"]] = "num") do={ :set disabledCaught true }
        }
        /ip firewall address-list enable $rowId
        :if (!$disabledCaught) do={ :error "Expected disabled-row rejection not established" }
        /import file-name=native-state-check-lab.rsc
        :put "PASS DISABLED_ROW"
        :put "===== MISSING ROW ====="
        /ip firewall address-list remove $rowId
        :onerror checkErr in={
            /import file-name=native-state-check-lab.rsc
        } do={
            :put ("EXPECTED REJECTION: " . $checkErr)
            :if ([:typeof [:find [:tostr $checkErr] "REPAIR_REQUIRED count mismatch"]] = "num") do={ :set missingCaught true }
        }
        :if (!$missingCaught) do={ :error "Expected missing-row rejection not established" }
        :put "===== REPAIR FROM REVIEWED CANDIDATE ====="
        /import file-name=native-reviewed-stage-lab.rsc
        /import file-name=native-state-check-lab.rsc
        :put "PASS MISSING_ROW_AND_REPAIR"
    } do={
        :put ("TEST ERROR: " . $err)
        :set failed true
    }
    # Restore only the exact selected owned row if needed, even on caught failure.
    :local remaining [/ip firewall address-list find where list=$listName and address=$addr]
    :if ([:len $remaining] = 0) do={
        /ip firewall address-list add list=$listName address=$addr comment=$tag
        :put "RESTORED missing test row"
    } else={
        :if ([:len $remaining] != 1) do={ :error "Unexpected duplicate; inspect manually" }
        :local restored [:pick $remaining 0]
        :if (([/ip firewall address-list get $restored comment] != $tag) || ([/ip firewall address-list get $restored dynamic])) do={ :error "Unexpected ownership; inspect manually" }
        :if ([/ip firewall address-list get $restored disabled]) do={ /ip firewall address-list enable $restored }
    }
    :put "===== FINAL INTEGRITY ====="
    /import file-name=native-state-check-lab.rsc
    :if ([:len [/ip firewall address-list find where comment=$managedTag]] != 45) do={ :error "Managed API count changed" }
    :put "MANAGED API=45"
    :if ($failed) do={ :error "Negative test incomplete; selected row restored and baseline verified" }
    :put "NEGATIVE STATE TEST PASS 2/2"
}
