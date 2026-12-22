#!/usr/bin/env bash
#
#  web-geddon  -  Web Application Security Framework (airgeddon-style TUI)
#  ---------------------------------------------------------------------------
#  Menu-driven orchestrator for authorized web application security testing.
#  It does NOT contain exploits of its own: it drives well-known, open-source
#  tools (nmap, nuclei, ffuf, sqlmap, nikto, testssl.sh, wpscan, ...) the same
#  way airgeddon drives the aircrack-ng suite.
#
#  USE ONLY against systems you own or are explicitly authorized to test
#  (your own lab, a CTF, a bug-bounty program within scope, or a pentest
#  engagement with written permission). Unauthorized testing is illegal.
#
#  Author : generated scaffold - adapt freely
#  License : MIT
#  ---------------------------------------------------------------------------

set -o pipefail

# ============================================================================
#  Globals / theme
# ============================================================================
VERSION="1.0.0"
SCRIPT_NAME="web-geddon"

# Colors (airgeddon-ish)
if [[ -t 1 ]]; then
    C_RESET="\033[0m";  C_BOLD="\033[1m";  C_DIM="\033[2m"
    C_RED="\033[91m";   C_GREEN="\033[92m"; C_YELLOW="\033[93m"
    C_BLUE="\033[94m";  C_MAGENTA="\033[95m"; C_CYAN="\033[96m"
    C_WHITE="\033[97m"; C_GREY="\033[90m"
    BG_BLUE="\033[44m"
else
    C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""
    C_BLUE=""; C_MAGENTA=""; C_CYAN=""; C_WHITE=""; C_GREY=""; BG_BLUE=""
fi

# Session state
TARGET=""                 # host / domain / IP
TARGET_URL=""             # full URL http(s)://...
OUTDIR=""                 # output / loot directory
WORDLIST_DIR="/usr/share/wordlists"
DATE_TAG="$(date +%Y%m%d_%H%M%S)"
AUTHORIZED="no"

# ============================================================================
#  Small helpers
# ============================================================================
line()    { printf "${C_GREY}%s${C_RESET}\n" "----------------------------------------------------------------------"; }
info()    { printf "${C_CYAN}[*]${C_RESET} %s\n"  "$*"; }
ok()      { printf "${C_GREEN}[+]${C_RESET} %s\n" "$*"; }
warn()    { printf "${C_YELLOW}[!]${C_RESET} %s\n" "$*"; }
err()     { printf "${C_RED}[x]${C_RESET} %s\n"  "$*" >&2; }
pause()   { printf "\n${C_DIM}Press ENTER to continue...${C_RESET}"; read -r _; }

have()    { command -v "$1" >/dev/null 2>&1; }

# run a tool and tee the output into the loot directory
runlog() {
    # usage: runlog <logname> <command...>
    local name="$1"; shift
    local logfile="${OUTDIR}/${name}_${DATE_TAG}.txt"
    info "Running: ${C_WHITE}$*${C_RESET}"
    info "Log: ${logfile}"
    line
    # shellcheck disable=SC2068
    "$@" 2>&1 | tee "$logfile"
    local rc=${PIPESTATUS[0]}
    line
    [[ $rc -eq 0 ]] && ok "Done (exit $rc)" || warn "Finished with exit code $rc"
}

need_target() {
    if [[ -z "$TARGET" ]]; then
        err "No target set. Use the main menu option [1] first."
        pause; return 1
    fi
    return 0
}

ensure_outdir() {
    if [[ -z "$OUTDIR" ]]; then
        OUTDIR="./webgeddon_loot/${TARGET:-session}_${DATE_TAG}"
    fi
    mkdir -p "$OUTDIR" 2>/dev/null
}

