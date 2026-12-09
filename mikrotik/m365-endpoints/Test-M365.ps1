# Microsoft 365 HTTPS diagnostics. No configuration changes.
param(
    [string]$DnsServer = "",
    [string[]]$Domains = @(
        "outlook.cloud.microsoft",
        "res.public.onecdn.static.microsoft",
        "browser.pipe.aria.microsoft.com",
        "browser.events.data.microsoft.com"
    )
)
foreach ($domain in $Domains) {
    Write-Host "`n===== $domain ====="
    $params = @{ Name = $domain; Type = "A"; DnsOnly = $true; ErrorAction = "Stop" }
    if ($DnsServer) { $params.Server = $DnsServer }
    try {
        $ips = @(Resolve-DnsName @params | Where-Object IPAddress | Select-Object -ExpandProperty IPAddress -Unique)
        if (!$ips.Count) { Write-Host "NO A RECORDS"; continue }
        foreach ($ip in $ips) {
            Write-Host "IPv4: $ip"
            curl.exe -4 -sS -I --connect-timeout 3 --max-time 8 --resolve "${domain}:443:${ip}" "https://$domain/"
            if ($LASTEXITCODE -eq 0) { Write-Host "HTTPS: REACHED" } else { Write-Host "HTTPS: FAILED ($LASTEXITCODE)" }
        }
    } catch { Write-Warning $_.Exception.Message }
}
