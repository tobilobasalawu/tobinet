# TobiNet

A Raspberry Pi 5 travel router I built over Christmas 2026.

It joins hotel, train or Airbnb WiFi, then creates my own private WiFi network called **TobiNet**. My phone and laptop only ever join TobiNet. Everything they send goes through the Pi, which blocks ads and sends all traffic through an encrypted VPN tunnel.

This is an honest build log. It says what works, what doesn't yet, and what went wrong along the way.

```
Hotel WiFi  ->  Pi built-in WiFi (wlan0)
                        |
                 Raspberry Pi 5
            (ad blocker + VPN tunnel)
                        |
   USB WiFi dongle (wlan1)  ->  TobiNet  ->  my phone and laptop
```

<img src="photos/04-first-boot.jpg" alt="TobiNet: Raspberry Pi 5 in a black case with a USB WiFi dongle, first boot" width="500">

## Status

| Feature | Status |
|---|---|
| Hardware built, cooler fitted | ✅ Working |
| Raspberry Pi OS Lite 64-bit, SSH key login only | ✅ Working |
| Second WiFi radio (USB dongle) | ✅ Working, no driver install needed |
| TobiNet hotspot (RaspAP) | ✅ Working |
| Ad blocking | ✅ Working |
| VPN (WireGuard, Proton VPN free plan) | ✅ Working |
| Kill switch | ✅ Working, leak test passed |
| Control centre page and VPN warning light | ✅ Working |
| Tailscale (reach the Pi from anywhere) | ✅ Working |
| Jellyfin (offline films) | ✅ Working, tested with no internet |
| Firewall on the hotel side | ✅ Working |
| Hotel login page (captive portal) test | ⬜ Planned |

## Parts

| Part | Price |
|---|---|
| iRasptek Raspberry Pi 5 starter kit, 8GB (Pi, 27W power supply, 128GB microSD, aluminium case, active cooler, cables) | £234.99 |
| TP-Link Archer T2U Nano AC600 USB WiFi dongle | £7.02 |
| Proton VPN free plan | £0 |
| **Total** | **£242.01** |

Bought on Amazon, 30 November 2026.

<img src="photos/00-parts.jpg" alt="Parts laid out: Raspberry Pi 5 with active cooler, black aluminium case, microSD card, TP-Link USB WiFi dongle" width="400">

## How it works, in plain terms

- **Two WiFi radios.** The Pi's built-in WiFi is the way in: it joins the hotel network. The USB dongle is the way out: it broadcasts TobiNet. One radio can't comfortably do both jobs.
- **The hotel only sees one device.** My phone and laptop hide behind the Pi.
- **Ad blocking.** When a device asks "where is this ad server?", the Pi answers "nowhere", so the ad never loads.
- **VPN.** All TobiNet traffic is wrapped in an encrypted tunnel to a VPN server. The hotel sees scrambled data going to one place, not which sites I visit.
- **Kill switch.** If the VPN drops, traffic stops instead of quietly going out unprotected.

## Build log

### Phase 0: Hardware

Fitted the active cooler (two spring push-pins, no screws), plugged the fan into the FAN socket, closed the case, plugged the dongle into a **black USB 2 port**. The blue USB 3 ports give off radio noise that can interfere with 2.4 GHz WiFi.

<img src="photos/01-cooler-fitted.jpg" alt="Active cooler fitted on the Pi 5" width="320"> <img src="photos/03-dongle-in.jpg" alt="USB WiFi dongle in a black USB 2 port" width="320">

### Phase 1: Operating system

Flashed a fresh **Raspberry Pi OS Lite (64-bit)** with Raspberry Pi Imager instead of using the seller's pre-installed card, so I know exactly what's on it. Set hostname, user, WiFi and SSH in Imager before first boot, so no monitor or keyboard was ever needed.

In the commands below, replace `<username>` with the user you created in Imager.

```bash
ping tobinet.local                                   # find the Pi
ssh <username>@tobinet.local                               # log in
sudo apt update && sudo apt full-upgrade -y          # updates
sudo reboot

# SSH key login, from the Mac
ssh-keygen -t ed25519 -C "my-mac"
ssh-copy-id <username>@tobinet.local

# Turn off password login, on the Pi
echo "PasswordAuthentication no" | sudo tee /etc/ssh/sshd_config.d/00-no-password.conf
sudo systemctl restart ssh
```

