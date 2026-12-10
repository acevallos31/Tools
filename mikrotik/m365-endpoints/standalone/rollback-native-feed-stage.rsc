# Remove only this laboratory snapshot's four owned staging lists.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :local ownerTag "M365-NATIVE-STAGE:2026113000"
    :local total 0
    :foreach group in={"Exchange_TCP80";"Exchange_TCP443";"Common_TCP80";"Common_TCP443"} do={
        :local listName ("M365_NATIVE_STAGE_2026113000_" . $group)
        :local ids [/ip firewall address-list find where list=$listName and comment=$ownerTag and dynamic=no]
        :set total ($total + [:len $ids])
        :if ([:len $ids] > 0) do={ /ip firewall address-list remove $ids }
    }
    :put ("REMOVED=" . $total)
}
