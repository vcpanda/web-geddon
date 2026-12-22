# web-geddon

An **airgeddon-style** menu-driven framework for **authorized** web application
security testing. It ships no exploits of its own — it orchestrates mature
open-source tools (nmap, nuclei, ffuf, sqlmap, nikto, testssl.sh, wpscan, etc.)
and stores every result in a per-target loot directory.

> ⚠️ Use **only** against systems you own or are explicitly authorized to test
> (your own lab, a CTF, an in-scope bug-bounty asset, or a pentest engagement
> with written permission). On startup the script requires you to confirm
> authorization. Unauthorized testing is illegal.

## Option 1 — Docker (recommended, all tools bundled)

```bash
docker build -t webgeddon .
docker run --rm -it webgeddon
```

Persist results to the host:

```bash
docker run --rm -it -v "$PWD/loot:/opt/webgeddon/webgeddon_loot" webgeddon
```

Or via docker compose (loot is saved to `./loot`):

```bash
docker compose build
docker compose run --rm webgeddon
```

Base image is `kalilinux/kali-rolling`. The image installs:

- **apt:** nmap, nikto, gobuster, ffuf, feroxbuster, sqlmap, whatweb, amass,
  sslscan, testssl.sh, dnsutils, whois, openssl, seclists/wordlists
- **pip:** wafw00f
- **gem:** wpscan
- **go:** nuclei, httpx, subfinder, katana, dnsx, naabu, dalfox, gau, waybackurls

## Option 2 — run directly (Linux / Kali / WSL)

```bash
chmod +x webgeddon.sh
./webgeddon.sh
```

For manual toolset installation, see the `h` (Help) section inside the script.

## Workflow

1. Set target (1)
2. Recon + subdomains (2)
3. Fingerprint + WAF + headers (4)
4. Ports (3)
5. Content discovery (5)
6. Vulnerability scan (6)
7. Injection testing (7) — in-scope only
8. TLS audit (8)
9. Report (10)

Results: `webgeddon_loot/<target>_<timestamp>/`
