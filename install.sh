#!/usr/bin/env bash
# Radio Station installer for Fedora (VHF/UHF: Winlink, APRS, packet).
# Run as yourself, not with sudo — it asks for your password when needed.
# Safe to re-run: it also updates Graywolf, HTCommander and Pat to their latest releases,
# and skips questions you've already answered.
set -euo pipefail

[[ $EUID -ne 0 ]] || { echo "Run this as your normal user (it will use sudo itself)."; exit 1; }
[[ "$(uname -m)" == x86_64 ]] || { echo "Radio Station needs a 64-bit Intel/AMD (x86_64) PC: Graywolf and HTCommander only publish x86_64 packages."; exit 1; }
command -v dnf >/dev/null || { echo "This installer is for Fedora (it needs dnf)."; exit 1; }

HERE=$(cd "$(dirname "$0")" && pwd)
CONF="$HERE/radio.conf"
PAT="$HOME/.local/bin/pat"
PAT_CONF="$HOME/.config/pat/config.json"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

TOTAL=11
N=0
step() { N=$((N + 1)); printf '\n\033[1m==> [%d/%d] %s\033[0m\n' "$N" "$TOTAL" "$*"; }
note() { printf '    %s\n' "$@"; }
ask()  {   # ask <prompt> <var> — fails cleanly when there's no keyboard to answer
  [[ -t 0 ]] || { echo "This installer asks a few questions; run it in a terminal."; exit 1; }
  read -rp "$1" "$2"
}
fetch() {   # fetch <out> <url> — visible progress; gives up on a stalled download and retries
  curl -fL --progress-bar --retry 3 --retry-delay 5 --connect-timeout 20 \
       --speed-limit 1024 --speed-time 60 -o "$1" "$2"
}
yes_no() {   # yes_no <question> — default yes
  local a; ask "$1 [Y/n] " a
  [[ ! "$a" =~ ^[Nn] ]]
}

cat <<EOF

Radio Station installer
=======================
This sets up Winlink email, APRS and packet radio on this computer:
  1. asks for your callsign and which radio(s) you have
  2. installs Dire Wolf, tncd, Graywolf, HTCommander and Pat (needs sudo)
  3. sets up Pat, your Winlink mail program
  4. checks everything and shows the setup steps for your radio(s)

It takes about 5 minutes. You can re-run it any time.
EOF
ask "Press Enter to start (Ctrl+C to cancel)... " _

# ---------------------------------------------------------------------------
step "Your callsign"
[[ -f "$CONF" ]] || cp "$HERE/radio.conf.example" "$CONF"
# shellcheck source=/dev/null
CALLSIGN=$(source "$CONF"; printf '%s' "${CALLSIGN:-}")
if [[ -n "$CALLSIGN" ]]; then
  note "Using $CALLSIGN from radio.conf."
