# ============================================================================
# run_wave_admin.ps1
#
# CHANGELOG (2026-09-20)  -  Get-ActiveHostIp no longer requires Wi-Fi for
# 2-Device mode:
#   - Previously, 2-Device mode hard-failed ("Wi-Fi is required for 2-device
#     testing...") unless the host PC had an active Wi-Fi adapter, even if
#     Ethernet would have worked fine. That requirement was never actually
#     part of the WAVE test protocol -- the DUT just needs to reach the
#     host's IP on the same LAN, which Ethernet satisfies exactly as well as
#     Wi-Fi (e.g. host on Ethernet, phone DUT on Wi-Fi via a wireless access
#     point bridged onto the same network). The script's own comment
#     claiming "2-device mode genuinely needs the host on Wi-Fi" didn't
#     actually hold up.
#   - Single Device and 2-Device mode now share the same adapter-selection
#     logic: prefer whichever real adapter owns the machine's default route
#     (Ethernet or Wi-Fi, whichever is actually carrying traffic), falling
#     back to the first remaining real adapter. This also fixes the
#     flip-flopping/"confused" host IP selection some users hit when both
#     Ethernet and Wi-Fi were active simultaneously on the host -- the old
#     2-Device path picked the first Wi-Fi-*named* adapter regardless of
#     whether it was the one actually in use, where the default-route check
#     is deterministic.
#   - If 2-Device mode ends up picking a non-Wi-Fi adapter, the script now
#     prints an informational (non-blocking) note reminding you to confirm
#     the DUT can actually reach that IP, rather than silently assuming
#     Wi-Fi and rather than hard-failing when it isn't.
#
# CHANGELOG (2026-09-16)  -  fixes for the "wrong host IP" bug that broke
# encrypted-content (EME) playback on all browsers:
#
#   1. Get-ActiveHostIp rewritten:
#      - Virtual/pseudo adapters (WSL, Hyper-V, VPN, Wi-Fi Direct, loopback)
#        are now excluded from consideration entirely, in every code path.
#        Previously the function's final fallback ("first Up adapter with an
#        IPv4 address") had no such filter, so it could silently return the
#        WSL vEthernet adapter's address (a 172.16.0.0/12 address) instead of
#        the machine's real LAN IP whenever no Wi-Fi adapter matched.
#      - The Wi-Fi-adapter search previously ran unconditionally, before
#        $RequireWifi was ever checked, so a stray "up" Wi-Fi-named virtual
#        adapter (e.g. "Microsoft Wi-Fi Direct Virtual Adapter") could win
#        even during Single Device testing, where Wi-Fi was never asked for.
#        It's now only searched for when $RequireWifi is actually true
#        (2-device mode).
#      - Single Device mode now prefers the adapter that owns the machine's
#        actual default route (via Get-NetRoute), which is a much more
#        reliable signal of "the NIC you're actually using" than adapter
#        enumeration order or name matching.
#   2. New sanity checks added when HTTPS/domain mode is selected:
#      - Confirms config.json actually has an "ssl" block before you spend
#        time debugging a cert that silently fell back to the test-runner's
#        built-in default certificate.
#      - Warns if the entered HTTPS domain doesn't match config.json's
#        browser_host.
#      - Resolves the HTTPS domain (respecting the Windows hosts file, since
#        this script runs on Windows) and warns loudly, with the exact hosts
#        file line to add/fix, if it doesn't currently resolve to the
#        detected host IP. This is the single check that would have caught
#        the whole "host_override silently changed to a WSL IP" saga in
#        seconds instead of days.
#   3. New: Sync-WindowsHostsFromRepoHosts. dpctf-deploy ships "hosts-windows.txt" / "hosts-linux.txt" files
#      at the repo root (~270 lines, the full web-platform-tests-generated
#      domain list -- op*.web-platform.test, www1/www2 combinations, IDNA
#      /punycode hosts, etc.), all listed against 127.0.0.1 as a template.
#      The runbook's original 5-entry manual hosts file only covered a
#      hand-picked subset, so any test that happened to touch a domain
#      outside those 5 would fail to resolve it -- surfacing as a fresh
#      "not secure" / falls-back-to-HTTP failure even after the
#      Get-ActiveHostIp fix. This function now reads the repo's "hosts-windows.txt" file,
#      substitutes the detected host IP for 127.0.0.1 across every entry,
#      and writes the full list into the Windows hosts file automatically
#      (inside a clearly marked, idempotent block -- safe to re-run, and it
#      won't touch anything else already in your hosts file). Runs
#      automatically whenever HTTPS/domain mode is selected.
#      NOTE: if you were previously using the runbook's old hand-typed
#      5-entry block, remove those lines once after upgrading to this
#      script -- they're now redundant with (and could theoretically drift
#      out of sync with) the auto-managed block.
#
# Known separate issues NOT fixed by this script (upstream, in dpctf-tests /
# dpctf-test-runner, not in this deployment tooling):
#   - Intermittent `InvalidStateError: A MediaKeys object is in attaching
#     operation` / "unable to create or initialize key session" during
#     encrypted (cenc) playback tests on Firefox and Edge. This is a
#     timing-sensitive race in the test content's own EME sequencing
#     (creating a key session before the browser has finished resolving
#     HTMLMediaElement.setMediaKeys()'s promise). Confirmed timing-sensitive:
#     toggling DevTools open/closed, and changing network interface
#     (Ethernet vs Wi-Fi), can flip individual runs between pass/fail.
#     Raised with the dpctf dev team directly; a tracking issue has been
#     filed. See the "Known Issues" section of the setup runbook for the
#     full reproduction log.
#   - A specific splice test
#     (restricted-splicing-of-encrypted-content-https__splice_main-cenc_splice_ad-cenc)
#     has its own bug where its reconnection logic sends a TLS handshake to
#     the plain HTTP port (8000) instead of 8443. Pinned at
#     dpctf-tests/dpctf-test-runner tag v4.0.0  -  check upstream for a fix
#     before assuming your deployment is broken.
# ============================================================================

