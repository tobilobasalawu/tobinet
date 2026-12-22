#!/bin/bash
# TobiNet firewall: blocks strangers on the uplink side (hotel WiFi, ethernet, phone tethering).
# TobiNet (wlan1) stays fully open. Safe to run again: it rebuilds its own rules each time.
#
# On the uplink side it only allows:
#   - replies to connections the Pi started itself (VPN, updates, time sync)
#   - the Pi getting an address from the hotel (DHCP)
#   - ping and other control messages the internet needs to work properly
# Everything else coming in from the uplink is dropped, and nobody on the uplink
# can start a connection through the Pi to your devices on TobiNet.

UPLINKS="wlan0 eth0 usb0"

for IPT in iptables ip6tables; do
  if [ "$IPT" = iptables ]; then DHCP=68; ICMP=icmp; else DHCP=546; ICMP=ipv6-icmp; fi

  # Our own chains, so we never touch RaspAP's or the kill switch's rules
  $IPT -N TOBINET_IN  2>/dev/null; $IPT -F TOBINET_IN
  $IPT -N TOBINET_FWD 2>/dev/null; $IPT -F TOBINET_FWD

  for IF in $UPLINKS; do
    $IPT -A TOBINET_IN -i "$IF" -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
    $IPT -A TOBINET_IN -i "$IF" -p udp --dport "$DHCP" -j RETURN
    $IPT -A TOBINET_IN -i "$IF" -p "$ICMP" -j RETURN
    $IPT -A TOBINET_IN -i "$IF" -j DROP

    $IPT -A TOBINET_FWD -i "$IF" -m conntrack --ctstate NEW -j DROP
  done

  # Put our chains first, once
  $IPT -C INPUT   -j TOBINET_IN  2>/dev/null || $IPT -I INPUT 1   -j TOBINET_IN
  $IPT -C FORWARD -j TOBINET_FWD 2>/dev/null || $IPT -I FORWARD 1 -j TOBINET_FWD
done

echo "TobiNet firewall on: uplink side ($UPLINKS) locked, TobiNet open."