# ============================================================================
#  Tool inventory  (name -> install hint)
# ============================================================================
declare -A TOOLS=(
    [curl]="apt install curl"
    [nmap]="apt install nmap"
    [whatweb]="apt install whatweb"
    [nikto]="apt install nikto"
    [gobuster]="apt install gobuster"
    [ffuf]="apt install ffuf  (or: go install github.com/ffuf/ffuf/v2@latest)"
    [feroxbuster]="apt install feroxbuster"
    [nuclei]="go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest"
    [httpx]="go install github.com/projectdiscovery/httpx/cmd/httpx@latest"
    [subfinder]="go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest"
    [katana]="go install github.com/projectdiscovery/katana/cmd/katana@latest"
    [dnsx]="go install github.com/projectdiscovery/dnsx/cmd/dnsx@latest"
    [naabu]="go install github.com/projectdiscovery/naabu/v2/cmd/naabu@latest"
    [amass]="apt install amass"
    [sqlmap]="apt install sqlmap"
    [wpscan]="gem install wpscan"
    [testssl.sh]="apt install testssl.sh  (or clone drwetter/testssl.sh)"
    [sslscan]="apt install sslscan"
    [wafw00f]="pip install wafw00f"
    [dalfox]="go install github.com/hahwul/dalfox/v2@latest"
    [gau]="go install github.com/lc/gau/v2/cmd/gau@latest"
    [waybackurls]="go install github.com/tomnomnom/waybackurls@latest"
    [whois]="apt install whois"
    [dig]="apt install dnsutils"
    [openssl]="apt install openssl"
)

