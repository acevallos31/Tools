# Microsoft 365 supplemental FQDN list - v0.1.0
# RouterOS 7. Run from terminal or import after review.
# Default: preview only. Set applyChanges to true to add entries.
{
    :local applyChanges false
    :local listName "APP_MICROSOFT365"
    :local tag "M365-TOOLS-FQDN-v0.1"
    :local hosts {"browser.pipe.aria.microsoft.com";"browser.events.data.microsoft.com";"res.public.onecdn.static.microsoft";"res-1.public.onecdn.static.microsoft";"res.cdn.office.net";"res-1.cdn.office.net";"substrate.office.com"}
    :foreach host in=$hosts do={
        :local existing [/ip firewall address-list find where list=$listName and address=$host and dynamic=no]
        :if ([:len $existing] > 0) do={
            :put ("EXISTS: " . $host)
        } else={
            :if ($applyChanges = true) do={
                :do {
                    /ip firewall address-list add list=$listName address=$host comment=$tag
                    :put ("ADDED: " . $host)
                } on-error={
                    :put ("ERROR: " . $host)
                }
            } else={
                :put ("WOULD ADD: " . $host)
            }
        }
    }
    :put "Review DNS resolution and test from the client."
}
