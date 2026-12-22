# TobiNet

**A £242 Raspberry Pi travel router with a VPN kill switch, ad blocking, offline films and a live control centre on your phone.**

I built this over Christmas 2026 with no previous Raspberry Pi or Linux networking experience. This README is both an honest build log and a step-by-step guide, so you can build your own. It shows what works, what broke, and how I fixed it.

<img src="photos/04-first-boot.jpg" alt="TobiNet: Raspberry Pi 5 in a black case with a USB WiFi dongle, powered on" width="500">

## What it does

You're in a hotel, on a train or in an Airbnb. Instead of putting your phone and laptop on their WiFi, you:

1. Plug in the Pi.
2. The Pi joins the hotel WiFi.
3. The Pi creates **your own private WiFi network**, called TobiNet.
4. Your phone and laptop join TobiNet, never the hotel network.

Everything your devices send then goes through the Pi, which:

- **Hides your devices.** The hotel only ever sees one device: the Pi.
- **Blocks ads and trackers** for every device at once.
- **Encrypts everything** through a VPN, so the hotel can't see which sites you visit.
- **Cuts the internet if the VPN fails** (the kill switch), instead of quietly leaking.
- **Plays films with no internet at all**, from the Pi to your phone.
- **Shows its status live** on a control centre page on your phone, and on its own lights.
- **Can be reached from anywhere**, privately, when you leave it at home (Tailscale).

```
Hotel WiFi ──> Pi's built-in WiFi (wlan0)
                        │
                  Raspberry Pi 5
     firewall · ad blocker · VPN + kill switch · films
                        │
USB WiFi dongle (wlan1) ──> TobiNet ──> your phone and laptop
```

## Status

| Feature | Status |
|---|---|
| Hardware built, cooler fitted | ✅ Working |
| Operating system, key-only SSH login | ✅ Working |
| Second WiFi radio (USB dongle) | ✅ Working, no driver needed |
| TobiNet hotspot (RaspAP) | ✅ Working |
| Ad blocking | ✅ Working |
| VPN (WireGuard, Proton VPN free plan) | ✅ Working |
| Kill switch | ✅ Working, leak test passed |
| Firewall on the hotel side | ✅ Working |
| Automatic security updates | ✅ Working |
| Tailscale (reach the Pi from anywhere) | ✅ Working |
| Jellyfin (offline films) | ✅ Working, tested with no internet |
| Control centre page and status lights | ✅ Working |
| Hotel login page (captive portal) test | ⬜ Not tested yet |

## What you need

| Part | Price I paid |
|---|---|
| Raspberry Pi 5 starter kit, 8GB (iRasptek): Pi, 27W USB-C power supply, 128GB microSD card, aluminium case, active cooler, cables | £234.99 |
| TP-Link Archer T2U Nano AC600 USB WiFi dongle | £7.02 |
| Proton VPN, free plan | £0 |
| **Total** | **£242.01** |

Bought on Amazon, 30 November 2026. You also need a computer (I used a MacBook) and a phone.

<img src="photos/00-parts.jpg" alt="Parts laid out: Raspberry Pi 5 with active cooler, black aluminium case, microSD card, TP-Link USB WiFi dongle" width="420">

**Why a second WiFi dongle?** A travel router has two jobs: **receive** the hotel's WiFi and **broadcast** your own. The Pi has one built-in WiFi radio. The dongle is the second one.

## Build guide