check_tools() {
    clear; banner
    printf "${C_BOLD}Tool availability check${C_RESET}\n"; line
    local missing=()
    for t in $(printf '%s\n' "${!TOOLS[@]}" | sort); do
        if have "$t"; then
            printf "  ${C_GREEN}[OK ]${C_RESET} %-14s\n" "$t"
        else
            printf "  ${C_RED}[--- ]${C_RESET} %-14s ${C_DIM}-> %s${C_RESET}\n" "$t" "${TOOLS[$t]}"
            missing+=("$t")
        fi
    done
    line
    if [[ ${#missing[@]} -eq 0 ]]; then
        ok "All tracked tools are installed."
    else
        warn "${#missing[@]} tool(s) missing. Modules that use them will be skipped."
        printf "${C_DIM}Tip: most are in Kali, or install via the hints above.${C_RESET}\n"
    fi
    pause
}

require_tool() {
    # usage: require_tool <bin>  -> returns 1 and warns if missing
    if ! have "$1"; then
        err "'$1' not found. Install: ${TOOLS[$1]:-see tool docs}"
        pause; return 1
    fi
    return 0
}

# ============================================================================
#  Banner / authorization
# ============================================================================
banner() {
    printf "${C_CYAN}${C_BOLD}"
    cat <<'EOF'
   __      __      _          _____          _     _
   \ \    / /     | |        / ____|        | |   | |
    \ \  / /__  __| |__  ___| |  __  ___  __| | __| | ___  _ __
     \ \/ / _ \/ _` '_ \/ -_) | |_ |/ -_)/ _` |/ _` |/ _ \| '_ \
      \  /  __/ (_| |_) \___| |__| |  __/ (_| | (_| | (_) | | | |
       \/ \___|\__,_.__/      \_____|\___|\__,_|\__,_|\___/|_| |_|
EOF
    printf "${C_RESET}"
    printf "        ${C_DIM}Web Application Security Framework  v%s${C_RESET}\n\n" "$VERSION"
}

authorization_gate() {
    clear; banner
    printf "${BG_BLUE}${C_WHITE}${C_BOLD} LEGAL / AUTHORIZATION NOTICE ${C_RESET}\n\n"
    cat <<EOF
This framework performs active security testing (scanning, fuzzing,
injection testing) that can disrupt services and is illegal without
permission.

By continuing you confirm that:
  - You OWN the target, or
  - You have WRITTEN authorization to test it (pentest/engagement), or
  - It is an in-scope bug-bounty asset, or a lab/CTF you control.

You are solely responsible for how you use this tool.
EOF
    printf "\n${C_YELLOW}Do you confirm you are authorized to test your target(s)?${C_RESET} [type ${C_BOLD}yes${C_RESET}]: "
    read -r ans
    if [[ "${ans,,}" == "yes" ]]; then
        AUTHORIZED="yes"
        ok "Authorization acknowledged."
        sleep 1
        return 0
    else
        err "Authorization not confirmed. Exiting."
        exit 1
    fi
}

# ============================================================================
#  Target handling
# ============================================================================
set_target() {
    clear; banner
    printf "${C_BOLD}Set target${C_RESET}\n"; line
    printf "Current target     : ${C_GREEN}%s${C_RESET}\n" "${TARGET:-<none>}"
    printf "Current URL        : ${C_GREEN}%s${C_RESET}\n" "${TARGET_URL:-<none>}"
    printf "Loot directory     : ${C_GREEN}%s${C_RESET}\n\n" "${OUTDIR:-<auto>}"

    printf "Enter target host/domain (e.g. example.com) or full URL: "
    read -r input
    [[ -z "$input" ]] && { warn "Nothing entered."; pause; return; }

    if [[ "$input" =~ ^https?:// ]]; then
        TARGET_URL="$input"
        TARGET="$(printf '%s' "$input" | sed -E 's~^https?://~~; s~/.*$~~; s~:.*$~~')"
    else
        TARGET="$input"
        printf "Use https or http? [${C_BOLD}https${C_RESET}/http]: "
        read -r scheme
        [[ "${scheme,,}" == "http" ]] && TARGET_URL="http://$input" || TARGET_URL="https://$input"
    fi

    OUTDIR="./webgeddon_loot/${TARGET}_${DATE_TAG}"
    ensure_outdir
    ok "Target set: $TARGET"
    ok "URL       : $TARGET_URL"
    ok "Loot dir  : $OUTDIR"
    pause
}

# ============================================================================
#  MODULE 1 - Recon / OSINT / DNS
# ============================================================================
menu_recon() {
    need_target || return
    ensure_outdir
    while true; do
        clear; banner
        printf "${C_BOLD}[1] Recon / OSINT / DNS${C_RESET}   target: ${C_GREEN}%s${C_RESET}\n" "$TARGET"; line
        cat <<EOF
  1) whois lookup
  2) DNS records (dig: A/AAAA/MX/NS/TXT/CNAME)
  3) Subdomain enumeration (subfinder + amass passive)
  4) Resolve + probe live subdomains (dnsx + httpx)
  5) Historical URLs (gau / waybackurls)
  6) Full passive recon chain (all of the above)
  0) Back
EOF
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool whois && runlog whois whois "$TARGET"; pause ;;
            2) require_tool dig && {
                   for rec in A AAAA MX NS TXT CNAME SOA; do
                       printf "\n${C_CYAN}== %s ==${C_RESET}\n" "$rec"
                       dig +short "$TARGET" "$rec"
                   done | tee "${OUTDIR}/dns_${DATE_TAG}.txt"
               }; pause ;;
            3) recon_subdomains; pause ;;
            4) recon_probe; pause ;;
            5) recon_history; pause ;;
            6) recon_subdomains; recon_probe; recon_history; pause ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

recon_subdomains() {
    local subs="${OUTDIR}/subdomains_${DATE_TAG}.txt"
    : > "$subs"
    if have subfinder; then
        info "subfinder..."
        subfinder -silent -d "$TARGET" >> "$subs" 2>/dev/null
    else warn "subfinder missing"; fi
    if have amass; then
        info "amass (passive)..."
        amass enum -passive -d "$TARGET" >> "$subs" 2>/dev/null
    else warn "amass missing"; fi
    sort -u "$subs" -o "$subs" 2>/dev/null
    ok "Collected $(wc -l < "$subs" 2>/dev/null || echo 0) unique subdomains -> $subs"
}

recon_probe() {
    local subs="${OUTDIR}/subdomains_${DATE_TAG}.txt"
    [[ -s "$subs" ]] || { warn "No subdomains file yet, run subdomain enum first."; return; }
    if have dnsx; then
        info "dnsx resolving..."
        dnsx -silent -l "$subs" -o "${OUTDIR}/resolved_${DATE_TAG}.txt"
    fi
    if have httpx; then
        info "httpx probing live hosts..."
        httpx -silent -l "$subs" -title -status-code -tech-detect \
              -o "${OUTDIR}/live_hosts_${DATE_TAG}.txt"
        ok "Live hosts -> ${OUTDIR}/live_hosts_${DATE_TAG}.txt"
    else warn "httpx missing"; fi
}

recon_history() {
    local out="${OUTDIR}/historical_urls_${DATE_TAG}.txt"
    if have gau; then
        info "gau..."; gau "$TARGET" >> "$out" 2>/dev/null
    elif have waybackurls; then
        info "waybackurls..."; printf '%s\n' "$TARGET" | waybackurls >> "$out" 2>/dev/null
    else warn "neither gau nor waybackurls installed"; return; fi
    sort -u "$out" -o "$out" 2>/dev/null
    ok "Historical URLs -> $out ($(wc -l < "$out" 2>/dev/null || echo 0) lines)"
}

# ============================================================================
#  MODULE 2 - Port / service scanning
# ============================================================================
menu_ports() {
    need_target || return; ensure_outdir
    while true; do
        clear; banner
        printf "${C_BOLD}[2] Port & Service Scanning${C_RESET}   target: ${C_GREEN}%s${C_RESET}\n" "$TARGET"; line
        cat <<EOF
  1) Fast top-ports scan (nmap -F)
  2) Full TCP + service/version (nmap -p- -sV)
  3) Web-focused scan + default scripts (nmap -sV -sC -p 80,443,8080,8443)
  4) Nmap HTTP vuln scripts (http-* NSE)
  5) Fast port discovery (naabu)
  0) Back
EOF
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool nmap && runlog nmap_fast nmap -F "$TARGET"; pause ;;
            2) require_tool nmap && runlog nmap_full nmap -p- -sV -T4 "$TARGET"; pause ;;
            3) require_tool nmap && runlog nmap_web nmap -sV -sC -p 80,443,8080,8443,8000,8888 "$TARGET"; pause ;;
            4) require_tool nmap && runlog nmap_http_vuln nmap -sV --script "http-enum,http-headers,http-methods,http-title,http-vuln*" -p 80,443,8080,8443 "$TARGET"; pause ;;
            5) require_tool naabu && runlog naabu naabu -host "$TARGET" -silent; pause ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

# ============================================================================
#  MODULE 3 - Fingerprinting / tech / WAF
# ============================================================================
menu_fingerprint() {
    need_target || return; ensure_outdir
    while true; do
        clear; banner
        printf "${C_BOLD}[3] Fingerprinting / Tech / WAF${C_RESET}   url: ${C_GREEN}%s${C_RESET}\n" "$TARGET_URL"; line
        cat <<EOF
  1) HTTP headers + redirects (curl -I -L)
  2) Technology detection (whatweb)
  3) Technology detection (httpx -tech-detect)
  4) WAF detection (wafw00f)
  5) Security headers audit (quick check)
  0) Back
EOF
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool curl && runlog headers curl -sSIL "$TARGET_URL"; pause ;;
            2) require_tool whatweb && runlog whatweb whatweb -a 3 "$TARGET_URL"; pause ;;
            3) require_tool httpx && runlog httpx_tech bash -c "printf '%s\n' '$TARGET_URL' | httpx -silent -title -tech-detect -status-code -server"; pause ;;
            4) require_tool wafw00f && runlog wafw00f wafw00f "$TARGET_URL"; pause ;;
            5) security_headers_audit; pause ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

security_headers_audit() {
    require_tool curl || return
    local hdrs; hdrs="$(curl -sSIL "$TARGET_URL" 2>/dev/null)"
    printf '%s\n' "$hdrs" > "${OUTDIR}/sec_headers_${DATE_TAG}.txt"
    line; printf "${C_BOLD}Security header audit for %s${C_RESET}\n" "$TARGET_URL"; line
    local checks=(
        "Strict-Transport-Security"
        "Content-Security-Policy"
        "X-Frame-Options"
        "X-Content-Type-Options"
        "Referrer-Policy"
        "Permissions-Policy"
        "X-XSS-Protection"
    )
    for h in "${checks[@]}"; do
        if printf '%s' "$hdrs" | grep -iq "^$h:"; then
            printf "  ${C_GREEN}[present]${C_RESET} %s\n" "$h"
        else
            printf "  ${C_RED}[MISSING]${C_RESET} %s\n" "$h"
        fi
    done
    line
}

# ============================================================================
#  MODULE 4 - Content / directory discovery
# ============================================================================
menu_content() {
    need_target || return; ensure_outdir
    local default_wl="${WORDLIST_DIR}/dirb/common.txt"
    [[ -f "$default_wl" ]] || default_wl="${WORDLIST_DIR}/dirbuster/directory-list-2.3-medium.txt"
    while true; do
        clear; banner
        printf "${C_BOLD}[4] Content / Directory Discovery${C_RESET}   url: ${C_GREEN}%s${C_RESET}\n" "$TARGET_URL"; line
        printf "${C_DIM}Default wordlist: %s${C_RESET}\n" "$default_wl"
        cat <<EOF
  1) Directory brute force (ffuf)
  2) Directory brute force (gobuster dir)
  3) Recursive content discovery (feroxbuster)
  4) Crawl / spider the site (katana)
  5) Common files check (robots.txt, sitemap, .git, .env)
  6) Set custom wordlist
  0) Back
EOF
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool ffuf && runlog ffuf ffuf -u "${TARGET_URL}/FUZZ" -w "$default_wl" -mc 200,204,301,302,307,401,403 -o "${OUTDIR}/ffuf_${DATE_TAG}.json"; pause ;;
            2) require_tool gobuster && runlog gobuster gobuster dir -u "$TARGET_URL" -w "$default_wl" -t 40 -q; pause ;;
            3) require_tool feroxbuster && runlog feroxbuster feroxbuster -u "$TARGET_URL" -w "$default_wl" -q; pause ;;
            4) require_tool katana && runlog katana katana -u "$TARGET_URL" -silent -jc -o "${OUTDIR}/crawl_${DATE_TAG}.txt"; pause ;;
            5) common_files_check; pause ;;
            6) printf "Path to wordlist: "; read -r default_wl ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

common_files_check() {
    require_tool curl || return
    local paths=( "robots.txt" "sitemap.xml" ".git/HEAD" ".env" ".svn/entries"
                  "server-status" ".DS_Store" "crossdomain.xml" "security.txt"
                  ".well-known/security.txt" "backup.zip" "web.config" "phpinfo.php" )
    line; printf "${C_BOLD}Common sensitive files on %s${C_RESET}\n" "$TARGET_URL"; line
    for p in "${paths[@]}"; do
        local code; code="$(curl -sS -o /dev/null -w '%{http_code}' "${TARGET_URL}/${p}" 2>/dev/null)"
        if [[ "$code" =~ ^(200|301|302|403)$ ]]; then
            printf "  ${C_YELLOW}[%s]${C_RESET} /%s\n" "$code" "$p"
        else
            printf "  ${C_DIM}[%s] /%s${C_RESET}\n" "$code" "$p"
        fi
    done | tee "${OUTDIR}/common_files_${DATE_TAG}.txt"
    line
}

# ============================================================================
#  MODULE 5 - Vulnerability scanning
# ============================================================================
menu_vuln() {
    need_target || return; ensure_outdir
    while true; do
        clear; banner
        printf "${C_BOLD}[5] Vulnerability Scanning${C_RESET}   url: ${C_GREEN}%s${C_RESET}\n" "$TARGET_URL"; line
        cat <<EOF
  1) Nuclei - full template scan
  2) Nuclei - CVEs + exposures + misconfig only
  3) Nikto web server scan
  4) WordPress scan (wpscan)
  0) Back
EOF
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool nuclei && runlog nuclei nuclei -u "$TARGET_URL" -o "${OUTDIR}/nuclei_${DATE_TAG}.txt"; pause ;;
            2) require_tool nuclei && runlog nuclei_focus nuclei -u "$TARGET_URL" -tags cve,exposure,misconfig -severity low,medium,high,critical -o "${OUTDIR}/nuclei_focus_${DATE_TAG}.txt"; pause ;;
            3) require_tool nikto && runlog nikto nikto -h "$TARGET_URL" -o "${OUTDIR}/nikto_${DATE_TAG}.txt"; pause ;;
            4) require_tool wpscan && {
                   printf "WPScan API token (optional, ENTER to skip): "; read -r token
                   if [[ -n "$token" ]]; then
                       runlog wpscan wpscan --url "$TARGET_URL" --enumerate vp,vt,u --api-token "$token"
                   else
                       runlog wpscan wpscan --url "$TARGET_URL" --enumerate vp,vt,u
                   fi
               }; pause ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

# ============================================================================
#  MODULE 6 - Injection testing (SQLi / XSS)
# ============================================================================
menu_injection() {
    need_target || return; ensure_outdir
    while true; do
        clear; banner
        printf "${C_BOLD}[6] Injection Testing (SQLi / XSS)${C_RESET}${C_RED}  *active*${C_RESET}\n"; line
        cat <<EOF
  1) SQLi test a URL (sqlmap, single URL)
  2) SQLi crawl + test whole site (sqlmap --crawl)
  3) SQLi from a saved request file (sqlmap -r)
  4) XSS scan a URL (dalfox)
  5) XSS scan a list of URLs (dalfox file)
  0) Back
EOF
        warn "These modules send active payloads. Confirm you are in scope."
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool sqlmap && {
                   printf "Target URL with parameter (e.g. %s/item?id=1): " "$TARGET_URL"; read -r u
                   [[ -n "$u" ]] && runlog sqlmap sqlmap -u "$u" --batch --random-agent --level 2 --risk 1
               }; pause ;;
            2) require_tool sqlmap && runlog sqlmap_crawl sqlmap -u "$TARGET_URL" --batch --random-agent --crawl 2 --level 2; pause ;;
            3) require_tool sqlmap && {
                   printf "Path to request file: "; read -r rf
                   [[ -f "$rf" ]] && runlog sqlmap_req sqlmap -r "$rf" --batch --random-agent || err "File not found"
               }; pause ;;
            4) require_tool dalfox && {
                   printf "Target URL with parameter: "; read -r u
                   [[ -n "$u" ]] && runlog dalfox dalfox url "$u"
               }; pause ;;
            5) require_tool dalfox && {
                   printf "Path to URL list: "; read -r lf
                   [[ -f "$lf" ]] && runlog dalfox_file dalfox file "$lf" || err "File not found"
               }; pause ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

# ============================================================================
#  MODULE 7 - SSL / TLS analysis
# ============================================================================
menu_tls() {
    need_target || return; ensure_outdir
    while true; do
        clear; banner
        printf "${C_BOLD}[7] SSL / TLS Analysis${C_RESET}   target: ${C_GREEN}%s${C_RESET}\n" "$TARGET"; line
        cat <<EOF
  1) Full TLS audit (testssl.sh)
  2) Cipher & protocol scan (sslscan)
  3) Certificate details (openssl s_client)
  0) Back
EOF
        line; printf "Choice: "; read -r c
        case "$c" in
            1) require_tool testssl.sh && runlog testssl testssl.sh "$TARGET":443; pause ;;
            2) require_tool sslscan && runlog sslscan sslscan "$TARGET":443; pause ;;
            3) require_tool openssl && runlog cert bash -c "echo | openssl s_client -connect ${TARGET}:443 -servername ${TARGET} 2>/dev/null | openssl x509 -noout -text"; pause ;;
            0|q) return ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

# ============================================================================
#  MODULE 8 - Full automated chain
# ============================================================================
full_auto() {
    need_target || return; ensure_outdir
    clear; banner
    printf "${C_BOLD}[8] Full automated assessment chain${C_RESET}\n"; line
    warn "This runs passive recon -> fingerprint -> ports -> content -> vuln -> tls."
    warn "It can take a long time and generate active traffic."
    printf "Proceed? [y/N]: "; read -r go
    [[ "${go,,}" != "y" ]] && return

    info "=== Stage 1: Recon ==="
    recon_subdomains; recon_probe; recon_history

    info "=== Stage 2: Fingerprint ==="
    have whatweb && runlog whatweb whatweb -a 3 "$TARGET_URL"
    security_headers_audit
    have wafw00f && runlog wafw00f wafw00f "$TARGET_URL"

    info "=== Stage 3: Ports ==="
    have nmap && runlog nmap_web nmap -sV -sC -p 80,443,8080,8443 "$TARGET"

    info "=== Stage 4: Content discovery ==="
    common_files_check
    local wl="${WORDLIST_DIR}/dirb/common.txt"
    [[ -f "$wl" ]] && have ffuf && runlog ffuf ffuf -u "${TARGET_URL}/FUZZ" -w "$wl" -mc 200,301,302,401,403

    info "=== Stage 5: Vulnerability scan ==="
    have nuclei && runlog nuclei nuclei -u "$TARGET_URL" -o "${OUTDIR}/nuclei_${DATE_TAG}.txt"
    have nikto && runlog nikto nikto -h "$TARGET_URL"

    info "=== Stage 6: TLS ==="
    have testssl.sh && runlog testssl testssl.sh "$TARGET":443

    ok "Full chain finished. Results in: $OUTDIR"
    pause
}

# ============================================================================
#  MODULE 9 - Report / loot
# ============================================================================
menu_report() {
    ensure_outdir
    clear; banner
    printf "${C_BOLD}[9] Loot / Report${C_RESET}\n"; line
    printf "Loot directory: ${C_GREEN}%s${C_RESET}\n\n" "$OUTDIR"
    if [[ -d "$OUTDIR" ]]; then
        ls -lh "$OUTDIR" 2>/dev/null
        line
        printf "1) Build a combined markdown report\n2) Open loot dir in file manager\n0) Back\n"
        printf "Choice: "; read -r c
        case "$c" in
            1) build_report; pause ;;
            2) have xdg-open && xdg-open "$OUTDIR" >/dev/null 2>&1 & ;;
        esac
    else
        warn "No loot yet."
        pause
    fi
}

build_report() {
    local rep="${OUTDIR}/REPORT_${DATE_TAG}.md"
    {
        echo "# web-geddon assessment report"
        echo
        echo "- Target: \`$TARGET\`"
        echo "- URL: \`$TARGET_URL\`"
        echo "- Date: $(date)"
        echo
        echo "## Collected artifacts"
        echo
        for f in "$OUTDIR"/*.txt "$OUTDIR"/*.json; do
            [[ -f "$f" ]] || continue
            echo "### $(basename "$f")"
            echo '```'
            head -n 80 "$f"
            echo '```'
            echo
        done
    } > "$rep"
    ok "Report written: $rep"
}

# ============================================================================
#  Main menu
# ============================================================================
main_menu() {
    while true; do
        clear; banner
        printf " target : ${C_GREEN}%s${C_RESET}\n" "${TARGET:-<not set>}"
        printf " url    : ${C_GREEN}%s${C_RESET}\n" "${TARGET_URL:-<not set>}"
        printf " loot   : ${C_GREEN}%s${C_RESET}\n" "${OUTDIR:-<auto>}"
        line
        cat <<EOF
  1) Set target / URL
  2) Recon  / OSINT / DNS / subdomains
  3) Port & service scanning (nmap / naabu)
  4) Fingerprinting / tech / WAF / headers
  5) Content & directory discovery
  6) Vulnerability scanning (nuclei / nikto / wpscan)
  7) Injection testing (sqlmap / dalfox)   ${C_RED}*active*${C_RESET}
  8) SSL / TLS analysis
  9) FULL automated assessment chain
 10) Loot / build report
  t) Check installed tools
  h) Help / about
  0) Quit
