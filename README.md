# webbstyr-pi-image

Setup-skript för Raspberry Pi 5 med Home Assistant OS eller Supervised.  
Installerar HACS och ett komplett set av frontend-kort och integrationer automatiskt via HA REST/WebSocket API.

---

## Vad ingår?

### Frontend-kort (HACS)
| Kort | Beskrivning |
|------|-------------|
| [mini-graph-card](https://github.com/kalkih/mini-graph-card) | Minimalistiska grafer för sensorer |
| [button-card](https://github.com/custom-cards/button-card) | Kraftfullt knappsystem med templating |
| [weather-chart-card](https://github.com/mlamberts78/weather-chart-card) | Väderprognosgraf med timme/dag |
| [mushroom-cards](https://github.com/piitaya/lovelace-mushroom) | Modern och snygg kortdesign |
| [apexcharts-card](https://github.com/RomRider/apexcharts-card) | Avancerade diagram med ApexCharts |
| [stack-in-card](https://github.com/custom-cards/stack-in-card) | Stapla kort utan mellanrum |
| [lovelace-auto-entities](https://github.com/thomasloven/lovelace-auto-entities) | Dynamiska kortlistor baserade på filter |

### Integrationer (HACS)
| Integration | Beskrivning |
|-------------|-------------|
| [Nord Pool](https://github.com/custom-components/nordpool) | Elpriser från Nord Pool (stöd för SE1–SE4) |

---

## Förutsättningar

- Raspberry Pi 5 med [Home Assistant OS](https://www.home-assistant.io/installation/raspberrypi) eller Supervised
- HACS installerat och konfigurerat ([se instruktioner](https://hacs.xyz/docs/setup/download))
- Bash + `curl` + `python3` + `jq` installerat på maskinen du kör skriptet från
- En Home Assistant Long-Lived Access Token

### Skapa en token
1. Gå till `http://<din-ha-ip>:8123/profile`
2. Scrolla ned till **Long-Lived Access Tokens**
3. Klicka **Create Token**, ge den ett namn, kopiera

---

## Användning

### Alternativ 1 — Docker (enklast, inga beroenden att installera)

```bash
git clone https://github.com/Luddetrutt/webbstyr-pi-image.git
cd webbstyr-pi-image

docker build -t webbstyr-pi-setup .
docker run --rm webbstyr-pi-setup http://192.168.1.100:8123 ditt_token_här
```

### Alternativ 2 — Bash direkt

Kräver `curl`, `python3`, `jq` och Python-paketet `websockets`.

```bash
git clone https://github.com/Luddetrutt/webbstyr-pi-image.git
cd webbstyr-pi-image

chmod +x setup-pi.sh
./setup-pi.sh http://192.168.1.100:8123 ditt_token_här
```

### Exempel
```bash
# Docker
docker run --rm webbstyr-pi-setup http://homeassistant.local:8123 eyJhbGci...

# Bash
./setup-pi.sh http://homeassistant.local:8123 eyJhbGci...
```

---

## Vad skriptet gör — steg för steg

1. **Verifierar anslutning** till Home Assistant
2. **Kontrollerar HACS** — om inte installerat visas instruktioner
3. **Hämtar HACS repository-lista**
4. **Installerar frontend-korten** via HACS WebSocket API
5. **Installerar integrationer** via HACS WebSocket API
6. **Registrerar JS-resurser** i Lovelace automatiskt
7. **Laddar om Lovelace** — redo att använda direkt

---

## Felsökning

### "Kan inte nå Home Assistant"
- Kontrollera att URL och port stämmer
- Se till att token har rätt behörigheter

### Paket misslyckas med "unknown_error"
- Pi:n kan inte nå GitHub — kontrollera internetanslutning
- Installera berörda paket manuellt via HACS UI i Home Assistant

### HACS inte installerat
Kör i HA-terminalen (SSH & Web Terminal addon):
```bash
wget -O - https://get.hacs.xyz | bash -
```
Starta om HA → Lägg till HACS under Inställningar → Integrationer → kör skriptet igen.

---

## Struktur

```
webbstyr-pi-image/
├── Dockerfile     # Docker-image med alla beroenden
├── setup-pi.sh    # Huvudskript
└── README.md      # Denna fil
```

---

*Del av [WebbStyr](https://webbstyr.se) — automationsplattformar för hemmet.*