Each step says **why** before **what**. Words in bold that you may not know are explained in the [glossary](#glossary) at the bottom.

In the commands below, replace `<username>` with the username you choose in Step 2. Lines starting with `#` are comments, not commands.

---

### Step 1: Put the hardware together

1. **Fit the active cooler.** Peel the protective film off the thermal pad. Line the cooler up over the main chip and press the two spring push-pins through the board until they click. It doesn't use screws.
2. **Plug the fan cable** into the small 4-pin socket marked **FAN**. Keep the cable away from the fan blades.
3. **Check the cooler is seated:** push it gently side to side. It shouldn't move.
4. **Fit the case.** The screws in the kit are for the case.
5. **Plug the WiFi dongle into a black USB port**, not a blue one. The blue ones are USB 3, which gives off radio noise that can interfere with 2.4 GHz WiFi. The dongle only needs USB 2.

**Don't plug in the power yet.** The card gets a fresh system first.

<img src="photos/01-cooler-fitted.jpg" alt="Active cooler fitted on the Pi 5, fan cable in the FAN socket" width="320"> <img src="photos/02-sd-card-in.jpg" alt="Underside of the case with the microSD card in its slot" width="320">

<img src="photos/03-dongle-in.jpg" alt="USB WiFi dongle in a black USB 2 port" width="320">

---

### Step 2: Put a fresh operating system on the SD card

**Why:** the kit's card came with a system already on it, but you don't know what version it is or what's been changed. A fresh one means you know exactly what's on it. It also lets you set everything up in advance, so you **never need a monitor or keyboard**.

1. Take the microSD card out of the Pi and put it in the card reader. Plug the reader into your computer.
2. Install **Raspberry Pi Imager** from [raspberrypi.com/software](https://www.raspberrypi.com/software/) (on a Mac with Homebrew: `brew install --cask raspberry-pi-imager`).
3. Open Imager and choose:
   - **Device:** Raspberry Pi 5
   - **OS:** Raspberry Pi OS (other) → **Raspberry Pi OS Lite (64-bit)**. "Lite" means no desktop. The Pi will never have a screen, so a desktop would only waste memory.
   - **Storage:** your SD card. ⚠️ **Whatever you pick here gets erased.** Unplug other USB drives first and check the size matches your card.
   - On a Mac, Imager asks for **Full Disk Access**. Allow it in System Settings → Privacy & Security. It needs this to write to the card.
4. Fill in the customisation screens:

| Screen | What I entered | Why |
|---|---|---|
| **Hostname** | `tobinet` | The Pi's name on the network. You'll reach it as `tobinet.local` instead of hunting for a number. |
| **Localisation** | London time zone, your keyboard layout | So the clock and keyboard are right. |
| **User** | Your own username and a strong password | Don't use `pi`. It was the old default, and bots try it first. Save the password in a password manager. |
| **WiFi** | Your home WiFi name and password, WPA2/WPA3 | So the Pi joins your home WiFi by itself on first boot. Imager can copy these from your Mac. |
| **Remote access** | **Enable SSH**, password authentication | SSH is how you control the Pi from your computer. We switch to key login in Step 4. |
| **Raspberry Pi Connect** | Off | A remote access service. Tailscale does this job later. |

5. Click **Write**, confirm, and wait 5 to 10 minutes until it says the write is complete.

---

### Step 3: First boot and logging in

1. Put the card back in the Pi. Plug in the **27W power supply**. There's no power button: it turns on straight away.
2. A green light flickers while it boots. **Wait 2 to 3 minutes.** The first boot sets everything up and may restart once.
3. On your computer, open **Terminal** and find the Pi:

```bash
ping tobinet.local
# replies like "64 bytes from 192.168.1.x" mean the Pi is on your network. Ctrl+C to stop.
```

4. Log in with **SSH**:

```bash
ssh <username>@tobinet.local
# type "yes" the first time, then your Pi password (nothing shows as you type)
```

Your prompt changes to `<username>@tobinet:~ $`. You're now typing commands **on the Pi**.

5. Update everything and restart:

```bash
sudo apt update && sudo apt full-upgrade -y
sudo reboot
```

---

### Step 4: Lock down logins with an SSH key

**Why:** a password can be guessed. On hotel WiFi, bots try thousands a minute. A **key** is a long random code stored on your computer, and it can't be guessed.

On your **computer** (not the Pi):

```bash
ssh-keygen -t ed25519 -C "my-mac"           # make a key. Press Enter for the default location, then set a passphrase
ssh-copy-id <username>@tobinet.local         # put the public half on the Pi
ssh <username>@tobinet.local                 # should now ask for your key passphrase, not the Pi password
```

Then turn password logins off, **on the Pi**:

```bash
echo "PasswordAuthentication no" | sudo tee /etc/ssh/sshd_config.d/00-no-password.conf
sudo systemctl restart ssh
```

⚠️ **Don't close your current SSH window until you've tested this.** Open a second terminal tab and check:

```bash
ssh <username>@tobinet.local                               # should still work with your key
ssh -o PubkeyAuthentication=no <username>@tobinet.local    # should fail with "Permission denied (publickey)"
```

The `.pub` file is safe to share. The file without `.pub` must never leave your computer. Each new computer gets its own key.

---

### Step 5: Check the second WiFi radio

**Why:** the dongle has to be able to **broadcast** a network, not just join one.

```bash
lsusb      # should list "TP-Link ... Realtek RTL8811AU [Archer T2U Nano]"
ip link    # should list wlan0 (built-in WiFi) and wlan1 (the dongle)
iw phy $(cat /sys/class/net/wlan1/phy80211/name) info | grep -A 8 "Supported interface modes"
           # must include "* AP", which means it can broadcast a network
```

**What I expected vs what happened:** I'd read that this dongle needs a driver installed by hand. **It didn't.** On this Linux version (6.18) the driver is built in. It worked as soon as it was plugged in.

---

### Step 6: Create the TobiNet hotspot (RaspAP)

**Why:** RaspAP turns the Pi into a router and gives you a web dashboard to manage it.

```bash
curl -sL https://install.raspap.com | bash
```

My answers to its questions: ad blocking **Y**, OpenVPN **N**, WireGuard **Y**, REST API **N**, VPN provider support **N**, everything marked "Recommended" **Y**. **Don't reboot at the end yet.**

**Problem 1: the dashboard wouldn't load.** The web server started before the installer finished. Fix:

```bash
sudo systemctl restart lighttpd
```

**Problem 2: RaspAP puts the hotspot on the wrong radio.** By default it uses the built-in WiFi (wlan0), which is also the radio connected to the internet. That gave wlan0 two jobs and two addresses, and made connecting to the Pi slow and unreliable.

Fix: open the dashboard at `http://tobinet.local` (default login `admin` / `secret`) → **Hotspot**:
- **Basic:** Interface **wlan1**, SSID **TobiNet**, Wireless mode **802.11n**, channel 1
- **Security:** WPA2, CCMP, and your own WiFi password

Then remove the leftover wlan0 hotspot settings and restart:

```bash
sudo cp /etc/dhcpcd.conf /etc/dhcpcd.conf.bak
sudo sed -i '/^interface wlan0/,/^$/d' /etc/dhcpcd.conf
sudo mv /etc/dnsmasq.d/090_wlan0.conf ~/090_wlan0.conf.bak
sudo reboot
```

Your phone should now see **TobiNet**. Join it, turn mobile data off, and check websites load.

**Change the dashboard login straight away:** click **admin** (top right) → **Authentication**. Everyone knows `admin` / `secret`.

If the dashboard keeps timing out before the fix, you can reach it through your SSH connection instead:

```bash
ssh -L 8080:localhost:80 <username>@tobinet.local   # then open http://localhost:8080
```

---

### Step 7: Ad blocking

**Why:** when a device asks "where is this ad server?", the Pi answers "nowhere", so the ad never loads. This works for every device on TobiNet at once.

RaspAP's ad blocker is already on from Step 6. Test it from a computer on TobiNet:

```bash
dig +short doubleclick.net @10.9.141.1   # 0.0.0.0 = blocked
dig +short bbc.co.uk @10.9.141.1         # real addresses = normal sites still work
```

It blocks banner ads, in-app ads and trackers. It **can't** block YouTube ads or sponsored posts, because they come from the same servers as the real content.

**Change from my original plan:** I planned Pi-hole. I used RaspAP's built-in blocker instead, because Pi-hole and RaspAP both want to run the Pi's DNS, and running both is a common way this kind of build breaks.

---

### Step 8: VPN and kill switch

**Why:** the VPN wraps all TobiNet traffic in an encrypted tunnel to a VPN server. The hotel sees scrambled data going to one place, not which sites you visit. The kill switch stops traffic if the tunnel fails, instead of letting it leak.

**Getting a VPN for free:** sign up for **Proton VPN's free plan**, then go to account.protonvpn.com → **Downloads → WireGuard configuration**. Platform **Router**, pick a **Free** server with a low load % and the **IPv6** tag, click **Create**, then **Download**. The Pi counts as one device but protects everything on TobiNet.

⚠️ That `.conf` file contains your private key. Never share it, screenshot it or commit it.

**In the RaspAP dashboard → WireGuard → Settings:**
- **Apply iptables rules:** on, interface **wlan1**
- **Enable kill switch:** on
  - Allow NTP outside the tunnel: **on** (the Pi needs the right time)
  - Allow DNS to the uplink DNS servers: **off** (that would leak site names to the hotel)
  - Allow captive portal login: **on** (for hotel login pages)
  - Allow the login automatically: **off**
- **Choose file:** your `.conf` → **Save settings**, then press **▶** to start it

You can upload several countries. They appear under **Configurations**, and the tick makes one active.

**Problem: VPN connected, but no website loaded.** The tunnel worked (fetching a site by its IP address worked), but looking up names failed. The Pi was asking my broadband provider's DNS servers, which ignore requests coming from another country. Fix: use public DNS servers that answer anyone ([example file](configs/dnsmasq/095_upstream.conf.example)):

```bash
printf "no-resolv\nserver=1.1.1.1\nserver=9.9.9.9\n" | sudo tee /etc/dnsmasq.d/095_upstream.conf
sudo systemctl restart dnsmasq
```

Check: on your phone (on TobiNet), [ipleak.net](https://ipleak.net) should show the VPN's country, not yours.

**Testing the kill switch, and my first test being wrong.** I first stopped the VPN from the dashboard, and my real UK address appeared. But stopping it properly also **removes** the kill switch rules, so that test proved nothing. The kill switch is for when the VPN **fails**: the tunnel is still "on" but the server has gone silent. The proper test pretends the server died:

```bash
sudo wg show | grep endpoint                      # find the VPN server's address
sudo iptables -I OUTPUT -d <server-ip> -j DROP    # pretend the server has died
sudo wg show | grep handshake                     # wait until this is over 2 minutes ago
# on your phone (on TobiNet): open a site you haven't visited. Nothing loads = pass
sudo iptables -D OUTPUT -d <server-ip> -j DROP    # undo
```

Result: nothing loaded on my phone, not even messaging apps. No fallback to my real connection. **Pass.**

---

### Step 9: Harden it

**1. Firewall the hotel side.** Every service on the Pi (SSH, the dashboard, DNS) was listening on **every** network, including the hotel's WiFi. Any stranger on that WiFi could reach the login screen.

```bash
sudo ss -tulpn     # lists everything listening on the network. "0.0.0.0" or "*" means every network
```

The fix is [`scripts/tobinet-firewall.sh`](scripts/tobinet-firewall.sh). On the hotel side (wlan0, plus eth0 and usb0 for cable and phone tethering) it only lets in replies to things the Pi itself started (VPN, updates), the Pi getting an address, and ping. Everything else is dropped, and nobody on the hotel side can reach your devices through the Pi. TobiNet stays fully open to you. It uses its own rule lists, so RaspAP's rules and the kill switch aren't touched.

⚠️ **Before switching it on, make sure you're logged in over TobiNet**, not home WiFi, or you'll cut yourself off:

```bash
echo $SSH_CONNECTION    # should mention wlan1 or start with 10.9.141
```

Install it and load it at every boot ([service file](scripts/tobinet-firewall.service)). Run these from the `scripts` folder of this repo on the Pi (`git clone https://github.com/tobilobasalawu/tobinet`). I set mine up by hand during the build. These commands do the same thing using the repo's files, but haven't yet been tested on a fresh card.

```bash
sudo install -m 755 tobinet-firewall.sh /usr/local/sbin/tobinet-firewall.sh
sudo install -m 644 tobinet-firewall.service /etc/systemd/system/tobinet-firewall.service
sudo systemctl daemon-reload
sudo systemctl enable --now tobinet-firewall.service
```

I ran the script by hand first and tested it before making it permanent, so a restart was my way back if it went wrong. Test: phone on home WiFi could no longer open the Pi's dashboard. Phone on TobiNet: everything still worked. **After this, you log into the Pi from TobiNet** (or Tailscale, Step 10), not from your home WiFi. That's the point.

**2. Fix the Pi's own DNS.** Devices on TobiNet were fixed in Step 8, but the Pi itself still asked the broadband provider's DNS, so its own updates failed with the VPN on:

```bash
printf '[main]\ndns=none\n' | sudo tee /etc/NetworkManager/conf.d/90-tobinet-dns.conf
sudo systemctl reload NetworkManager
printf 'nameserver 127.0.0.1\nnameserver 1.1.1.1\n' | sudo tee /etc/resolv.conf
curl -4 -s https://1.1.1.1/cdn-cgi/trace | grep loc=   # should show the VPN's country
```

**3. Automatic security updates.** The Pi installs security fixes by itself every day:

```bash
sudo apt install -y unattended-upgrades
echo "unattended-upgrades unattended-upgrades/enable_auto_updates boolean true" | sudo debconf-set-selections
sudo dpkg-reconfigure -f noninteractive unattended-upgrades
cat /etc/apt/apt.conf.d/20auto-upgrades   # both lines should end in "1"
```

---

### Step 10: Reach it from anywhere (Tailscale)

**Why:** Tailscale lets your phone and laptop talk to the Pi when you're **not** with it, privately, as long as you have internet. Only devices logged into your Tailscale account can find it, and no door is opened on any router. The Pi can also be an **exit node**: your phone browses through the Pi, so it gets the Pi's VPN and ad blocking from a café.

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --accept-dns=false --advertise-exit-node
# open the login link it prints, and sign in (free for personal use)
```

`--accept-dns=false` stops Tailscale replacing the DNS fix from Step 9.

**Problem 1: Tailscale couldn't log in.** Every connection was "refused" instantly. Tailscale deliberately sends its own traffic **around** other VPNs, and the kill switch blocked anything going around the VPN.

**Problem 2: pages over Tailscale never loaded.** `tailscale ping` worked, but the control centre hung. The Pi's replies went out through Tailscale's interface (`tailscale0`), and the kill switch blocked those too.

Both fixes are in the firewall script: let Tailscale's own traffic and traffic to `tailscale0` past the kill switch. This only covers traffic between your own devices, which Tailscale already encrypts. Your browsing is still covered by the kill switch. **The trade-off I chose:** if the VPN drops, Tailscale still works, so I can still log in and fix it.

Then:
- In the Tailscale admin page, on the Pi's row: **••• → Disable key expiry** (otherwise it logs out after 180 days), and **••• → Edit route settings → Use as exit node**.
- Turn on forwarding for the exit node:

```bash
printf 'net.ipv4.ip_forward = 1\nnet.ipv6.conf.all.forwarding = 1\n' | sudo tee /etc/sysctl.d/99-tailscale.conf
sudo sysctl -p /etc/sysctl.d/99-tailscale.conf
```

- Install Tailscale on your phone and laptop with the same account.

Test: phone on 5G only, WiFi off, opened the control centre at the Pi's Tailscale address (`100.x.x.x`). It loaded.

---

### Step 11: Offline films (Jellyfin)

**Why:** Jellyfin is your own private Netflix. It turns a folder of video files into an app with posters and "carry on watching", and it works with **no internet**, from the Pi straight to your phone.

Install with Jellyfin's official script, after checking it hasn't been tampered with:

```bash
curl -s https://repo.jellyfin.org/install-debuntu.sh -O
curl -s https://repo.jellyfin.org/install-debuntu.sh.sha256sum -O
sha256sum -c install-debuntu.sh.sha256sum   # must say "install-debuntu.sh: OK"
sudo bash install-debuntu.sh
```

Make a films folder (I lost my USB stick, so films live on the SD card, which had 108 GB free):

```bash
sudo mkdir -p /srv/media/films && sudo chown <username>:<username> /srv/media/films
```

Setup at `http://10.9.141.1:8096` on TobiNet: create your user, add a **Movies** library on `/srv/media/films`, leave **remote connections on** (Jellyfin counts Tailscale as remote), and turn **automatic port mapping off** (it would open a door on your router to the whole internet).

Copy a film from your computer (run this **on your computer**, not the Pi). Name it `Film Name (Year).mp4` so Jellyfin finds the right poster:

```bash
scp ~/Downloads/"Film Name (Year).mp4" <username>@tobinet.local:/srv/media/films/
```

Then Jellyfin → **Dashboard → Libraries → Scan All Libraries**. On your phone, install the Jellyfin app and add the server `http://10.9.141.1:8096`.

**No-internet test:** phone on TobiNet with mobile data off, then cut the Pi's internet:

```bash
sudo nmcli device disconnect wlan0   # the Pi has no internet; TobiNet stays up
# the film still plays on your phone = pass
sudo nmcli device connect wlan0      # reconnect
```

The film played with no internet. **Pass.**

**Where films can legally come from:** in the UK, copying DVDs you own has been illegal again since 2015, and films bought on Apple TV or Amazon are locked to their apps. Your own videos and free open films (Blender's *Big Buck Bunny*, *Sintel*, *Tears of Steel*, or public domain films on archive.org) are fine. For mainstream films on a trip, your streaming apps' download button is the easy legal route.

---

### Step 12: Control centre and status lights

**Why:** a safety feature you can't see isn't good enough. If the kill switch cuts the internet, you'd think the Pi was broken. The control centre and the Pi's lights tell you what's actually happening.

A phone-friendly page, styled after shadcn/ui's dashboard, shows: VPN state, exit country, kill switch state, devices on TobiNet, data used, a live traffic chart, ad blocking, temperature, a services table, a hotel login guide, and which WiFi the Pi is using. It has light and dark mode. Services that aren't installed show "Not installed" and light up by themselves once they are.

| State | Page | Pi light | Meaning |
|---|---|---|---|
| Protected | green | green, steady | VPN up, traffic encrypted |
| Blocked | red | red, flashing | VPN server went silent, kill switch cut the internet |
| Not protected | orange | red, steady | VPN switched off, traffic going out normally |

How it works: [`tobinet-status.sh`](scripts/tobinet-status.sh) runs every 15 seconds, writes `status.json` and sets the lights. The page, [`tobinet.html`](scripts/tobinet.html), reads that file every 5 seconds. It's one file with nothing loaded from the internet, so it still works when the kill switch has cut the connection.

Install, from the `scripts` folder on the Pi:

```bash
sudo bash install-status.sh            # remove later with: sudo bash uninstall-status.sh
```

Open `http://10.9.141.1/app/tobinet/` on TobiNet. In Safari, **Share → Add to Home Screen** makes it an app icon.

**Why `/app/`?** RaspAP's web server sends every other address to its own dashboard. Folders starting with `/app/` are left alone.

## Using it day to day

**Carry the Pi, or leave it at home?**

| Where you'll be | What to do |
|---|---|
| **No internet** (plane, train, tube) | **Take the Pi.** Your phone joins TobiNet, and films and the control centre work with zero internet. |
| **Hotel, Airbnb, café WiFi**, using it for everything | **Take the Pi.** Full VPN, ad blocking and firewall for every device. |
| **Anywhere with internet**, and you just need something from the Pi | **Leave it at home** and use Tailscale. Good for the control centre, SSH and files. Too slow for films: everything comes out of your home broadband's upload. |

**Getting online at a hotel:**
1. Plug in the Pi. TobiNet appears within 2 minutes, even with no internet.
2. Join TobiNet on your phone.
3. Open `http://10.9.141.1` → **WiFi client** → pick the hotel network → connect.
4. If the hotel has a login page, open any website (or `http://neverssl.com`) and log in.
5. Check the control centre turns green.

**Power:** there's no battery inside. In a hotel, use the 27W charger in a wall socket. On a train, a USB-C power bank works, but most can't supply the Pi 5's full power, so it may show a low-power warning.

**Turning it off:** don't just pull the plug, or you risk corrupting the SD card.

```bash
sudo shutdown -h now   # wait for the green light to stop, then unplug
```

## Problems I hit, and how I found them

| Problem | How I found it | Fix |
|---|---|---|
| RaspAP dashboard wouldn't load | Web server running, but started before the installer finished | Restart lighttpd |
| Connections to the Pi slow and dropping | Dashboard showed the built-in WiFi had **two** addresses | Move the hotspot to the dongle, remove leftover settings |
| VPN on, but no websites loaded | Fetching by IP worked, fetching by name didn't | Use public DNS servers instead of the broadband provider's |
| Kill switch test "failed" | Realised a proper VPN stop removes the kill switch rules | Test by simulating a dead server instead |
| Pi's own updates failed with the VPN on | Same DNS problem, on the Pi itself | Point the Pi at its own DNS |
| Tailscale couldn't log in | Logs: every connection "refused" instantly | Let Tailscale's traffic past the kill switch |
| Pages over Tailscale never loaded | Ping worked, pages didn't | Let replies to Tailscale devices past the kill switch |

## Known issues

- **Hotel login pages and DNS (not tested yet).** Devices on TobiNet look up names through Cloudflare and Quad9, not the hotel. Some hotels block outside DNS until you log in, which may stop their login page appearing.
- **Stopping the VPN on purpose also turns the kill switch off.** That's how RaspAP's rules work. It protects against the VPN failing, not against you switching it off. The control centre shows this as orange "Not protected".
- **Speed.** TobiNet runs on 2.4 GHz 802.11n for range. At home it reached about 70% of my 8 Mbps broadband. The broadband was the bottleneck, not the Pi.
- **Range.** The dongle's antenna is small. TobiNet covers about one room.

## Decisions and scope cuts

- **RaspAP's ad blocker instead of Pi-hole**, to avoid two programs fighting over DNS.
- **Proton VPN free** instead of a paid VPN, to build and test for £0. Upgrading is just swapping one file.
- **Tailscale allowed past the kill switch**, so remote access survives a VPN failure. The cost: the hotel can see that you use Tailscale, but not what's inside.
- **Agent harness dropped.** It was on my original plan, but it isn't part of what this device needs to do.

## Security

Never committed to this repo: VPN keys, WiFi passwords, dashboard passwords, Tailscale keys, API keys. The [`.gitignore`](.gitignore) blocks `.conf` files for this reason. Example configs end in `.conf.example` and contain no secrets. Photos had their metadata removed before upload.

## Roadmap

- [x] Firewall the hotel side
- [x] Fix the Pi's own DNS while the VPN is on
- [x] Automatic security updates
- [x] Tailscale: remote access and exit node
- [x] Jellyfin: offline films
- [ ] Hotel login page test, using my phone's hotspot as a fake hotel
- [ ] SD card backup image
- [ ] 5 GHz option for TobiNet
- [ ] iPhone over USB as an internet source
- [ ] Control centre v3: devices list, daily data chart, ads blocked counter, alerts
- [ ] One install script that rebuilds everything, tested on a fresh card
- [ ] Kill switch demo video

## Glossary

| Word | Meaning |
|---|---|
| **SSH** | A secure way to type commands into the Pi from another computer. |
| **SSH key** | A long random code stored on your computer that proves it's you. It replaces the password, and can't be guessed. |
| **Hotspot / access point (AP)** | A device that broadcasts a WiFi network for others to join. |
| **SSID** | The name of a WiFi network. |
| **wlan0 / wlan1** | The Pi's names for its two WiFi radios: built-in (wlan0, joins the hotel) and the dongle (wlan1, broadcasts TobiNet). |
| **IP address** | A device's address on a network, like `192.168.1.106`. **IPv4** is the old kind, **IPv6** the newer, longer kind. |
| **DNS** | The internet's phone book: it turns names like `bbc.co.uk` into addresses. |
| **VPN** | An encrypted tunnel from your device to a server elsewhere. Websites see the server's location, and the local WiFi sees only scrambled data. |
| **WireGuard** | The modern, fast VPN technology used here. Proton VPN and Tailscale both use it. |
| **Kill switch** | Rules that stop all traffic if the VPN fails, so nothing leaks unprotected. |
| **Firewall** | Rules deciding which connections are allowed in or out. |
| **Captive portal** | The login or "accept terms" page on hotel and café WiFi. |
| **Tailscale** | A private network that lets your own devices reach each other from anywhere. |
| **Exit node** | A device your other devices send all their internet traffic through. |
| **Jellyfin** | A free media server: your own private Netflix for your own files. |
| **sudo** | "Do this as admin." It asks for your Pi password. |