param(
    [string]$WinUser = $env:USERNAME
)

$toolsDir = "C:\Users\$WinUser\test_suite_scripts"
$repoWin  = "C:\Users\$WinUser\dpctf-deploy"
$config   = "$repoWin\config.json"
$repoWsl  = "/mnt/c/Users/$WinUser/dpctf-deploy"
$repoHostsFile = Join-Path $repoWin "hosts-windows.txt"

$singleTemplate = Join-Path $toolsDir "1_Device_Test.md"
$twoTemplate    = Join-Path $toolsDir "2_Device_Test.md"

$singleOutput   = Join-Path $toolsDir "1_Device_Test_CURRENT.md"
$twoOutput      = Join-Path $toolsDir "2_Device_Test_CURRENT.md"

$observationConfigWin = Join-Path $repoWin "observation-config.ini"

# Adapters matching this pattern are never treated as "the real" host adapter,
# in any code path (Wi-Fi search or fallback). Extend this list if you find
# another virtual adapter class causing the same problem.
$script:VirtualAdapterPattern = 'Hyper-V|vEthernet|WSL|Virtual|Loopback|VPN|Direct'

function Write-Section {
    param([string]$Text)
    Write-Host ""
    Write-Host $Text
}

function Write-Warn {
    param([string]$Text)
    Write-Host ""
    Write-Host "WARNING: $Text" -ForegroundColor Yellow
}

function Read-Choice {
    param(
        [string]$Prompt,
        [hashtable]$Accepted
    )

    # Re-asks until the answer is recognised. A plain Read-Host comparison
    # treats every unexpected answer as "not the option I compared against"
    # and silently proceeds with the other one, which is easy to miss and
    # sends the whole run down the wrong path.
    while ($true) {
        $raw = Read-Host $Prompt
        $key = ("" + $raw).Trim().ToLower()
        if ($Accepted.ContainsKey($key)) {
            return $Accepted[$key]
        }
        Write-Host "  Not recognised. Please answer with one of: $((($Accepted.Keys) | Sort-Object) -join ', ')"
    }
}

function Fail-Script {
    param([string]$Message)
    Write-Host ""
    Write-Host "ERROR: $Message"
    exit 1
}

function Confirm-Admin {
    $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    if (-not $isAdmin) {
        Fail-Script "This script must be run as Administrator."
    }
}

function Get-ComposeCommand {
    $cmd = "if docker compose version >/dev/null 2>&1; then echo 'docker compose'; elif command -v docker-compose >/dev/null 2>&1; then echo 'docker-compose'; else echo ''; fi"
    $result = (wsl bash -lc $cmd).Trim()

    if (-not $result) {
        Fail-Script "Docker Compose was not found inside WSL."
    }

    return $result
}

function Get-FirstWslIp {
    $ipOutput = (wsl hostname -I).Trim()
    if (-not $ipOutput) {
        Fail-Script "Unable to determine WSL IP address."
    }

    return ($ipOutput -split '\s+')[0]
}

function Get-RealAdapters {
    # "Real" = Up, has an IPv4 address, and is not a WSL/Hyper-V/VPN/Wi-Fi
    # Direct/loopback virtual adapter. This pool is what BOTH the Wi-Fi
    # search and the fallback path choose from  -  nothing virtual should ever
    # be selectable as "the host IP" for the test server.
    return Get-NetIPConfiguration | Where-Object {
        $_.IPv4Address -and
        $_.NetAdapter.Status -eq "Up" -and
        $_.NetAdapter.Name -notmatch $script:VirtualAdapterPattern -and
        $_.NetAdapter.InterfaceDescription -notmatch $script:VirtualAdapterPattern
    }
}

