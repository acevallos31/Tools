# STANDALONE native DNS proof of concept. Dedicated isolated CHR only.
# This script does NOT enable recursive DNS or change upstream defaults.
# The upstream serves synthetic TEST-NET addresses, not actual M365.
{
    :local upstream "192.168.250.2"
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected management address" }
    :if ([:len [/interface ethernet find]] != 1) do={ :error "Expected single isolated Ethernet" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Unexpected default route" }
    :if ([:len [/ip dns static find where name="exact.m365-lab.test"]] = 0) do={
        /ip dns static add name=exact.m365-lab.test type=FWD forward-to=$upstream address-list=M365_NATIVE_TEST_EXACT comment="M365-NATIVE-TEST"
    }
    :if ([:len [/ip dns static find where name="alias.m365-lab.test"]] = 0) do={
        /ip dns static add name=alias.m365-lab.test type=FWD forward-to=$upstream address-list=M365_NATIVE_TEST_ALIAS comment="M365-NATIVE-TEST"
    }
    :if ([:len [/ip dns static find where name="suffix.m365-lab.test"]] = 0) do={
        /ip dns static add name=suffix.m365-lab.test type=FWD forward-to=$upstream match-subdomain=yes address-list=M365_NATIVE_TEST_SUFFIX comment="M365-NATIVE-TEST"
    }
    /ip dns static print detail where comment="M365-NATIVE-TEST"
}
