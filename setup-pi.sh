#!/usr/bin/env bash
# =============================================================================
# setup-pi.sh — WebbStyr Pi Setup Script
# =============================================================================
# Sätter upp en ny Raspberry Pi med Home Assistant (OS eller Supervised):
#   1. Installerar HACS (om inte redan installerat)
#   2. Installerar HACS frontend-kort
#   3. Installerar HACS-integrationer
#
# Användning:
#   ./setup-pi.sh <HA_BASE_URL> <HA_TOKEN>
#
# Exempel:
#   ./setup-pi.sh http://192.168.1.100:8123 eyJhbGci...
# =============================================================================

set -euo pipefail

# ── Färger ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log()     { echo -e "${BLUE}[INFO]${NC}  $*"; }
ok()      { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*" >&2; }
die()     { error "$*"; exit 1; }

# ── Argument ─────────────────────────────────────────────────────────────────
if [[ $# -lt 2 ]]; then
  echo "Användning: $0 <HA_BASE_URL> <HA_TOKEN>"
  echo "Exempel:    $0 http://192.168.1.100:8123 eyJhbGci..."
  exit 1
fi

HA_URL="${1%/}"   # Ta bort eventuell trailing slash
HA_TOKEN="$2"

# ── Krav ─────────────────────────────────────────────────────────────────────
for cmd in curl python3 jq; do
  command -v "$cmd" &>/dev/null || die "Saknar beroende: $cmd"
done

# ── Hjälpfunktioner ───────────────────────────────────────────────────────────

ha_get() {
  # ha_get <path>
  curl -sf \
    -H "Authorization: Bearer ${HA_TOKEN}" \
    -H "Content-Type: application/json" \
    "${HA_URL}/api${1}"
}

ha_post() {
  # ha_post <path> <json_body>
  curl -sf -X POST \
    -H "Authorization: Bearer ${HA_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$2" \
    "${HA_URL}/api${1}"
}

# WebSocket helper via Python
ha_ws() {
  # ha_ws <json_command> [timeout_seconds]
  local cmd="$1"
  local timeout="${2:-60}"
  python3 - <<PYEOF
import asyncio, json, sys, os
try:
    import websockets
except ImportError:
    print(json.dumps({"success": False, "error": "websockets not installed"}))
    sys.exit(0)

TOKEN = "${HA_TOKEN}"
HOST = "${HA_URL}".replace("http://","").replace("https://","")
cmd = ${cmd}
msg_id = [1]

async def run():
    url = f"ws://{HOST}/api/websocket"
    async with websockets.connect(url, max_size=10*1024*1024) as ws:
        await ws.recv()
        await ws.send(json.dumps({"type": "auth", "access_token": TOKEN}))
        r = json.loads(await ws.recv())
        if r.get("type") != "auth_ok":
            print(json.dumps({"success": False, "error": "auth_failed"}))
            return
        cmd["id"] = msg_id[0]
        msg_id[0] += 1
        await ws.send(json.dumps(cmd))
        result = json.loads(await asyncio.wait_for(ws.recv(), timeout=${timeout}))
        print(json.dumps(result))

asyncio.run(run())
PYEOF
}

# ── 1. Verifiera HA-anslutning ────────────────────────────────────────────────
echo ""
log "Steg 1: Verifierar anslutning till Home Assistant..."

ha_version=$(ha_get "/" | python3 -c "import json,sys; print(json.load(sys.stdin).get('message','?'))" 2>/dev/null || echo "error")
if [[ "$ha_version" == "error" ]]; then
  die "Kan inte nå Home Assistant på ${HA_URL}. Kontrollera URL och token."
fi

ha_info=$(ha_get "/config")
ha_ver=$(echo "$ha_info" | python3 -c "import json,sys; print(json.load(sys.stdin).get('version','?'))")
ok "Ansluten till Home Assistant ${ha_ver}"

# ── 2. Installera HACS ───────────────────────────────────────────────────────
echo ""
log "Steg 2: Kontrollerar HACS-installation..."

# Kolla om HACS entity finns
hacs_state=$(ha_get "/states/update.hacs_update" 2>/dev/null | python3 -c "import json,sys; print(json.load(sys.stdin).get('state','missing'))" 2>/dev/null || echo "missing")

if [[ "$hacs_state" == "missing" ]]; then
  warn "HACS verkar inte vara installerat."
  log "Installerar HACS via officiellt installationsskript..."

  # HA OS / Supervised: kör via SSH-addon om tillgängligt, annars manual
  echo ""
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo "  HACS behöver installeras manuellt om SSH-addon saknas."
  echo "  Gör så här i HA-terminalen (SSH & Web Terminal addon):"
  echo ""
  echo "    wget -O - https://get.hacs.xyz | bash -"
  echo ""
  echo "  Starta sedan om HA, lägg till HACS-integrationen via UI,"
  echo "  och kör detta skript igen."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo ""
  read -rp "Är HACS installerat och klart? (j/n): " hacs_ready
  if [[ "$hacs_ready" != "j" && "$hacs_ready" != "J" ]]; then
    die "Avbryter. Kör skriptet igen när HACS är installerat."
  fi
else
  ok "HACS är installerat (state: ${hacs_state})"
fi

# ── 3. Vänta på HACS repositories ────────────────────────────────────────────
echo ""
log "Steg 3: Hämtar HACS repository-lista..."

hacs_repos_json=$(ha_ws '{"type": "hacs/repositories/list"}' 30 2>/dev/null || echo '{"success":false}')
hacs_success=$(echo "$hacs_repos_json" | python3 -c "import json,sys; print(json.load(sys.stdin).get('success','false'))")

if [[ "$hacs_success" != "True" ]]; then
  die "Kunde inte hämta HACS repos. Är HACS korrekt konfigurerat och aktiverat?"
fi

ok "HACS repository-lista hämtad"

# ── Hjälpfunktion: Installera HACS-paket ────────────────────────────────────
install_hacs_package() {
  local full_name="$1"
  local category="$2"

  # Kontrollera om redan installerat
  already=$(echo "$hacs_repos_json" | python3 -c "
import json, sys
data = json.load(sys.stdin)
repos = data.get('result', [])
pkg = next((r for r in repos if r.get('full_name') == '${full_name}'), None)
if pkg:
    print('installed' if pkg.get('installed') else 'available')
else:
    print('not_found')
")

  if [[ "$already" == "installed" ]]; then
    ok "  Redan installerat: ${full_name}"
    return 0
  fi

  if [[ "$already" == "not_found" ]]; then
    warn "  Hittades inte i HACS: ${full_name}"
    return 1
  fi

  log "  Installerar: ${full_name}..."

  # Hämta version
  repo_version=$(echo "$hacs_repos_json" | python3 -c "
import json, sys
data = json.load(sys.stdin)
repos = data.get('result', [])
pkg = next((r for r in repos if r.get('full_name') == '${full_name}'), None)
print(pkg.get('available_version', '') if pkg else '')
")

  result=$(ha_ws "{\"type\": \"hacs/repository/download\", \"repository\": \"${full_name}\", \"version\": \"${repo_version}\"}" 120 2>/dev/null || echo '{"success":false}')
  success=$(echo "$result" | python3 -c "import json,sys; print(json.load(sys.stdin).get('success',False))")

  if [[ "$success" == "True" ]]; then
    ok "  ✓ Installerat: ${full_name}"
    return 0
  else
    err_msg=$(echo "$result" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('error',{}).get('message','unknown'))")
    warn "  ✗ Misslyckades (${err_msg}): ${full_name}"
    return 1
  fi
}

# ── 4. Installera HACS Frontend-kort ────────────────────────────────────────
echo ""
log "Steg 4: Installerar HACS frontend-kort..."

FRONTEND_CARDS=(
  "kalkih/mini-graph-card"
  "custom-cards/button-card"
  "mlamberts78/weather-chart-card"
  "piitaya/lovelace-mushroom"
  "RomRider/apexcharts-card"
  "custom-cards/stack-in-card"
  "thomasloven/lovelace-auto-entities"
)

failed_cards=()
for card in "${FRONTEND_CARDS[@]}"; do
  if ! install_hacs_package "$card" "plugin"; then
    failed_cards+=("$card")
  fi
done

# ── 5. Installera HACS-integrationer ────────────────────────────────────────
echo ""
log "Steg 5: Installerar HACS-integrationer..."

INTEGRATIONS=(
  "custom-components/nordpool"
)

failed_integrations=()
for integration in "${INTEGRATIONS[@]}"; do
  if ! install_hacs_package "$integration" "integration"; then
    failed_integrations+=("$integration")
  fi
done

# ── 6. Registrera frontend-resurser ─────────────────────────────────────────
echo ""
log "Steg 6: Registrerar frontend-resurser i Lovelace..."

register_resource() {
  local js_path="$1"
  local url="/hacsfiles/${js_path}"

  # Kolla om redan registrerad
  existing=$(ha_ws '{"type": "lovelace/resources"}' 15 2>/dev/null || echo '{"success":false}')
  already_reg=$(echo "$existing" | python3 -c "
import json, sys
data = json.load(sys.stdin)
resources = data.get('result', [])
url = '${url}'
print('yes' if any(url in r.get('url','') for r in resources) else 'no')
")

  if [[ "$already_reg" == "yes" ]]; then
    ok "  Redan registrerad: ${url}"
    return
  fi

  result=$(ha_ws "{\"type\": \"lovelace/resources/create\", \"res_type\": \"module\", \"url\": \"${url}\"}" 15 2>/dev/null || echo '{"success":false}')
  success=$(echo "$result" | python3 -c "import json,sys; print(json.load(sys.stdin).get('success',False))")
  if [[ "$success" == "True" ]]; then
    ok "  Registrerad: ${url}"
  else
    warn "  Kunde inte registrera: ${url}"
  fi
}

# Registrera varje kort
declare -A CARD_JS_PATHS=(
  ["kalkih/mini-graph-card"]="mini-graph-card/mini-graph-card-bundle.js"
  ["custom-cards/button-card"]="button-card/button-card.js"
  ["mlamberts78/weather-chart-card"]="weather-chart-card/weather-chart-card.js"
  ["piitaya/lovelace-mushroom"]="lovelace-mushroom/mushroom.js"
  ["RomRider/apexcharts-card"]="apexcharts-card/apexcharts-card.js"
  ["custom-cards/stack-in-card"]="stack-in-card/stack-in-card.js"
  ["thomasloven/lovelace-auto-entities"]="lovelace-auto-entities/auto-entities.js"
)

for card in "${FRONTEND_CARDS[@]}"; do
  if [[ -n "${CARD_JS_PATHS[$card]+_}" ]]; then
    register_resource "${CARD_JS_PATHS[$card]}"
  fi
done

# ── 7. Ladda om Lovelace ─────────────────────────────────────────────────────
echo ""
log "Steg 7: Laddar om Lovelace frontend..."

ha_ws '{"type": "frontend/reload_themes"}' 10 &>/dev/null || true
ha_post "/services/browser_mod/update" '{}' &>/dev/null || true

# Lovelace reload via service
ha_post "/services/lovelace/reload_resources" '{}' &>/dev/null || true
ok "Lovelace laddas om"

# ── Sammanfattning ────────────────────────────────────────────────────────────
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "  ${GREEN}✅ Setup klar!${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "  Installerade frontend-kort:"
for card in "${FRONTEND_CARDS[@]}"; do
  if [[ " ${failed_cards[*]:-} " != *" $card "* ]]; then
    echo -e "    ${GREEN}✓${NC} $card"
  else
    echo -e "    ${RED}✗${NC} $card (misslyckades)"
  fi
done
echo ""
echo "  Installerade integrationer:"
for integration in "${INTEGRATIONS[@]}"; do
  if [[ " ${failed_integrations[*]:-} " != *" $integration "* ]]; then
    echo -e "    ${GREEN}✓${NC} $integration"
  else
    echo -e "    ${RED}✗${NC} $integration (misslyckades)"
  fi
done

if [[ ${#failed_cards[@]} -gt 0 || ${#failed_integrations[@]} -gt 0 ]]; then
  echo ""
  warn "Några paket misslyckades. Vanliga orsaker:"
  echo "  - Pi saknar internetåtkomst till GitHub"
  echo "  - HACS behöver uppdateras"
  echo "  - Installera manuellt via HACS UI i Home Assistant"
fi

echo ""
echo "  Nästa steg:"
echo "  1. Starta om Home Assistant (rekommenderas)"
echo "  2. Ladda om webbläsaren med Shift+F5"
echo "  3. Konfigurera Nord Pool-integrationen under Inställningar → Integrationer"
echo ""