Tested from a second terminal before closing the first, so I couldn't lock myself out.

### Phase 2: Second WiFi radio

The plan said this dongle needs a driver installed by hand. **It didn't.** On Linux 6.18 the driver for its chip (Realtek RTL8811AU, USB ID `2357:011e`) is built in.

```bash
lsusb        # shows the dongle
ip link      # shows wlan1
iw phy $(cat /sys/class/net/wlan1/phy80211/name) info | grep -A 8 "Supported interface modes"
             # must include "* AP", meaning it can broadcast a network
```

### Phase 3: Hotspot (RaspAP 3.6.1)

```bash
curl -sL https://install.raspap.com | bash
```

**Problem 1: the dashboard wouldn't load.** The web server started before the installer finished. Fix: `sudo systemctl restart lighttpd`.

**Problem 2: RaspAP put the hotspot on the wrong radio.** By default it uses the built-in WiFi (wlan0), the same radio connected to the internet. That left wlan0 with two jobs and two addresses, and made connections to the Pi slow and unreliable.

Fix: in the dashboard, moved the hotspot to the dongle (**wlan1**) and named it TobiNet. Then removed the leftover wlan0 hotspot settings:

```bash
sudo cp /etc/dhcpcd.conf /etc/dhcpcd.conf.bak
sudo sed -i '/^interface wlan0/,/^$/d' /etc/dhcpcd.conf
sudo mv /etc/dnsmasq.d/090_wlan0.conf ~/090_wlan0.conf.bak
sudo reboot
```

While the connection was flaky, I reached the dashboard through an SSH tunnel:

```bash
ssh -L 8080:localhost:80 <username>@tobinet.local   # then open http://localhost:8080
```

Changed the dashboard login from the default `admin` / `secret`.

### Phase 4: Ad blocking

The plan said Pi-hole. I used **RaspAP's built-in ad blocker** instead. Pi-hole and RaspAP both want to run the Pi's DNS, and running both is a common way this kind of build breaks. Pi-hole may come later.

Test:

```bash
dig +short doubleclick.net @10.9.141.1   # 0.0.0.0 means blocked
dig +short bbc.co.uk @10.9.141.1         # real addresses, normal sites still work
```

### Phase 5: VPN and kill switch

Used a WireGuard config file from **Proton VPN's free plan**. The Pi counts as one device but protects everything on TobiNet.

**Problem: VPN connected, but no website loaded.** The tunnel worked (fetching a site by its IP address worked), but name lookups failed. The Pi was asking my ISP's DNS servers, which ignore requests coming from another country. Fix: point the Pi's DNS at public servers instead. See [`configs/dnsmasq/095_upstream.conf.example`](configs/dnsmasq/095_upstream.conf.example).

```bash
printf "no-resolv\nserver=1.1.1.1\nserver=9.9.9.9\n" | sudo tee /etc/dnsmasq.d/095_upstream.conf
sudo systemctl restart dnsmasq
```

Checked with ipleak.net on my phone: traffic exits in another country, no ISP DNS servers visible.

**Kill switch.** Enabled in RaspAP when uploading the config ("Apply iptables rules" on wlan1, "Enable kill switch" on, NTP and captive portal allowed, DNS to the uplink not allowed).

**My first test was wrong.** I stopped the VPN from the dashboard and my real UK address showed up. But a proper stop also removes the kill switch rules, so that test proved nothing. What the kill switch protects against is the VPN server going silent while the tunnel is still "up", for example when hotel WiFi drops.

**The proper test:** pretend the VPN server died by blocking its address on the Pi.

```bash
sudo wg show | grep endpoint                      # find the server address
sudo iptables -I OUTPUT -d <server-ip> -j DROP    # "kill" the server
sudo wg show | grep handshake                     # wait until over 2 minutes
# phone on TobiNet: open a new site -> nothing loads = pass
sudo iptables -D OUTPUT -d <server-ip> -j DROP    # undo
```

Result: nothing loaded on my phone, not even messaging apps. No fallback to my real connection. **Pass.**

