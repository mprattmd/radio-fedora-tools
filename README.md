# Radio Station

One menu for VHF/UHF Winlink email, APRS and packet on Fedora, for:

| Radio | Bridge on the laptop | Modes |
|---|---|---|
| Digirig Mobile + any FM radio | Dire Wolf, Graywolf, or Xara | Winlink 1200/9600, Winlink over VARA FM (Xara, optional), APRS + packet terminal, Winlink via Graywolf (experimental) |
| BTECH UV-Pro | HTCommander | HTCommander with its own Winlink, or Winlink in Pat through HTCommander |
| Kenwood TH-D75 (USB or Bluetooth) | tncd, or Graywolf | Winlink 1200/9600, APRS + packet terminal, Winlink via Graywolf (experimental); the menu tunes the radio for you |
| RadioFoundry radio (USB, KISS packet mode) | tncd | Winlink |
| No radio | — | Winlink over the internet (Telnet) |

Winlink mail normally lives in **Pat** (http://localhost:8081); with the UV-Pro you can also use HTCommander's built-in Winlink, which keeps its own separate mailbox. Every bridge offers the
same AGWPE connection on `localhost:8000`, so Pat never needs reconfiguring; the
menu just makes sure only one bridge runs at a time.

## Requirements

- Fedora Linux on a 64-bit Intel/AMD PC (x86_64)
- An account with sudo rights
- Internet access while installing

## Install

    git clone https://github.com/mprattmd/radio-fedora-tools.git ~/radio
    cd ~/radio
    ./install.sh             # asks for your callsign, then for sudo

The installer walks you through setup: it asks for your callsign and which
radio(s) you have, installs everything, runs Pat's first-time setup (have your
Winlink password and grid square ready), checks that everything installed, and
then shows the setup steps for your radio(s). It's safe to re-run; each run also
updates the downloaded programs to their latest releases. It installs:

| Program | From | Used for |
|---|---|---|
| Dire Wolf, dialog, bluez, alsa-utils | Fedora packages | Digirig modem, the menu, Bluetooth, sound levels |
| tncd | tncd.dev signed RPM repository | TH-D75 and RadioFoundry bridge |
| Graywolf | GitHub latest release (checksum-verified) | APRS station, packet terminal |
| HTCommander | GitHub latest release | UV-Pro control and bridge |
| Pat | GitHub latest release, into `~/.local/bin` | Winlink mail |
| Xara (optional, Digirig only) | built from source with Rust, into `~/.local/bin` | VARA FM modem for Pat |

It also adds you to the `dialout` group (serial ports), installs the Digirig udev
rule, the user services, the `radio` command and the app-menu entry.

After installing:

