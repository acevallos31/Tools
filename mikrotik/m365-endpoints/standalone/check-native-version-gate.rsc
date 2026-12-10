# Pure native version-decision regression tests. No network or configuration writes.
{
    :if ([/system identity get name] != "CHR-LAB") do={ :error "Isolated CHR-LAB required" }
    :local decide do={
        :local localVersion $1
        :local remoteVersion $2
        :local integrityOk $3
        :if (([:typeof $remoteVersion] != "str") || ([:len $remoteVersion] != 10) || (!($remoteVersion ~ "^[0-9]+\$"))) do={ :return "REJECT_REMOTE" }
        :if ($localVersion = "") do={ :return "BOOTSTRAP" }
        :if (([:typeof $localVersion] != "str") || ([:len $localVersion] != 10) || (!($localVersion ~ "^[0-9]+\$"))) do={ :return "REJECT_LOCAL" }
        :local oldNumber [:tonum $localVersion]
        :local newNumber [:tonum $remoteVersion]
        :if ($newNumber < $oldNumber) do={ :return "REJECT_DOWNGRADE" }
        :if (!$integrityOk) do={ :return "REPAIR_REQUIRED" }
        :if ($newNumber = $oldNumber) do={ :return "UNCHANGED" }
        :return "DOWNLOAD_CANDIDATE"
    }
    :local tests {{"old"="";"new"="2026113000";"ok"=false;"want"="BOOTSTRAP"};{"old"="2026113000";"new"="2026113000";"ok"=true;"want"="UNCHANGED"};{"old"="2026113000";"new"="2026120100";"ok"=true;"want"="DOWNLOAD_CANDIDATE"};{"old"="2026113000";"new"="2026112900";"ok"=true;"want"="REJECT_DOWNGRADE"};{"old"="2026113000";"new"="bad";"ok"=true;"want"="REJECT_REMOTE"};{"old"="bad";"new"="2026113000";"ok"=true;"want"="REJECT_LOCAL"};{"old"="2026113000";"new"="2026113000";"ok"=false;"want"="REPAIR_REQUIRED"};{"old"="2026113000";"new"="2026120100";"ok"=false;"want"="REPAIR_REQUIRED"}}
    :local passed 0
    :foreach test in=$tests do={
        :local actual [$decide ($test->"old") ($test->"new") ($test->"ok")]
        :put ("EXPECTED=" . ($test->"want") . " ACTUAL=" . $actual)
        :if ($actual != ($test->"want")) do={ :error "Version gate mismatch" }
        :set passed ($passed + 1)
    }
    :put ("VERSION GATE PASS " . $passed . "/" . [:len $tests])
}