function Get-ActiveHostIp {
    param(
        [bool]$RequireWifi
    )

    $adapters = Get-RealAdapters

    # Prefer whichever real adapter actually owns the machine's default route
    # -- i.e. the NIC genuinely carrying your traffic right now, whether
    # that's Ethernet or Wi-Fi. This avoids relying on adapter name matching
    # or Get-NetIPConfiguration's arbitrary enumeration order, and (as of
    # 2026-09-20) it's used for BOTH Single Device and 2-Device mode: 2-Device
    # mode does not actually require the host itself to be on Wi-Fi, only
    # that the DUT can reach whatever IP is returned here, which Ethernet
    # satisfies just as well as long as the DUT (e.g. a phone on a wireless
    # access point) is bridged onto the same LAN.
    $defaultRoute = Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue |
        Sort-Object RouteMetric |
        Select-Object -First 1

    $chosen = $null
    if ($defaultRoute) {
        $chosen = $adapters | Where-Object { $_.InterfaceIndex -eq $defaultRoute.InterfaceIndex } | Select-Object -First 1
    }

    if (-not $chosen) {
        # Last resort: first remaining real adapter. Virtual adapters are
        # already excluded from $adapters, so this can no longer return a
        # WSL/Hyper-V IP.
        $chosen = $adapters | Select-Object -First 1
    }

    if (-not $chosen) {
        Fail-Script "No active, non-virtual IPv4 network adapter found."
    }

    $chosenIp = [string]($chosen.IPv4Address.IPAddress | Select-Object -First 1)

    if ($RequireWifi -and
        $chosen.NetAdapter.Name -notmatch "Wi-?Fi" -and
        $chosen.NetAdapter.InterfaceDescription -notmatch "Wi-?Fi") {
        Write-Warn "2-Device mode: host IP $chosenIp was selected from adapter '$($chosen.NetAdapter.Name)' (not Wi-Fi). That's fine as long as your DUT is on the same LAN -- e.g. a phone connected via a wireless access point bridged onto this same network -- but if the DUT can't reach $chosenIp, that mismatch is the first thing to check."
    }

    return $chosenIp
}

function Confirm-HttpsConfigSanity {
    param(
        [psobject]$ConfigJson,
        [string]$Domain
    )

    if (-not $ConfigJson.PSObject.Properties.Match('ssl').Count) {
        Write-Warn "config.json has no 'ssl' block. The container will silently fall back to the test-runner's built-in default certificate (CN=web-platform-tests), and every browser will show a certificate warning or fail cert validation for $Domain. See runbook Step A2."
    }

    if ($ConfigJson.PSObject.Properties.Match('browser_host').Count -and
        $ConfigJson.browser_host -and
        $ConfigJson.browser_host -ne $Domain) {
        Write-Warn "The HTTPS domain you entered ('$Domain') does not match config.json's browser_host ('$($ConfigJson.browser_host)'). Your certificate's SAN almost certainly covers browser_host, not whatever you just typed  -  this mismatch alone can cause TLS/cert failures. Re-run and enter '$($ConfigJson.browser_host)' at the domain prompt, or update browser_host/regenerate the cert to match."
    }
}

function Confirm-DomainResolvesToHostIp {
    param(
        [string]$Domain,
        [string]$ExpectedIp
    )

    $resolved = $null
    try {
        $resolved = [System.Net.Dns]::GetHostAddresses($Domain) | ForEach-Object { $_.IPAddressToString }
    }
    catch {
        Write-Warn "'$Domain' does not resolve at all on this PC. Add this line to C:\Windows\System32\drivers\etc\hosts (as Administrator):`n    $ExpectedIp   $Domain"
        return
    }

    if ($resolved -notcontains $ExpectedIp) {
        Write-Warn "'$Domain' currently resolves to [$($resolved -join ', ')], not the detected host IP ($ExpectedIp). This is exactly the kind of stale-hosts-file/wrong-adapter mismatch that breaks encrypted-content playback while unencrypted content (which may hit a different code path) still works. Update C:\Windows\System32\drivers\etc\hosts so the line reads:`n    $ExpectedIp   $Domain`nand update your DNS records so any DUT resolves $Domain to the same address."
    }
    else {
        Write-Host "Domain check OK: '$Domain' resolves to $ExpectedIp."
    }
}