### Phase 8: Hardening

**The problem.** Every service on the Pi (SSH, the dashboard, DNS) listened on every network, including the hotel's WiFi. Any guest on the same hotel network could reach my login screen and dashboard.

```bash
sudo ss -tulpn     # list every program listening on the network
```

**The fix.** A small firewall, [`scripts/tobinet-firewall.sh`](scripts/tobinet-firewall.sh). On the uplink side (wlan0, plus eth0 and usb0 for cable and phone tethering) it only lets in replies to connections the Pi started, DHCP, and ping. Everything else is dropped, and nothing from the uplink can start a connection through the Pi to devices on TobiNet. It uses its own iptables chains, so RaspAP's rules and the kill switch are untouched. A systemd service ([`scripts/tobinet-firewall.service`](scripts/tobinet-firewall.service)) loads it at boot, after RaspAP's own rules.

Before turning it on I checked I was logged in over TobiNet, not home WiFi, so it couldn't lock me out. The rules weren't made permanent until they'd been tested, so a reboot was the way back.

**Test:** phone on my home WiFi could no longer open the Pi's dashboard. Phone on TobiNet: everything still worked.

**The Pi's own DNS.** Devices on TobiNet were fixed in Phase 5, but the Pi itself still asked the ISP's DNS, so its own updates failed with the VPN on. Fix: stop NetworkManager rewriting `/etc/resolv.conf`, and point the Pi at its own dnsmasq with Cloudflare as backup.

```bash
printf '[main]\ndns=none\n' | sudo tee /etc/NetworkManager/conf.d/90-tobinet-dns.conf
sudo systemctl reload NetworkManager
printf 'nameserver 127.0.0.1\nnameserver 1.1.1.1\n' | sudo tee /etc/resolv.conf
```

Checked: the Pi's own IPv4 and IPv6 traffic both exit in the US through the VPN.

### Phase 8: Automatic security updates

```bash
sudo apt install -y unattended-upgrades
echo "unattended-upgrades unattended-upgrades/enable_auto_updates boolean true" | sudo debconf-set-selections
sudo dpkg-reconfigure -f noninteractive unattended-upgrades
```

### Phase 6: Tailscale

Lets my phone and laptop reach the Pi from anywhere with internet, privately, without opening any port on a router. The Pi can also be an exit node: my phone's traffic goes through the Pi, then out through the Proton VPN.

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --accept-dns=false --advertise-exit-node
```

`--accept-dns=false` stops Tailscale replacing the Pi's DNS settings, which would undo the DNS fix.

**Problem 1: Tailscale couldn't log in.** Its logs showed every connection "refused" instantly. Tailscale marks its own traffic (`fwmark 0x80000`) and sends it around other VPNs. RaspAP's kill switch rejected anything leaving outside the Proton tunnel. Fix: let that marked traffic through.

**Problem 2: pages over Tailscale never loaded.** `tailscale ping` worked, but the control centre hung. Tailscale answers pings itself, but page replies come from the web server and leave through `tailscale0`, which the kill switch also rejected (it allows the VPN and local ranges, not Tailscale's `100.x` range). Fix: let traffic out to `tailscale0`.

Both fixes only cover traffic between my own devices, encrypted by Tailscale. Browsing is still covered by the kill switch. They're in [`scripts/tobinet-firewall.sh`](scripts/tobinet-firewall.sh). Trade-off I chose: if Proton drops, Tailscale still works, so I can still log in remotely and fix it.

Also: disabled key expiry for the Pi in the Tailscale admin page, and turned on IP forwarding for the exit node:

```bash
printf 'net.ipv4.ip_forward = 1\nnet.ipv6.conf.all.forwarding = 1\n' | sudo tee /etc/sysctl.d/99-tailscale.conf
sudo sysctl -p /etc/sysctl.d/99-tailscale.conf
```

Test: phone on 5G only, WiFi off, opened the control centre at the Pi's Tailscale address. Loaded.

**When to carry the Pi and when to leave it at home.** Tailscale needs internet where I am, and everything it sends comes out of my home broadband's slow upload. Good for the control centre, SSH and files. Too slow for films or everyday exit node use. With no internet (train, plane), the Pi has to come with me.

### Phase 7: Jellyfin

Installed with Jellyfin's official script, after checking its checksum:

```bash
curl -s https://repo.jellyfin.org/install-debuntu.sh -O
curl -s https://repo.jellyfin.org/install-debuntu.sh.sha256sum -O
sha256sum -c install-debuntu.sh.sha256sum
sudo bash install-debuntu.sh
```

I couldn't find my USB stick, so films live on the SD card in `/srv/media/films` (108 GB free). Setup wizard at `http://10.9.141.1:8096`: Movies library on that folder, remote connections on (Jellyfin counts Tailscale as remote), automatic port mapping off.

