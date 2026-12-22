# web-geddon

Меню-утилита в стиле **airgeddon** для **авторизованного** тестирования безопасности
веб-приложений. Сама не содержит эксплойтов — оркестрирует проверенные open-source
инструменты (nmap, nuclei, ffuf, sqlmap, nikto, testssl.sh, wpscan и др.) и
складывает результаты в loot-директорию.

> ⚠️ Используйте **только** против систем, которыми владеете, или на которые есть
> письменное разрешение (ваша лаборатория, CTF, bug bounty в рамках scope, пентест).
> При запуске скрипт требует подтвердить авторизацию.

## Вариант 1 — Docker (рекомендуется, все тулы внутри)

```bash
docker build -t webgeddon .
docker run --rm -it webgeddon
```

Сохранять результаты на хост:

```bash
docker run --rm -it -v "$PWD/loot:/opt/webgeddon/webgeddon_loot" webgeddon
```

Или через docker compose (loot сохраняется в `./loot`):

```bash
docker compose build
docker compose run --rm webgeddon
```

Базовый образ — `kalilinux/kali-rolling`. В образ ставятся:

- **apt:** nmap, nikto, gobuster, ffuf, feroxbuster, sqlmap, whatweb, amass,
  sslscan, testssl.sh, dnsutils, whois, openssl, seclists/wordlists
- **pip:** wafw00f
- **gem:** wpscan
- **go:** nuclei, httpx, subfinder, katana, dnsx, naabu, dalfox, gau, waybackurls

## Вариант 2 — напрямую (Linux / Kali / WSL)

```bash
chmod +x webgeddon.sh
./webgeddon.sh
```

Установка тулсета вручную — см. раздел `h` (Help) внутри скрипта.

## Рабочий процесс

1. Set target (1)
2. Recon + subdomains (2)
3. Fingerprint + WAF + headers (4)
4. Ports (3)
5. Content discovery (5)
6. Vulnerability scan (6)
7. Injection testing (7) — только in-scope
8. TLS audit (8)
9. Report (10)

Результаты: `webgeddon_loot/<target>_<timestamp>/`
