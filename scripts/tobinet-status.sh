#!/bin/bash
# TobiNet status: checks the VPN, then updates the status page and the Pi's LEDs.
# Runs every 15 seconds (see tobinet-status.timer). Needs root for the LEDs.
#
# Three states:
#   PROTECTED   VPN interface up and talking to the server recently
#   BLOCKED     VPN interface up but the server went silent, kill switch cuts the internet
#   UNPROTECTED VPN interface down (switched off), traffic goes out normally

PAGE="/var/www/html/status.html"
STALE=180   # seconds without a handshake before we call the VPN dead

# --- Work out the VPN state ---------------------------------------------
IFACE=$(wg show interfaces 2>/dev/null | awk '{print $1}')
NOW=$(date +%s)
STATE="UNPROTECTED"
AGE=""
if [ -n "$IFACE" ]; then
  LAST=$(wg show "$IFACE" latest-handshakes 2>/dev/null | awk '{print $2}' | sort -n | tail -1)
  if [ -n "$LAST" ] && [ "$LAST" -gt 0 ]; then
    AGE=$((NOW - LAST))
    if [ "$AGE" -lt "$STALE" ]; then STATE="PROTECTED"; else STATE="BLOCKED"; fi
  else
    STATE="BLOCKED"
  fi
fi

# --- Extra details -------------------------------------------------------
COUNTRY="-"
if [ "$STATE" = "PROTECTED" ]; then
  # Fetched by IP address, so it works even if DNS is broken
  COUNTRY=$(curl -s --max-time 3 https://1.1.1.1/cdn-cgi/trace | awk -F= '/^loc=/{print $2}')
  [ -z "$COUNTRY" ] && COUNTRY="?"
fi

DEVICES=$(iw dev wlan1 station dump 2>/dev/null | grep -c '^Station')
TEMP=$(vcgencmd measure_temp 2>/dev/null | sed "s/temp=//; s/'C/ °C/")
[ -z "$TEMP" ] && TEMP="?"

DATA="-"
if [ -n "$IFACE" ]; then
  BYTES=$(wg show "$IFACE" transfer 2>/dev/null | awk '{s+=$2+$3} END {print s+0}')
  DATA=$(numfmt --to=iec --suffix=B "$BYTES" 2>/dev/null || echo "${BYTES} B")
fi

# --- Words and colours for each state ------------------------------------
case "$STATE" in
  PROTECTED)
    COLOUR="#1a7f37"; TITLE="Protected"
    TEXT="VPN is up. Everything on TobiNet is encrypted." ;;
  BLOCKED)
    COLOUR="#cf222e"; TITLE="Blocked"
    TEXT="The VPN server went silent. The kill switch has cut the internet so nothing leaks. Try another VPN country in the dashboard." ;;
  *)
    COLOUR="#bc4c00"; TITLE="Unprotected"
    TEXT="The VPN is switched off. Traffic is going out without the VPN. Turn it on in the dashboard." ;;
esac

# --- LEDs: green = ACT, red = PWR ----------------------------------------
led() { # led NAME trigger [brightness]
  local d="/sys/class/leds/$1"
  [ -d "$d" ] || return 0
  echo "$2" > "$d/trigger" 2>/dev/null
  [ -n "$3" ] && echo "$3" > "$d/brightness" 2>/dev/null
  if [ "$2" = "timer" ]; then
    echo 250 > "$d/delay_on" 2>/dev/null
    echo 250 > "$d/delay_off" 2>/dev/null
  fi
}
case "$STATE" in
  PROTECTED)   led ACT none 1; led PWR none 0 ;;
  BLOCKED)     led ACT none 0; led PWR timer ;;
  *)           led ACT none 0; led PWR none 1 ;;
esac

# --- Write the page (to a temp file first, then swap it in) --------------
TMP=$(mktemp)
cat > "$TMP" <<EOF
<!DOCTYPE html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="15">
<title>TobiNet: $TITLE</title>
<style>
 body{font-family:-apple-system,system-ui,sans-serif;margin:0;background:#f6f8fa;color:#1f2328}
 .hero{background:$COLOUR;color:#fff;padding:40px 20px;text-align:center}
 .hero h1{margin:0;font-size:44px}
 .hero p{margin:12px auto 0;max-width:420px;font-size:17px;line-height:1.4}
 .grid{display:grid;grid-template-columns:1fr 1fr;gap:12px;padding:16px;max-width:520px;margin:0 auto}
 .card{background:#fff;border-radius:12px;padding:16px;box-shadow:0 1px 2px rgba(0,0,0,.08)}
 .label{font-size:13px;color:#59636e}
 .value{font-size:24px;font-weight:600;margin-top:4px}
 .foot{text-align:center;font-size:13px;color:#59636e;padding:8px 16px 24px}
 a{color:#0969da}
</style></head><body>
<div class="hero"><h1>$TITLE</h1><p>$TEXT</p></div>
<div class="grid">
 <div class="card"><div class="label">Exit country</div><div class="value">$COUNTRY</div></div>
 <div class="card"><div class="label">Devices on TobiNet</div><div class="value">$DEVICES</div></div>
 <div class="card"><div class="label">Data through VPN</div><div class="value">$DATA</div></div>
 <div class="card"><div class="label">Pi temperature</div><div class="value">$TEMP</div></div>
</div>
<div class="foot">Updated $(date '+%H:%M:%S'). Refreshes every 15 seconds.<br><a href="/">Open RaspAP dashboard</a></div>
</body></html>
EOF
chmod 644 "$TMP"
mv "$TMP" "$PAGE"