**Test from the brief:** phone on TobiNet with mobile data off, then cut the Pi's internet:

```bash
sudo nmcli device disconnect wlan0   # Pi has no internet, TobiNet stays up
# film plays on the phone = pass
sudo nmcli device connect wlan0
```

The film played with no internet. **Pass.**

Note on films: copying DVDs you own is not legal in the UK since 2015, and bought digital films are locked to their apps. I tested with my own video. Free, legally shareable test films exist (Blender's Big Buck Bunny, Sintel, Tears of Steel).

### Control centre page and warning light

A phone-friendly control centre, styled after shadcn/ui's dashboard, at `http://10.9.141.1/app/tobinet/index.html` shows everything at a glance: VPN state, exit country, devices on TobiNet, data used, ad blocking, temperature, a live traffic chart, a services table, a hotel login guide, and which WiFi the Pi is using for internet. Light and dark mode. Services that aren't installed yet show "Not installed yet" and light up by themselves once they are.

How it works: a script (`tobinet-status.sh`) runs every 15 seconds, writes `status.json` and sets the Pi's LEDs. The page (`tobinet.html`) reads that file every 5 seconds. It lives under `/app/` because RaspAP's web server sends every other address to its own dashboard. Everything is in one file with nothing loaded from the internet, so the page still works when the kill switch has cut the connection.

| State | Page | Pi LED | Meaning |
|---|---|---|---|
| Protected | green | green, steady | VPN up, traffic encrypted |
| Blocked | red | red, flashing | VPN server went silent, kill switch cut the internet |
| Unprotected | orange | red, steady | VPN switched off, traffic going out normally |

Files: [`scripts/`](scripts/). Install with `sudo bash install-status.sh`, remove with `sudo bash uninstall-status.sh`.

## Known issues

- **Hotel login pages and DNS.** Devices on TobiNet look up names through Cloudflare and Quad9, not the hotel. Some hotels block outside DNS until you log in, which may stop the login page appearing. To test in the hotel test.

- **Stopping the VPN on purpose turns the kill switch off too.** That's how RaspAP's rules work. It only protects against the VPN failing, not against me switching it off.

- **Speed.** TobiNet runs on 2.4 GHz 802.11n for range. At home it reached about 70% of my 8 Mbps broadband. The broadband is the bottleneck, not the Pi.
- **Range.** The dongle's antenna is small. TobiNet covers about one room.

## Decisions and scope cuts

- **RaspAP ad blocker instead of Pi-hole**, to avoid two programs fighting over DNS.
- **Proton VPN free** instead of a paid VPN, to build and test at £0. Upgrading is just swapping one file.
- **Agent harness dropped.** It was on the original plan but isn't part of what this device needs to do.

## Security

Never committed to this repo: WireGuard keys, WiFi passwords, dashboard passwords, Tailscale auth keys, API keys. The `.gitignore` blocks `.conf` files for this reason. Example configs end in `.conf.example` and contain no secrets.

## Roadmap

- [x] Hardening: firewall the hotel side (dashboard and SSH reachable from TobiNet only)
- [x] Fix the Pi's own DNS while the VPN is on
- [ ] SD card backup image
- [x] Automatic security updates
- [x] Tailscale: remote access and exit node
- [x] Jellyfin: offline films
- [ ] 5 GHz option for TobiNet
- [ ] iPhone over USB as an internet source
- [ ] Hotel login page test, using my phone's hotspot as a fake hotel
- [ ] Control centre v3: daily data usage chart, named device list
- [ ] One install script that rebuilds everything, tested on a fresh card
- [ ] Kill switch demo video