function Sync-WindowsHostsFromRepoHosts {
    param(
        [string]$RepoHostsPath,
        [string]$TargetIp
    )

    $winHostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"
    $markerBegin  = "# BEGIN WAVE-MANAGED HOSTS (run_wave_admin.ps1 -- auto-generated, do not edit by hand)"
    $markerEnd    = "# END WAVE-MANAGED HOSTS"

    if (!(Test-Path $RepoHostsPath)) {
        Write-Warn "Repo hosts file not found at $RepoHostsPath. The full ~270-entry domain list (op*.web-platform.test, www1/www2 combinations, IDNA/punycode hosts, etc.) that dpctf-deploy ships was not synced into your Windows hosts file. Only whatever entries you've added by hand will resolve -- tests that touch a domain outside that hand-added set will fail to resolve it. Copy dpctf-deploy/hosts-windows.txt into the repo root (or fix this path) and re-run."
        return
    }

    $repoLines = Get-Content $RepoHostsPath | Where-Object { $_.Trim() -ne "" -and $_.Trim() -notmatch '^#' }

    $generatedLines = foreach ($line in $repoLines) {
        $parts = $line -split '\s+', 2
        if ($parts.Count -eq 2) {
            "$TargetIp $($parts[1])"
        }
    }

    if (-not $generatedLines) {
        Write-Warn "No usable entries parsed from $RepoHostsPath. Hosts sync skipped."
        return
    }

    # UTF-8 read: see the note in Update-ObservationConfigTestRunnerUrl. This
    # function also writes the file back, so an ANSI read would corrupt it.
    $existingContent = [System.IO.File]::ReadAllText(
        $winHostsPath,
        [System.Text.Encoding]::UTF8
    )

    # Windows resolves a name using the FIRST matching line in the hosts file,
    # and the managed block below is appended at the end. A pre-existing
    # web-platform.test entry pointing somewhere other than $TargetIp therefore
    # silently overrides every entry this function writes, while the function
    # still reports success. Find them so the user can be told and offered the
    # option of having them commented out. Entries that already point at
    # $TargetIp are harmless and are ignored.
    $hostLines   = [System.Collections.ArrayList]@($existingContent -split "\r?\n")
    $conflictIdx = @()
    $inBlock     = $false
    for ($i = 0; $i -lt $hostLines.Count; $i++) {
        $hostLine = [string]$hostLines[$i]
        if ($hostLine.Trim() -eq $markerBegin) { $inBlock = $true;  continue }
        if ($hostLine.Trim() -eq $markerEnd)   { $inBlock = $false; continue }
        if ($inBlock) { continue }
        if ($hostLine -match '^\s*(\d{1,3}(?:\.\d{1,3}){3})\s+\S*web-platform\.test') {
            if ($matches[1] -ne $TargetIp) { $conflictIdx += $i }
        }
    }

    if ($conflictIdx.Count -gt 0) {
        Write-Host ""
        Write-Warn "Your hosts file has $($conflictIdx.Count) web-platform.test entries OUTSIDE the WAVE-MANAGED block that point somewhere other than $TargetIp. Windows resolves a name using the first matching line in the file, and the managed block is written at the end, so these take precedence over the $($generatedLines.Count) entries about to be written. The Test Runner's domains will resolve to the wrong address until they are dealt with."
        Write-Host ""
        foreach ($idx in ($conflictIdx | Select-Object -First 8)) {
            Write-Host "  line $($idx + 1): $(([string]$hostLines[$idx]).Trim())"
        }
        if ($conflictIdx.Count -gt 8) {
            Write-Host "  ... and $($conflictIdx.Count - 8) more"
        }
        Write-Host ""
        Write-Host "Commenting them out disables them without deleting anything: each line is"
        Write-Host "prefixed with '#' and kept, so you can restore it by removing the prefix."
        Write-Host ""

        $answerHosts = Read-Host "Comment out these $($conflictIdx.Count) entries? [y/N]"
        if ($answerHosts -match '^\s*(y|yes)\s*$') {
            foreach ($idx in $conflictIdx) {
                $hostLines[$idx] = "# disabled by run_wave_admin.ps1 (was overriding the WAVE-MANAGED block): " + [string]$hostLines[$idx]
            }
            $existingContent = ($hostLines -join "`r`n")
            Write-Host "Commented out $($conflictIdx.Count) conflicting entries."
        }
        else {
            Write-Warn "Left unchanged. If the DUT cannot reach the Test Runner by domain name, these entries are the first thing to check."
        }
    }

    $escBegin = [regex]::Escape($markerBegin)
    $escEnd   = [regex]::Escape($markerEnd)
    $blockPattern = "(?ms)^$escBegin.*?^$escEnd\r?\n?"
    $cleaned = [regex]::Replace($existingContent, $blockPattern, "")

    $newBlock = @($markerBegin) + $generatedLines + @($markerEnd) + @("")
    $newContent = $cleaned.TrimEnd() + "`r`n`r`n" + ($newBlock -join "`r`n") + "`r`n"

    # Keep one backup of the hosts file as it was before this script first
    # touched it. Written only when absent, so repeated runs never accumulate
    # copies and the original is never overwritten by a later state.
    $hostsBackup = "$winHostsPath.wave-backup"
    if (!(Test-Path $hostsBackup)) {
        try {
            Copy-Item -LiteralPath $winHostsPath -Destination $hostsBackup -Force
            Write-Host "Saved a backup of your original hosts file to: $hostsBackup"
        }
        catch {
            Write-Warn "Could not write a hosts file backup to $hostsBackup. Continuing."
        }
    }

    $utf8NoBomHosts = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($winHostsPath, $newContent, $utf8NoBomHosts)

    Write-Host "Synced $($generatedLines.Count) domain entries from '$RepoHostsPath' into the Windows hosts file, pointing at $TargetIp."
    Write-Host "(Managed automatically between the WAVE-MANAGED HOSTS markers -- safe to re-run; re-running replaces just that block.)"
}

