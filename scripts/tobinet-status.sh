#!/bin/bash
# TobiNet status: checks everything every 15 seconds, writes /var/www/html/app/tobinet/status.json
# (read by the control centre page, tobinet.html) and sets the Pi's LEDs. Needs root.
#
# VPN states:
#   protected   VPN up and talking to the server recently
#   blocked     VPN up but the server went silent, kill switch cuts the internet
#   unprotected VPN switched off, traffic goes out normally

OUT="/var/www/html/app/tobinet/status.json"
STALE=180   # seconds without a handshake before the VPN counts as dead

esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
num() { [[ "$1" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] && echo "$1" || echo null; }
svc() { # svc UNIT -> running | stopped | not_installed
  if ! systemctl list-unit-files "$1.service" 2>/dev/null | grep -q "^$1.service"; then echo not_installed
  elif systemctl is-active --quiet "$1"; then echo running
  else echo stopped; fi
}

NOW=$(date +%s)

# --- VPN -------------------------------------------------------------------
IFACE=$(wg show interfaces 2>/dev/null | awk '{print $1}')
STATE="unprotected"; AGE=null; RX=0; TX=0; SERVER=""
if [ -n "$IFACE" ]; then
  LAST=$(wg show "$IFACE" latest-handshakes 2>/dev/null | awk '{print $2}' | sort -n | tail -1)
  read -r RX TX < <(wg show "$IFACE" transfer 2>/dev/null | awk '{r+=$2; t+=$3} END {print r+0, t+0}')
  SERVER=$(wg show "$IFACE" endpoints 2>/dev/null | awk '{print $2}' | head -1 | sed 's/:[0-9]*$//')
  if [ -n "$LAST" ] && [ "$LAST" -gt 0 ]; then
    AGE=$((NOW - LAST))
    if [ "$AGE" -lt "$STALE" ]; then STATE="protected"; else STATE="blocked"; fi
  else
    STATE="blocked"
  fi
fi
COUNTRY=""
if [ "$STATE" = "protected" ]; then
  # Fetched by IP address so it works even if DNS is broken
  COUNTRY=$(curl -s --max-time 3 https://1.1.1.1/cdn-cgi/trace | awk -F= '/^loc=/{print $2}')
fi

# --- Uplink: the WiFi the Pi is using for internet (wlan0) -------------------
UPLINK=$(iw dev wlan0 link 2>/dev/null | awk -F': ' '/SSID/{print $2; exit}')
SIGNAL=$(iw dev wlan0 link 2>/dev/null | awk '/signal/{print $2; exit}')

# --- Hotspot, devices, ad blocking ------------------------------------------
HOTSPOT=$(systemctl is-active --quiet hostapd && echo running || echo stopped)
DEVICES=$(iw dev wlan1 station dump 2>/dev/null | grep -c '^Station')
ADBLOCK="off"; BLOCKLIST=0
if systemctl is-active --quiet dnsmasq && ls /etc/dnsmasq.d/090_ad*block.conf >/dev/null 2>&1; then
  ADBLOCK="on"
  BLOCKLIST=$(cat /etc/raspap/adblock/domains.txt /etc/raspap/adblock/hostnames.txt 2>/dev/null | wc -l)
fi

# --- Optional services --------------------------------------------------------
JELLYFIN=$(svc jellyfin)
TS_STATE="not_installed"; TS_IP=""
if command -v tailscale >/dev/null 2>&1; then
  TS_STATE=$(tailscale status --json 2>/dev/null | jq -r '.BackendState // "stopped"' 2>/dev/null)
  [ -z "$TS_STATE" ] && TS_STATE="stopped"
  TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
fi

# --- System -----------------------------------------------------------------
TEMP=$(vcgencmd measure_temp 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)?')
UPTIME=$(awk '{print int($1)}' /proc/uptime)
LOAD=$(cut -d' ' -f1 /proc/loadavg)

# --- LEDs: green = ACT, red = PWR -------------------------------------------
led() { # led NAME TRIGGER [BRIGHTNESS]
  local d="/sys/class/leds/$1"
  [ -d "$d" ] || return 0
  echo "$2" > "$d/trigger" 2>/dev/null
  [ -n "$3" ] && echo "$3" > "$d/brightness" 2>/dev/null
  if [ "$2" = "timer" ]; then echo 250 > "$d/delay_on" 2>/dev/null; echo 250 > "$d/delay_off" 2>/dev/null; fi
}
case "$STATE" in
  protected) led ACT none 1; led PWR none 0 ;;
  blocked)   led ACT none 0; led PWR timer ;;
  *)         led ACT none 0; led PWR none 1 ;;
esac

# --- Write JSON (temp file first, then swap) -----------------------------------
TMP=$(mktemp)
cat > "$TMP" <<EOF
{
  "updated": $NOW,
  "vpn": { "state": "$STATE", "handshake_age": $AGE, "country": "$(esc "$COUNTRY")", "server": "$(esc "$SERVER")", "rx": $(num "$RX"), "tx": $(num "$TX") },
  "uplink": { "ssid": "$(esc "$UPLINK")", "signal": $(num "$SIGNAL") },
  "hotspot": { "state": "$HOTSPOT", "devices": $(num "$DEVICES") },
  "adblock": { "state": "$ADBLOCK", "blocklist": $(num "$BLOCKLIST") },
  "jellyfin": { "state": "$JELLYFIN" },
  "tailscale": { "state": "$(esc "$TS_STATE")", "ip": "$(esc "$TS_IP")" },
  "system": { "temp": $(num "$TEMP"), "uptime": $(num "$UPTIME"), "load": $(num "$LOAD") }
}
EOF
chmod 644 "$TMP"
mv "$TMP" "$OUT"
