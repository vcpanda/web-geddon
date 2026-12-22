# ============================================================================
#  web-geddon - Web Application Security Framework
#  Container image with the full toolset preinstalled.
#
#  Build:  docker build -t webgeddon .
#  Run:    docker run --rm -it webgeddon
#  Keep loot on host:
#          docker run --rm -it -v "$PWD/loot:/opt/webgeddon/webgeddon_loot" webgeddon
#
#  USE ONLY against systems you own or are explicitly authorized to test.
# ============================================================================
FROM kalilinux/kali-rolling

ENV DEBIAN_FRONTEND=noninteractive \
    PATH="/root/go/bin:/usr/local/go/bin:${PATH}" \
    GOPATH="/root/go"

# ---------------------------------------------------------------------------
# 1) Base system + APT-provided security tools
# ---------------------------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
        bash ca-certificates curl wget git jq unzip \
        nmap nikto gobuster ffuf feroxbuster sqlmap \
        whatweb amass sslscan testssl.sh \
        dnsutils whois openssl \
        wordlists seclists \
        golang-go python3 python3-pip ruby ruby-dev build-essential \
    && rm -rf /var/lib/apt/lists/*

# ---------------------------------------------------------------------------
# 2) pip-provided tools
# ---------------------------------------------------------------------------
RUN pip3 install --no-cache-dir --break-system-packages \
        wafw00f \
    || pip3 install --no-cache-dir wafw00f

# ---------------------------------------------------------------------------
# 3) Ruby gem tools
# ---------------------------------------------------------------------------
RUN gem install --no-document wpscan

# ---------------------------------------------------------------------------
# 4) Go-based tools (ProjectDiscovery suite + others)
# ---------------------------------------------------------------------------
RUN go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest        && \
    go install github.com/projectdiscovery/httpx/cmd/httpx@latest             && \
    go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest  && \
    go install github.com/projectdiscovery/katana/cmd/katana@latest           && \
    go install github.com/projectdiscovery/dnsx/cmd/dnsx@latest               && \
    go install github.com/projectdiscovery/naabu/v2/cmd/naabu@latest          && \
    go install github.com/hahwul/dalfox/v2@latest                             && \
    go install github.com/lc/gau/v2/cmd/gau@latest                            && \
    go install github.com/tomnomnom/waybackurls@latest                        && \
    rm -rf /root/go/pkg /root/.cache/go-build

# ---------------------------------------------------------------------------
# 5) Download nuclei templates at build time (optional, speeds first run)
# ---------------------------------------------------------------------------
RUN nuclei -update-templates -silent || true

# ---------------------------------------------------------------------------
# 6) Install the framework
# ---------------------------------------------------------------------------
WORKDIR /opt/webgeddon
COPY webgeddon.sh /opt/webgeddon/webgeddon.sh
RUN chmod +x /opt/webgeddon/webgeddon.sh && \
    ln -sf /opt/webgeddon/webgeddon.sh /usr/local/bin/webgeddon

# Point the script's default wordlist dir at Kali's wordlists
ENV WORDLIST_DIR=/usr/share/wordlists

ENTRYPOINT ["/opt/webgeddon/webgeddon.sh"]