function Get-DofConfigUrl {
    $imageTags = (wsl bash -lc "docker images dpctf-dof --format '{{.Tag}}' 2>/dev/null" | Where-Object { $_ -and $_.Trim() -ne "" }) |
        ForEach-Object { $_.Trim() } |
        Select-Object -Unique

    $versionTag = $imageTags | Where-Object { $_ -match '^\d+\.\d+\.\d+$' } | Select-Object -First 1

    if ($versionTag) {
        return "https://raw.githubusercontent.com/cta-wave/device-observation-framework/$versionTag/config.ini"
    }

    return "https://raw.githubusercontent.com/cta-wave/device-observation-framework/main/config.ini"
}

function Ensure-ObservationConfigExists {
    if (Test-Path $observationConfigWin) {
        Write-Host "Using existing observation-config.ini:"
        Write-Host "  $observationConfigWin"
        return
    }

    Write-Host "observation-config.ini not found. Creating it from the DOF template..."

    $configUrl = Get-DofConfigUrl
    Write-Host "Fetching DOF config template:"
    Write-Host "  $configUrl"

    try {
        Invoke-WebRequest -Uri $configUrl -OutFile $observationConfigWin -UseBasicParsing
    }
    catch {
        if ($configUrl -notmatch '/main/config\.ini$') {
            Write-Host "Falling back to DOF main branch config.ini..."
            $fallbackUrl = "https://raw.githubusercontent.com/cta-wave/device-observation-framework/main/config.ini"
            Invoke-WebRequest -Uri $fallbackUrl -OutFile $observationConfigWin -UseBasicParsing
        }
        else {
            throw
        }
    }

    if (!(Test-Path $observationConfigWin)) {
        Fail-Script "observation-config.ini was not created."
    }

    Write-Host "Created: $observationConfigWin"
}

function Update-ObservationConfigTestRunnerUrl {
    param(
        [string]$TestRunnerUrl
    )

    if (!(Test-Path $observationConfigWin)) {
        Fail-Script "observation-config.ini does not exist: $observationConfigWin"
    }

    # Read as UTF-8 explicitly. "Get-Content -Raw" without -Encoding uses the
    # ANSI codepage on Windows PowerShell 5.1, which decodes this UTF-8 file as
    # Windows-1252 and turns every non-ASCII character into several. Because the
    # file is then written back as UTF-8, each run multiplied the non-ASCII
    # characters in the license header, growing the file without bound.
    $content = [System.IO.File]::ReadAllText(
        $observationConfigWin,
        [System.Text.Encoding]::UTF8
    )

    if ($content -match '(?m)^\s*test_runner_url\s*=.*$') {
        $content = [regex]::Replace(
            $content,
            '(?m)^\s*test_runner_url\s*=.*$',
            "test_runner_url = $TestRunnerUrl"
        )
    }
    else {
        $content = $content.TrimEnd() + "`r`n`r`ntest_runner_url = $TestRunnerUrl`r`n"
    }

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($observationConfigWin, $content, $utf8NoBom)

    Write-Host "Updated observation-config.ini:"
    Write-Host "  test_runner_url = $TestRunnerUrl"
    Write-Host ""
    Write-Host "All other user customizations in observation-config.ini were preserved."
}

function Apply-TemplateReplacements {
    param(
        [string]$TemplateText,
        [hashtable]$Values
    )

    $result = $TemplateText

    foreach ($key in $Values.Keys) {
        $escapedPattern = [regex]::Escape($key)
        $replacement = [string]$Values[$key]
        $result = [regex]::Replace($result, $escapedPattern, [System.Text.RegularExpressions.MatchEvaluator]{
            param($m)
            return $replacement
        })
    }

    return $result
}