1. Log out and back in (for serial-port access).
2. Start **Radio Station** from the app menu, or run `radio`. On a tablet, use
   **Radio Station (Touch)** instead (or run `radio-touch`); see [Touchscreen](#touchscreen-tablets).

If you skipped Pat's setup during install, run `pat --mycall YOURCALL init` before using Winlink. (Pat 1.0.1 exits with "Missing mycall" if you run plain `pat init` before it has a callsign.)

The repository can live anywhere, but `~/radio` is assumed in the docs. If you move
it later, re-run `./setup-user.sh` from the new place.

## Update

    cd ~/radio && git pull && ./install.sh

Your `radio.conf` isn't tracked by git, so updates never overwrite it.

## Uninstall

    radio stop
    systemctl --user disable --now pat.service
    systemctl --user stop radio-touch.service
    rm ~/.local/bin/radio ~/.local/bin/radio-touch ~/.local/bin/pat
    rm ~/.local/share/applications/radio.desktop ~/.local/share/applications/radio-touch.desktop
    rm ~/.config/systemd/user/pat.service ~/.config/systemd/user/radio-*.service
    sudo rm /etc/udev/rules.d/70-radio-digirig.rules
    sudo dnf remove graywolf htcommander tncd     # optional

Pat's mail and settings stay in `~/.config/pat` and `~/.local/share/pat`.

## Use

    radio                    # menu (also "Radio Station" in the app menu)
    radio digirig winlink    # start a mode directly
    radio status             # what's running
    radio stop               # stop all bridges
    radio list               # every radio and mode
    radio-touch              # the same menu as a touchscreen page

### Touchscreen (tablets)

**Radio Station (Touch)** in the app menu (or `radio-touch`) opens the menu as a
full-window page at http://127.0.0.1:8082, made for 7–10" tablets: big keys for
each radio and mode, a status display showing what's running, and a Stop key that's
always there. Radios that can be detected show whether they're plugged in, and the
display warns when a USB port keeps dropping (a sign of RF getting into the cable).
Press F11 in the browser for full screen.

The page runs the same `radio` command as the terminal menu, so the two never
disagree. It only listens on this computer (127.0.0.1) and only accepts actions
from its own page. Graywolf's one-time admin password is set in a terminal
window; the page opens one for you.

## Files

- `radio.conf.example` — settings template; the installer copies it to `radio.conf`
  (your callsign and radio settings, not tracked by git)
- `bin/radio` — the menu (terminal)
- `bin/radio-touch`, `touch/index.html` — the touchscreen page (service: `radio-touch`)
- `bin/d75` — TH-D75 control: tune, KISS on/off, restore, status, Bluetooth KISS relay
- `templates/` — Dire Wolf, tncd and Xara configs (filled in from radio.conf when a mode starts;
  the generated copies go in `~/.local/state/radio/`)
- `systemd/` — user services: `radio-direwolf@`, `radio-tncd@`, `radio-graywolf@`, `radio-d75bridge`, `radio-xara`, `pat`
- `udev/` — gives the Digirig stable names: `/dev/digirig-ptt` and sound card `DIGIRIG`
- Graywolf keeps one saved setup per radio in `~/.local/share/radio/graywolf-<radio>/`

## One-time setup in each program

- **Pat:** `pat --mycall YOURCALL init` (callsign, Winlink password, grid square).
- **HTCommander:** File → Settings → Services → enable **AGWPE Server**, port 8000.
- **Graywolf:** the first time you pick a Graywolf mode for a radio, the menu asks for an
  admin password and then shows a short checklist. Full steps: [Graywolf setup](#graywolf-setup).
- **TH-D75:** Menu 983 sets the KISS interface (USB or Bluetooth). For Bluetooth, pair it in
  GNOME Settings first. The menu switches the TNC to KISS itself (see below).
- **RadioFoundry radio:** Tools > APRS: KISS on USB **On**, KISS mode **Packet**; tune the gateway's FM channel.
- **UV-Pro:** HTCommander connects to it over Bluetooth directly.

## Graywolf setup

Graywolf keeps a separate setup for each radio, so do this once per radio. Start the
radio's Graywolf mode from the menu (for the TH-D75 this also tunes 144.390 and turns
KISS on), set the admin password when asked, then open http://localhost:8080 and sign in.

### TH-D75 (Bluetooth or USB)

1. **Station callsign:** Settings → Station Callsign. Your callsign with an SSID, e.g.
   `-7` (handheld) or `-9` (mobile). Save.
2. **Channel for the radio:** Radio → Channels → **+ Add Channel**.
   - Choose **KISS-TNC only** at the top (the audio and modem fields disappear, which is expected).
   - Name it `TH-D75`, channel number **1**. Save. It shows "Unbound" until step 3.
3. **Connect to the radio:** Interfaces → KISS TNC → **+ Add Interface**.
   - Bluetooth: Interface Type **TCP Client** (not "TCP", which is a server),
     Remote Host `127.0.0.1`, Remote Port `8002`. The menu runs a relay on that port,
     since Graywolf can't open Bluetooth itself on Linux.
   - USB: Interface Type **Serial**, the radio's device (e.g. `/dev/ttyACM0`).
   - Channel **TH-D75 (1)**, Mode **TNC** (not Modem).
   - Leave **Transmit from digipeater / beacon / iGate to this interface** checked.
   - Save. It should show **Connected**, and the channel **● Live**.
4. **Messages:** set the TX channel to **1** (it defaults to 0, which doesn't exist).
5. **Position beacon** (optional, transmits): APRS → Beacons → **+ Add Beacon**.
   - Type **position**, Channel **1**, Send to **RF only**.
   - Turn **GPS off** and enter your latitude and longitude. Graywolf has no GPS here,
     so a GPS beacon fails with "no GPS fix available".
   - Path `WIDE1-1` and every `1800` seconds are fine for a handheld.
   - Click **Beacon Now**, then look up your callsign on [aprs.fi](https://aprs.fi) to confirm
     it went out. "Beacon sent" in Graywolf only means it reached the radio.
6. **iGate** (optional): relays what you hear to APRS-IS; needs your APRS-IS passcode.

### Digirig

1. Station callsign, as above.
2. Audio device: **DIGIRIG** (the Digirig's USB sound card).
3. Channel 0: Modem mode, 1200 baud, on that audio device.
4. Push-to-talk: serial **RTS** on `/dev/digirig-ptt`.
5. Messages TX channel and beacons as above, on channel 0.

### Winlink through Graywolf (experimental)

For the "Winlink via Graywolf" modes, also turn on the **AGW Interface**: enabled, listen
`127.0.0.1:8000`, callsigns: your callsign. On the Digirig, set channel 0's mode to
**APRS + Packet**.

### If it doesn't connect

- TH-D75 over Bluetooth: `journalctl --user -u radio-d75bridge -f` should show
  "client connected" when Graywolf dials in. If the relay can't reach the radio, something
  else has its Bluetooth link: run `radio stop` and start the mode again.
- Graywolf's own log: `journalctl --user -u radio-graywolf@<radio> -f`
  (`d75bt`, `d75` or `digirig`).

## Xara: Winlink over VARA FM (Digirig)

[Xara](https://github.com/9M2PJU/xara) is an open-source modem that speaks the VARA protocol,
so Pat can use VARA FM gateways through the Digirig without Windows. It's optional: the
installer offers it when you pick the Digirig, then builds it with Rust (a few minutes).

- **Menu:** Digirig Mobile → Winlink email over VARA FM. The menu starts Xara, points Pat at
  it, and lists the nearest VARA FM gateways. Tune the radio to one, then in Pat:
  Connect → VARA FM → the gateway's callsign.
- **Settings** in `radio.conf`: `XARA_FM` (`narrow` for mic/speaker jacks, `wide` only with
  a flat-audio data port) and `XARA_DRIVE_DB` (transmit drive). The Digirig levels apply too.
- **Web page:** http://127.0.0.1:8083 (the link with its access token is in
  `journalctl --user -u radio-xara`).
- **Status:** the original author stopped developing Xara in November 2026 and removed it
  from their repository. The installer builds a fixed, reviewed snapshot (0.1.0) from the
  9M2PJU copy. It was tested against VARA FM 4.4, but won't get fixes. It runs in the free-speed mode
  only; the `registered` build option isn't used.

## TH-D75: automatic tuning

The menu controls the TH-D75 over the same USB or Bluetooth link (`bin/d75`):

- **Winlink modes** list the packet gateways nearest you (from `pat rmslist`, so Pat needs
  your grid square) at the speed you picked. Choose one and the radio's band A is set to
  VFO, FM, simplex, no tones, on that frequency, at high power (`D75_POWER`), with the
  TNC in KISS mode. The closing
  message tells you which callsign to connect to in Pat.
- **APRS (Graywolf)** tunes band A to `APRS_FREQ` (144.390 by default).
- **Stopping** (`radio stop`, or switching modes) takes the TNC out of KISS and puts band A
  back the way it was, including D-STAR/DR mode. Set `D75_RESTORE="no"` to leave it tuned.
- **Radio status** and **Put the radio back** are in the TH-D75 menu, or:
  `radio d75bt d75status`, `radio d75bt d75restore` (or `d75usb`).
- **Graywolf over Bluetooth:** Graywolf can't open Bluetooth on Linux, so the menu runs a
  small relay (`radio-d75bridge`) on `127.0.0.1:8002`. See [Graywolf setup](#graywolf-setup).
- **9600 baud:** also set the radio's own KISS data speed to 9600.

`bin/d75` also works on its own, e.g. `d75 --bt AA:BB:CC:DD:EE:FF status` or
`d75 --serial /dev/ttyACM0 tune 145.050 --kiss`. It was tested on a TH-D75A (firmware 1.03).

## Ports

| Port | Used by |
|---|---|
| 8000 | the active bridge (AGWPE) — Pat connects here |
| 8001 | Dire Wolf KISS (when Dire Wolf is the bridge) |
| 8002 | TH-D75 Bluetooth KISS relay (Graywolf over Bluetooth) |
| 8080 | Graywolf web page |
| 8083 | Xara web page |
| 8300, 8301 | Xara VARA command and data ports — Pat's VARA FM connects here |
| 8081 | Pat web page |
| 8082 | Radio Station touch page |

The Digirig udev rule is adapted from
[EmComm Tools OS Community](https://github.com/thetechprepper/emcomm-tools-os-community)
(Apache-2.0, The Tech Prepper LLC).

## License

MIT — see [LICENSE](LICENSE). The Digirig udev rule is adapted from Apache-2.0 code;
its notice is kept in the rule file and in LICENSE.
