# Read-only Microsoft 365 API probe for RouterOS 7.
# Replace placeholder with a persistent, unique UUID before use.
{
    :local clientId "REPLACE-WITH-YOUR-UUID"
    :if ($clientId = "REPLACE-WITH-YOUR-UUID") do={ :error "Configure client UUID" }
    :local base "https://endpoints.office.com"
    :local versionUrl ($base . "/version/worldwide?clientrequestid=" . $clientId)
    :local endpointsUrl ($base . "/endpoints/worldwide?ServiceAreas=Exchange&ClientRequestId=" . $clientId)
    :onerror err in={
        :local v [/tool fetch url=$versionUrl check-certificate=yes output=user as-value]
        :local metadata [:deserialize from=json value=($v->"data")]
        :local version ($metadata->"latest")
        :if ([:len $version] != 10) do={ :error "Invalid version" }
        :put ("VERSION: " . $version)
        :local response [/tool fetch url=$endpointsUrl check-certificate=yes output=user as-value]
        :local raw ($response->"data")
        :local records [:deserialize from=json value=$raw]
        :if ([:len $records] = 0) do={ :error "Empty endpoint response" }
        :put ("BYTES: " . [:len $raw])
        :put ("RECORDS: " . [:len $records])
        :foreach record in=$records do={
            :put ("ID: " . ($record->"id") . " SERVICE: " . ($record->"serviceArea") . " REQUIRED: " . ($record->"required") . " CATEGORY: " . ($record->"category"))
            :put ("TCP: " . ($record->"tcpPorts") . " UDP: " . ($record->"udpPorts"))
            :foreach address in=($record->"ips") do={ :put ("IP: " . $address) }
            :foreach domain in=($record->"urls") do={ :put ("URL: " . $domain) }
        }
        :put "SUCCESS - no configuration changes"
    } do={ :put ("ERROR: " . $err) }
}