Confirm-Admin

Write-Host ""
Write-Host "==== WAVE Test Runner ===="
Write-Host ""
Write-Host "NOTE: The WAVE Test Suite requires EULA acceptance before the test runner will function."
Write-Host "If you have not yet accepted the EULA during the build step, the test runner will not work."
Write-Host "EULA: https://github.com/cta-wave/dpctf-deploy/?tab=readme-ov-file#agree-to-the-eula"
Write-Host ""

if (!(Test-Path $repoWin)) {
    Fail-Script "Repository not found: $repoWin"
}

if (!(Test-Path $config)) {
    Fail-Script "config.json not found: $config"
}

if (!(Test-Path $singleTemplate)) {
    Fail-Script "Single-device instructions not found: $singleTemplate"
}

if (!(Test-Path $twoTemplate)) {
    Fail-Script "Two-device instructions not found: $twoTemplate"
}

$testType = Read-Choice -Prompt "Enter test type: 1=Single Device, 2=Two Device" -Accepted @{
    "1" = "1"; "single" = "1"; "single device" = "1"
    "2" = "2"; "two"    = "2"; "two device"    = "2"
}

if ($testType -eq "2") {
    Write-Section "IMPORTANT FOR 2-DEVICE TESTS:"
    Write-Host "Use HTTP / host_ip unless BOTH devices are configured for HTTPS."
    Write-Host ""
    Write-Host "Select HTTPS / domain only if BOTH the Host and DUT:"
    Write-Host "  - can resolve the domain to the CURRENT Host IP"
    Write-Host "  - trust the same root CA certificate"
    Write-Host ""
    Write-Host "For most 2-device tests, select:"
    Write-Host "  1 = HTTP (recommended)"
}

$requireWifi = ($testType -eq "2")

$connectionMode = Read-Choice -Prompt "Connection mode: 1=HTTP (host IP), 2=HTTPS (domain)" -Accepted @{
    "1" = "1"; "http"  = "1"
    "2" = "2"; "https" = "2"
}
$useHttps = ($connectionMode -eq "2")

$httpsDomain = "dpctf.local"
if ($useHttps) {
    $enteredDomain = Read-Host "Enter HTTPS domain [dpctf.local]"
    if ($enteredDomain) {
        $httpsDomain = $enteredDomain
    }
}

Write-Section "Selected configuration"
$selectedDevices = if ($testType -eq "2") { "Two Device" } else { "Single Device" }
if ($useHttps) {
    Write-Host "$selectedDevices, HTTPS using domain '$httpsDomain'"
}
else {
    Write-Host "$selectedDevices, HTTP using the detected host IP"
}

$hostIp = Get-ActiveHostIp -RequireWifi:$requireWifi
$wslIp = Get-FirstWslIp
$composeCmd = Get-ComposeCommand

Write-Section "Detected network information"
Write-Host "Host IP: $hostIp"
Write-Host "WSL IP:  $wslIp"

# UTF-8 read: config.json is rewritten below, so an ANSI read would corrupt
# any non-ASCII content it holds.
$configJson = [System.IO.File]::ReadAllText(
    $config,
    [System.Text.Encoding]::UTF8
) | ConvertFrom-Json
$previousHostOverride = [string]$configJson.wave.host_override

# Captured BEFORE anything below writes to config.json, so that an edit the
# user made by hand (for example adding the ssl block the README requires)
# can be detected against the container's start time further down.
$configMtimeBeforeUtc = (Get-Item $config).LastWriteTimeUtc

if ($useHttps) {
    Confirm-HttpsConfigSanity -ConfigJson $configJson -Domain $httpsDomain
    Sync-WindowsHostsFromRepoHosts -RepoHostsPath $repoHostsFile -TargetIp $hostIp
    Confirm-DomainResolvesToHostIp -Domain $httpsDomain -ExpectedIp $hostIp
}

# In HTTPS/domain mode the DUT loads the test runner by domain name, and the
# certificate is issued for that domain. host_override must therefore be the
# domain: writing the raw host IP here makes the test runner hand the DUT
# IP-based URLs, which fail certificate validation and may route over a
# different adapter than the one the domain resolves to.
$newHostOverride = if ($useHttps) { $httpsDomain } else { $hostIp }

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

Write-Section "config.json host_override"
if ($previousHostOverride -ne $newHostOverride) {
    $configJson.wave.host_override = $newHostOverride
    $jsonText = $configJson | ConvertTo-Json -Depth 30
    [System.IO.File]::WriteAllText($config, $jsonText, $utf8NoBom)
    Write-Host "host_override updated: $previousHostOverride -> $newHostOverride"
} else {
    # Leaving the file untouched keeps its timestamp meaningful for the
    # restart decision below.
    Write-Host "host_override already correct: $newHostOverride (file left unchanged)"
}

