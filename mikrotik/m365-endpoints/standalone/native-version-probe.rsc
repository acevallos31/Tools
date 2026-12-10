# Read-only live API version probe. Run only after approved lab egress exists.
# Create m365-native-client-id.txt containing a unique UUID, no trailing newline.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :if ([:len [/ip address find where address="192.168.250.1/29" and interface="ether1"]] != 1) do={ :error "Unexpected lab address" }
    :if ([:len [/ip route find where dst-address="0.0.0.0/0"]] != 0) do={ :error "Default route not permitted for this probe" }
    :local idFile [/file find where name="m365-native-client-id.txt"]
    :if ([:len $idFile] != 1) do={ :error "Configure persistent unique client UUID file" }
    :local clientId [/file get [:pick $idFile 0] contents]
    :if (([:len $clientId] != 36) || (!($clientId ~ "^[0-9a-fA-F]+-[0-9a-fA-F]+-[0-9a-fA-F]+-[0-9a-fA-F]+-[0-9a-fA-F]+\$"))) do={ :error "Invalid client UUID" }
    :if (([:pick $clientId 8 9] != "-") || ([:pick $clientId 13 14] != "-") || ([:pick $clientId 18 19] != "-") || ([:pick $clientId 23 24] != "-")) do={ :error "Invalid UUID structure" }
    :local url ("https://endpoints.office.com/version/worldwide?ClientRequestId=" . $clientId)
    :local response [/tool fetch url=$url ip-type=ipv4 src-address=192.168.250.1 check-certificate=yes http-max-redirect-count=0 idle-timeout=15s output=user as-value]
    :if (($response->"status") != "finished") do={ :error "Fetch failed" }
    :local raw ($response->"data")
    :if (([:len $raw] < 2) || ([:len $raw] > 4096)) do={ :error "Invalid version response length" }
    :local meta [:deserialize from=json value=$raw options=json.no-string-conversion]
    :if ([:typeof ($meta->"instance")] = "nil") do={
        :if ([:len $meta] != 1) do={ :error "Unexpected version array" }
        :set meta [:pick $meta 0]
    }
    :if ((($meta->"instance") != "Worldwide") && (($meta->"instance") != "worldwide")) do={ :error "Unexpected API instance" }
    :local version [:tostr ($meta->"latest")]
    :if (([:len $version] != 10) || (!($version ~ "^[0-9]+\$"))) do={ :error "Invalid version number" }
    :put ("LIVE API VERSION=" . $version . " BYTES=" . [:len $raw])
    :put "VERSION PROBE COMPLETE - no address-list or routing changes"
}
