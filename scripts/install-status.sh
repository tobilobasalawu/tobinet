#!/bin/bash
# Installs the TobiNet status page and LED script.
# Run on the Pi, from the folder that holds tobinet-status.sh and tobinet.html:
#   sudo bash install-status.sh
set -e

if [ "$(id -u)" -ne 0 ]; then echo "Run with sudo: sudo bash install-status.sh"; exit 1; fi
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "1/4 Copying the status script and control centre page"
install -m 755 "$HERE/tobinet-status.sh" /usr/local/bin/tobinet-status.sh
# Under /app/ because RaspAP sends every other address to its dashboard
mkdir -p /var/www/html/app/tobinet
install -m 644 "$HERE/tobinet.html" /var/www/html/app/tobinet/index.html
rm -f /var/www/html/status.html /var/www/html/tobinet.html /var/www/html/tobinet.json   # old versions

echo "2/4 Creating the service (what to run)"
cat > /etc/systemd/system/tobinet-status.service <<'EOF'
[Unit]
Description=TobiNet control centre data and LEDs

[Service]
Type=oneshot
ExecStart=/usr/local/bin/tobinet-status.sh
EOF

echo "3/4 Creating the timer (run every 15 seconds)"
cat > /etc/systemd/system/tobinet-status.timer <<'EOF'
[Unit]
Description=Run TobiNet status every 15 seconds

[Timer]
OnBootSec=20s
OnUnitActiveSec=15s
AccuracySec=1s

[Install]
WantedBy=timers.target
EOF

echo "4/4 Starting it"
systemctl daemon-reload
systemctl enable --now tobinet-status.timer
/usr/local/bin/tobinet-status.sh

echo
echo "Done. Open http://10.9.141.1/app/tobinet/index.html on TobiNet."