$protocol = if ($useHttps) { "HTTPS" } else { "HTTP" }
$addressType = if ($useHttps) { "Domain" } else { "Host IP" }
$selectedHost = if ($useHttps) { $httpsDomain } else { $hostIp }
$selectedModeText = if ($testType -eq "2") {
    "Two Device / $protocol / $addressType"
} else {
    "Single Device / $protocol / $addressType"
}

$testRunnerBaseUrl = if ($useHttps) {
    "https://${httpsDomain}:8443"
} else {
    "http://${hostIp}:8000"
}

$testRunnerWaveUrl = "$testRunnerBaseUrl/_wave/"
$indexUrl = "$testRunnerBaseUrl/_wave/index.html"
$configPageUrl = "$testRunnerBaseUrl/_wave/configuration.html"

# The Observation Framework reaches the Test Runner over the loopback
# interface on the same host, so this connection always uses http regardless
# of the protocol the DUT uses. Pointing it at https://localhost:8443 fails
# certificate verification: the certificate is issued for the DUT-facing
# domain rather than for "localhost", and the signing CA is not present in
# the Observation Framework container's trust store. The Test Runner serves
# its http and https endpoints concurrently, so the http endpoint is
# available even when the DUT is testing over https.
$dofPort         = "8000"
$dofTestRunnerUrl = "http://localhost:${dofPort}/_wave/"

if ($testType -eq "2") {
    Write-Section "Preparing Observation Framework configuration for 2-device testing"
    Ensure-ObservationConfigExists
    Update-ObservationConfigTestRunnerUrl -TestRunnerUrl $dofTestRunnerUrl
}
else {
    Write-Section "Single-device test selected"
    if (Test-Path $observationConfigWin) {
        Write-Host "Existing observation-config.ini detected and left unchanged:"
        Write-Host "  $observationConfigWin"
        Write-Host ""
        Write-Host "This file is not required for 1-device testing."
    }
    else {
        Write-Host "No observation-config.ini is required for 1-device testing."
    }
}

Write-Section "Configuring Windows port forwarding"
netsh interface portproxy delete v4tov4 listenport=8000 listenaddress=0.0.0.0 2>$null | Out-Null
netsh interface portproxy delete v4tov4 listenport=8443 listenaddress=0.0.0.0 2>$null | Out-Null
netsh interface portproxy delete v4tov4 listenport=8000 listenaddress=$hostIp 2>$null | Out-Null
netsh interface portproxy delete v4tov4 listenport=8443 listenaddress=$hostIp 2>$null | Out-Null

netsh interface portproxy add v4tov4 listenport=8000 listenaddress=0.0.0.0 connectport=8000 connectaddress=$wslIp
netsh interface portproxy add v4tov4 listenport=8443 listenaddress=0.0.0.0 connectport=8443 connectaddress=$wslIp

Write-Host "Port forwarding configured"

Write-Section "Starting docker services in WSL..."

