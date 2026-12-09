# Enable lab-only client DNS with guard rules. Run after native-dns-lab.rsc.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected single isolated Ethernet" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([/ip dns get allow-remote-requests]) do={ :error "DNS already enabled; inspect before proceeding" }
    :if ([:len [/ip dns static find where comment="M365-NATIVE-TEST"]] != 3) do={ :error "Missing fixture DNS records" }
    :if ([:len [/ip firewall filter find where comment="M365-NATIVE-TEST-GUARD"]] != 0) do={ :error "Existing guard rules; inspect before proceeding" }
    :if ([:len [/ipv6 firewall filter find where comment="M365-NATIVE-TEST-GUARD"]] != 0) do={ :error "Existing IPv6 guard rules; inspect before proceeding" }
    :foreach proto in={"udp";"tcp"} do={
        /ip firewall filter add chain=input protocol=$proto dst-port=53 src-address=!192.168.250.2/32 action=drop comment="M365-NATIVE-TEST-GUARD"
        :local v4 [/ip firewall filter find where comment="M365-NATIVE-TEST-GUARD" and protocol=$proto]
        :local first4 [:pick [/ip firewall filter find where dynamic=no] 0]
        :if ([:pick $v4 0] != $first4) do={ /ip firewall filter move numbers=$v4 destination=$first4 }
        /ipv6 firewall filter add chain=input protocol=$proto dst-port=53 action=drop comment="M365-NATIVE-TEST-GUARD"
        :local v6 [/ipv6 firewall filter find where comment="M365-NATIVE-TEST-GUARD" and protocol=$proto]
        :local first6 [:pick [/ipv6 firewall filter find where dynamic=no] 0]
        :if ([:pick $v6 0] != $first6) do={ /ipv6 firewall filter move numbers=$v6 destination=$first6 }
    }
    /ip dns set allow-remote-requests=yes
    /ip dns print
}