else
  while [[ -z "$CALLSIGN" ]]; do
    ask "    Your callsign (without -SSID, e.g. N0CALL): " CALLSIGN
    CALLSIGN=$(printf '%s' "$CALLSIGN" | tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z0-9')
  done
  sed -i "s|^CALLSIGN=.*|CALLSIGN=\"$CALLSIGN\"|" "$CONF"
  note "Saved. Other settings are in $CONF"
fi

# ---------------------------------------------------------------------------
step "Your radio(s)"
RADIO_IDS=(digirig uvpro d75 rfoundry internet)
RADIO_NAMES=("Digirig Mobile + any FM radio" "BTECH UV-Pro" "Kenwood TH-D75 (USB or Bluetooth)"
             "RadioFoundry radio (MD-UV390, DM-32UV...)" "No radio — Winlink over the internet only")
for i in "${!RADIO_IDS[@]}"; do note "$((i + 1)). ${RADIO_NAMES[$i]}"; done
note "Everything is installed either way; this only picks which setup steps to show you."
CHOSEN=()
while (( ${#CHOSEN[@]} == 0 )); do
  ask "    Which ones? Numbers separated by spaces (e.g. 1 3): " picks
  for p in $picks; do
    [[ "$p" =~ ^[1-5]$ ]] && CHOSEN+=("${RADIO_IDS[$((p - 1))]}")
  done
done
has() { [[ " ${CHOSEN[*]} " == *" $1 "* ]]; }

# Xara: optional VARA FM modem for the Digirig, built from source.
XARA_REPO="https://github.com/9M2PJU/xara"
XARA_REV="549bf6a5463820afeb554c5b20ec712496335df4"       # the reviewed snapshot (Xara 0.1.0); upstream development has stopped
WANT_XARA=0
if has digirig; then
  if [[ -x "$HOME/.local/bin/xara" ]]; then
    WANT_XARA=1
  else
    note "" "Optional: Xara, a VARA FM modem for the Digirig (Winlink over VARA FM in Pat)." \
         "It's built from source (adds Rust, ~5 minutes), and is no longer developed upstream."
    ask "    Install Xara too? [y/N] " a
    [[ "$a" =~ ^[Yy] ]] && WANT_XARA=1
  fi
fi

# ---------------------------------------------------------------------------
step "Fedora packages: Dire Wolf, dialog (menus), Bluetooth tools, sound tools"
note "Your password is needed for the system-wide installs."
sudo dnf install -y direwolf dialog bluez alsa-utils curl python3

# ---------------------------------------------------------------------------
step "tncd (bridge for the TH-D75 and RadioFoundry radios) from its signed repository"
# tncd's 2.x RPMs are not signed individually; only the repository's index
# (repomd.xml) is signed with tncd's key. Upstream's tncd.repo still sets
# gpgcheck=1, so dnf rejects the package. This repo file checks the signed
# index instead (repo_gpgcheck=1); the index holds each package's SHA-256,
# so the download is still verified against tncd's key.
# Written every run so it replaces upstream's copy from earlier installs.
sudo tee /etc/yum.repos.d/tncd.repo >/dev/null <<'EOF'
[tncd]
name=tncd - AGWPE-to-KISS Translation Bridge
baseurl=https://tncd.dev/rpm/$basearch
enabled=1
gpgcheck=0
repo_gpgcheck=1
gpgkey=https://tncd.dev/tncd.pub
EOF
sudo dnf clean metadata --repo tncd >/dev/null 2>&1 || true
# If it still fails (e.g. the index signature doesn't check out), skip it rather than abort.
if sudo dnf install -y tncd; then
  # The menu runs its own copy per radio; keep the system-wide one off.
  sudo systemctl disable --now tncd.service 2>/dev/null || true
else
  note "!! tncd could not be installed (see the error above). Skipping it;" \
       "!! only the TH-D75 and RadioFoundry modes need it."
fi

# ---------------------------------------------------------------------------
step "Graywolf (latest release from GitHub, checksum-verified)"
tag=$(curl -fsSL https://api.github.com/repos/chrissnell/graywolf/releases/latest \
        | grep -oE '"tag_name": *"[^"]+"' | cut -d'"' -f4)
ver=${tag#v}
rpm="graywolf-$ver-1.x86_64.rpm"
fetch "$WORK/$rpm"          "https://github.com/chrissnell/graywolf/releases/download/$tag/$rpm"
fetch "$WORK/checksums.txt" "https://github.com/chrissnell/graywolf/releases/download/$tag/checksums.txt"
(cd "$WORK" && grep " $rpm\$" checksums.txt | sha256sum -c -)
sudo dnf install -y "$WORK/$rpm"
# Its package turns on a system-wide service; the menu runs Graywolf per radio instead.
sudo systemctl disable --now graywolf.service 2>/dev/null || true

# ---------------------------------------------------------------------------
step "HTCommander (latest release from GitHub)"
# The project doesn't publish checksums, so this one is downloaded as-is.
note "Downloading about 45 MB; the bar below shows progress."
fetch "$WORK/htcommander-linux-x64.rpm" \
  https://github.com/Ylianst/HTCommander/releases/latest/download/htcommander-linux-x64.rpm
sudo dnf install -y "$WORK/htcommander-linux-x64.rpm"

# ---------------------------------------------------------------------------
step "Pat (Winlink mail program, latest release from GitHub)"
# Installed for your account only, in ~/.local/bin (the pat service runs it from there).
# The project doesn't publish checksums, so this one is downloaded as-is.
tag=$(curl -fsSL https://api.github.com/repos/la5nta/pat/releases/latest \
        | grep -oE '"tag_name": *"[^"]+"' | cut -d'"' -f4)
ver=${tag#v}
fetch "$WORK/pat.tar.gz" \
  "https://github.com/la5nta/pat/releases/download/$tag/pat_${ver}_linux_amd64.tar.gz"
tar -xzf "$WORK/pat.tar.gz" -C "$WORK" --warning=no-unknown-keyword
mkdir -p "$HOME/.local/bin"
install -m 0755 "$WORK/pat_${ver}_linux_amd64/pat" "$PAT"
"$PAT" version

# ---------------------------------------------------------------------------
step "Xara (VARA FM modem for the Digirig, optional)"
if (( WANT_XARA )); then
  sudo dnf install -y cargo rust gcc alsa-lib-devel pulseaudio-libs-devel
  # Installs xara and xara-monitor into ~/.local/bin; skipped quickly if already this version.
  cargo install --locked --git "$XARA_REPO" --rev "$XARA_REV" --root "$HOME/.local" xara
  "$HOME/.local/bin/xara" --version || true
else
  note "Skipped (only for the Digirig; re-run the installer to add it)."
fi

# ---------------------------------------------------------------------------
step "Serial ports and the Digirig's device names"
sudo usermod -aG dialout "$USER"
sudo install -m 0644 "$HERE/udev/70-radio-digirig.rules" /etc/udev/rules.d/70-radio-digirig.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=tty --subsystem-match=sound
note "Your account can use serial ports after you log out and back in."

# ---------------------------------------------------------------------------
step "The radio menu, services and app-menu entry"
"$HERE/setup-user.sh"

# ---------------------------------------------------------------------------
step "Set up Pat (your Winlink mailbox)"
pat_ready() {
  [[ -f "$PAT_CONF" ]] && python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])).get("mycall") else 1)' "$PAT_CONF" 2>/dev/null
}
pat_radio_settings() {   # Pat must talk AGWPE to localhost:8000, where every bridge listens
  python3 -I - "$PAT_CONF" <<'PY'
import json, sys
p = sys.argv[1]
c = json.load(open(p))
c.setdefault("ax25", {})["engine"] = "agwpe"
c["agwpe"] = {"addr": "localhost:8000", "radio_port": 0}
json.dump(c, open(p, "w"), indent=2)
PY
}
if pat_ready; then
  note "Pat is already set up."
else
  note "Pat will ask for:"
  note "  • your callsign: type $CALLSIGN"
  note "  • your Winlink password (no account yet? make one at https://winlink.org," \
       "    or answer 'n' below and run  pat --mycall $CALLSIGN init  later)" \
       "  • your grid square, 4 or 6 characters (e.g. EM73)"
  if yes_no "    Set up Pat now?"; then
    "$PAT" --mycall "$CALLSIGN" init || note "!! Pat setup didn't finish. Run it again later:  pat --mycall $CALLSIGN init"
  else
    note "Skipped. Run it later:  pat --mycall $CALLSIGN init"
  fi
fi
if pat_ready; then
  pat_radio_settings
  systemctl --user restart pat.service 2>/dev/null || true
fi

# ---------------------------------------------------------------------------
printf '\n\033[1m==> Checking the install\033[0m\n'
PROBLEMS=0
ok()  { printf '    \033[32m✓\033[0m %s\n' "$1"; }
bad() { printf '    \033[31m✗\033[0m %s\n      → %s\n' "$1" "$2"; PROBLEMS=$((PROBLEMS + 1)); }
check_cmd() {   # check_cmd <command> <name> <fix>
  if command -v "$1" >/dev/null 2>&1 || [[ -x "$1" ]]; then ok "$2"; else bad "$2 is missing" "$3"; fi
}
check_cmd direwolf    "Dire Wolf"    "sudo dnf install direwolf"
check_cmd dialog      "dialog"       "sudo dnf install dialog"
check_cmd graywolf    "Graywolf"     "re-run ./install.sh"
check_cmd htcommander "HTCommander"  "re-run ./install.sh"
check_cmd "$PAT"      "Pat"          "re-run ./install.sh"
(( WANT_XARA )) && check_cmd "$HOME/.local/bin/xara" "Xara" "re-run ./install.sh"
if command -v tncd >/dev/null 2>&1; then
  ok "tncd"
elif has d75 || has rfoundry; then
  bad "tncd is missing (your TH-D75/RadioFoundry modes need it)" "re-run ./install.sh later"
else
  note "- tncd not installed (only the TH-D75 and RadioFoundry radios need it)"
fi
check_cmd "$HOME/.local/bin/radio" "the radio command" "./setup-user.sh"
[[ -f /etc/udev/rules.d/70-radio-digirig.rules ]] && ok "Digirig device rule" || bad "Digirig device rule is missing" "re-run ./install.sh"
getent group dialout | grep -qw "$USER" && ok "serial-port permission (active after you log out and in)" \
  || bad "not in the dialout group" "sudo usermod -aG dialout $USER"
pat_ready && ok "Pat is set up for $CALLSIGN" || bad "Pat isn't set up yet" "pat --mycall $CALLSIGN init"

# ---------------------------------------------------------------------------
printf '\n\033[1m==> Setup steps for your radio(s)\033[0m\n'
if has digirig; then cat <<'EOF'

  Digirig Mobile
    • Plug the Digirig into the laptop (unplug and replug if it already was),
      and its cable into the radio.
    • Menu: Digirig Mobile → Winlink email, 1200 baud
      (or Winlink over VARA FM, if you installed Xara).
    • If gateways never answer, raise DIGIRIG_TX_LEVEL in radio.conf;
      if Dire Wolf's received "audio level" isn't near 50, adjust DIGIRIG_RX_LEVEL.
EOF
fi
if has uvpro; then cat <<'EOF'

  BTECH UV-Pro
    • Pair the radio in GNOME Settings → Bluetooth.
    • Menu: BTECH UV-Pro → HTCommander, then connect to the radio in its window.
    • To use Pat with it: in HTCommander, File → Settings → Services →
      enable AGWPE Server on port 8000 (one time).
EOF
fi
if has d75; then cat <<'EOF'

  Kenwood TH-D75
    • On the radio, Menu 983 sets the KISS interface: USB or Bluetooth.
    • USB: use a data-capable USB-C cable.
      Bluetooth: pair it in GNOME Settings → Bluetooth first; the menu asks
      which paired device is the radio the first time.
    • The menu tunes band A to the gateway you pick and switches the TNC to
      KISS for you; "radio stop" puts the radio back the way it was.
EOF
fi
if has rfoundry; then cat <<'EOF'

  RadioFoundry radio
    • On the radio: Tools > APRS → KISS on USB: On, KISS mode: Packet.
    • Tune the gateway's FM channel, plug in the programming cable.
EOF
fi
if has internet; then cat <<'EOF'

  Internet only
    • Menu: Internet only → Winlink email; in Pat, Connect → Telnet.
EOF
fi
cat <<'EOF'

  Finding a gateway near you:  pat rmslist -m packet -s
EOF

# ---------------------------------------------------------------------------
if (( PROBLEMS )); then
  printf '\n\033[1mInstalled, with %d problem(s) above to fix.\033[0m\n' "$PROBLEMS"
else
  printf '\n\033[1mAll installed.\033[0m\n'
fi
cat <<'EOF'

Last step: log out and back in (so your account can use the serial ports).
Then open "Radio Station" from the app menu, or run:  radio
EOF