# A running container holds whatever config.json looked like when it started.
# Compare its start time against the pre-write timestamp of config.json so that
# hand edits (such as adding the ssl block) are not silently ignored.
$containerStartUtc = $null
try {
    $rawStart = (wsl bash -lc "docker inspect -f '{{.State.StartedAt}}' dpctf 2>/dev/null" | Select-Object -First 1)
    if ($rawStart -and ($rawStart.Trim() -match '^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})')) {
        $containerStartUtc = [datetime]::Parse(
            ($matches[1] + 'Z'),
            [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::AdjustToUniversal
        )
    }
}
catch {
    $containerStartUtc = $null
}

$restartReason = $null
if ($previousHostOverride -ne $newHostOverride) {
    $restartReason = "host_override changed ($previousHostOverride -> $newHostOverride)"
}
elseif ($null -eq $containerStartUtc) {
    $restartReason = "container is not currently running"
}
elseif ($configMtimeBeforeUtc -gt $containerStartUtc) {
    $restartReason = "config.json was modified after the container started"
}

if ($restartReason) {
    Write-Host "Restarting containers: $restartReason"
    wsl bash -lc "cd '$repoWsl' && $composeCmd down --timeout 10 && $composeCmd up -d"
} else {
    Write-Host "Configuration unchanged ($newHostOverride). Starting containers without restart to preserve session data..."
    wsl bash -lc "cd '$repoWsl' && $composeCmd up -d"
}

if ($LASTEXITCODE -ne 0) {
    Fail-Script "Docker Compose failed inside WSL."
}

$logCommand = "cd '$repoWsl' && echo 'Showing live logs for dpctf. Press Ctrl+C to stop viewing logs.' && docker logs -f dpctf"

Write-Host "Opening WSL log window..."
try {
    Start-Process "wt.exe" -ArgumentList @(
        "wsl.exe",
        "bash",
        "-lc",
        $logCommand
    )
}
catch {
    Start-Process "wsl.exe" -ArgumentList @(
        "bash",
        "-lc",
        $logCommand
    )
}

# UTF-8 reads: the guides contain en dashes and other non-ASCII characters
# that an ANSI read would mangle in the generated _CURRENT files.
$singleText = [System.IO.File]::ReadAllText($singleTemplate, [System.Text.Encoding]::UTF8)
$twoText    = [System.IO.File]::ReadAllText($twoTemplate,    [System.Text.Encoding]::UTF8)

$replacementValues = @{
    '<selected_mode>'            = $selectedModeText
    '<protocol>'                 = $protocol
    '<address_type>'             = $addressType
    '<selected_host>'            = $selectedHost
    '<host_ip>'                  = $hostIp
    '<domain>'                   = $httpsDomain
    '<test_runner_base_url>'     = $testRunnerBaseUrl
    '<test_runner_wave_url>'     = $testRunnerWaveUrl
    '<dof_test_runner_url>'      = $dofTestRunnerUrl
    '<test_runner_index_url>'    = $indexUrl
    '<test_runner_config_url>'   = $configPageUrl
    '<observation_config_path>'  = $observationConfigWin
    '<your_username>'            = $WinUser
}

$singleText = Apply-TemplateReplacements -TemplateText $singleText -Values $replacementValues
$twoText    = Apply-TemplateReplacements -TemplateText $twoText -Values $replacementValues

[System.IO.File]::WriteAllText($singleOutput, $singleText, $utf8NoBom)
[System.IO.File]::WriteAllText($twoOutput, $twoText, $utf8NoBom)

Write-Section "NOTE: A TEXT DOCUMENT WILL OPEN WITH INSTRUCTIONS ON RUNNING A TEST."

if ($useHttps) {
    Write-Host "HTTPS PRE-CHECK"
    Write-Host ""
    Write-Host "Run these on THIS computer (the host), in PowerShell:"
    Write-Host ""
    Write-Host "1. Domain resolves to the host IP ($hostIp):"
    Write-Host "   ping $httpsDomain"
    Write-Host ""
    Write-Host "2. Port 8443 is reachable:"
    Write-Host "   Test-NetConnection $hostIp -Port 8443"
    Write-Host ""
    Write-Host "3. Browser opens the landing page:"
    Write-Host "   $indexUrl"
    Write-Host ""

    if ($testType -eq "2") {
        Write-Host "On the device under test (DUT), confirm both of the following:"
        Write-Host ""
        Write-Host "  a. The DUT resolves $httpsDomain to $hostIp."
        Write-Host "     If the DUT has an editable hosts file, add this line:"
        Write-Host "         $hostIp $httpsDomain"
        Write-Host "     Most TVs and set-top boxes do not. In that case the record"
        Write-Host "     must come from the DNS server the DUT uses - your IT"
        Write-Host "     department can add it."
        Write-Host ""
        Write-Host "  b. The trusted root CA certificate is installed on the DUT."
        Write-Host ""
        Write-Host "The DUT and this host must be on the same network (either"
        Write-Host "Ethernet or Wi-Fi), and $httpsDomain must resolve to $hostIp"
        Write-Host "from the DUT - not to any other address."
        Write-Host ""
        Write-Host "Observation Framework will post results to:"
        Write-Host "  $testRunnerWaveUrl"
        Write-Host ""
    }
}

if ($testType -eq "1") {
    Write-Host "Single-device instructions prepared:"
    Write-Host "  $singleOutput"
    Write-Host ""

    Write-Host "Open on Host:"
    Write-Host "  $indexUrl"

    Start-Process notepad.exe $singleOutput
}
elseif ($testType -eq "2") {
    Write-Host "Two-device instructions prepared:"
    Write-Host "  $twoOutput"
    Write-Host ""
    Write-Host "observation-config.ini prepared:"
    Write-Host "  $observationConfigWin"
    Write-Host ""
    Write-Host "DOF test_runner_url:"
    Write-Host "  $testRunnerWaveUrl"
    Write-Host ""

    Write-Host "Open on DUT first:"
    Write-Host "  $indexUrl"
    Write-Host ""
    Write-Host "Then open on Host:"
    Write-Host "  $configPageUrl"

    Start-Process notepad.exe $twoOutput
}
else {
    Write-Host "Unknown test type. Opening both instruction files."
    Start-Process notepad.exe $singleOutput
    Start-Process notepad.exe $twoOutput
}