EOF
        line; printf "${C_BOLD}web-geddon>${C_RESET} "; read -r choice
        case "$choice" in
            1) set_target ;;
            2) menu_recon ;;
            3) menu_ports ;;
            4) menu_fingerprint ;;
            5) menu_content ;;
            6) menu_vuln ;;
            7) menu_injection ;;
            8) menu_tls ;;
            9) full_auto ;;
            10) menu_report ;;
            t|T) check_tools ;;
            h|H) show_help ;;
            0|q|Q) clear; ok "Stay ethical. Bye."; exit 0 ;;
            *) warn "Invalid choice"; sleep 1 ;;
        esac
    done
}

show_help() {
    clear; banner
    cat <<EOF
${C_BOLD}About${C_RESET}
  web-geddon is a menu-driven orchestrator (airgeddon-style) for AUTHORIZED
  web application security assessments. It wraps mature open-source tools and
  saves every result into a per-target loot directory.

${C_BOLD}Typical workflow${C_RESET}
  1. Set target (option 1)
  2. Recon + subdomains (2)
  3. Fingerprint + WAF + headers (4)
  4. Ports (3)
  5. Content discovery (5)
  6. Vulnerability scan (6)
  7. Targeted injection testing (7)   <- only in scope!
  8. TLS audit (8)
  9. Build report (10)

${C_BOLD}Install the toolset (Kali/Debian)${C_RESET}
  Most tools: sudo apt install nmap nikto gobuster ffuf feroxbuster sqlmap \\
              whatweb wafw00f amass sslscan testssl.sh dnsutils whois
  ProjectDiscovery (needs Go):
      go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
      go install github.com/projectdiscovery/httpx/cmd/httpx@latest
      go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
      go install github.com/projectdiscovery/katana/cmd/katana@latest
  dalfox: go install github.com/hahwul/dalfox/v2@latest

${C_BOLD}Loot${C_RESET}
  ./webgeddon_loot/<target>_<timestamp>/

EOF
    pause
}

# ============================================================================
#  Entry point
# ============================================================================
main() {
    # bash version guard (needs 4+ for associative arrays / ${var,,})
    if [[ -z "${BASH_VERSINFO:-}" || "${BASH_VERSINFO[0]}" -lt 4 ]]; then
        echo "This script requires bash 4+. On macOS: brew install bash." >&2
        exit 1
    fi
    authorization_gate
    main_menu
}

main "$@"
