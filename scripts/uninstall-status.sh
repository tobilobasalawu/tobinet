#!/bin/bash
# Removes the TobiNet status page and gives the LEDs back to the Pi.
#   sudo bash uninstall-status.sh
systemctl disable --now tobinet-status.timer 2>/dev/null
rm -f /etc/systemd/system/tobinet-status.service /etc/systemd/system/tobinet-status.timer
rm -f /usr/local/bin/tobinet-status.sh /var/www/html/status.html /var/www/html/tobinet.html /var/www/html/tobinet.json
rm -rf /var/www/html/app/tobinet
systemctl daemon-reload
echo mmc0 > /sys/class/leds/ACT/trigger 2>/dev/null
echo default-on > /sys/class/leds/PWR/trigger 2>/dev/null
echo "Removed. LEDs reset to normal."
