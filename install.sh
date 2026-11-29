#!/usr/bin/env bash
# Radio Station installer for Fedora (VHF/UHF: Winlink, APRS, packet).
# Run as yourself, not with sudo — it asks for your password when needed.
# Safe to re-run: it also updates Graywolf and HTCommander to their latest releases.
set -euo pipefail

[[ $EUID -ne 0 ]] || { echo "Run this as your normal user (it will use sudo itself)."; exit 1; }
[[ "$(uname -m)" == x86_64 ]] || { echo "Radio Station needs a 64-bit Intel/AMD (x86_64) PC: Graywolf and HTCommander only publish x86_64 packages."; exit 1; }
command -v dnf >/dev/null || { echo "This installer is for Fedora (it needs dnf)."; exit 1; }

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

step "Your settings (radio.conf)"
if [[ ! -f "$HERE/radio.conf" ]]; then
  cp "$HERE/radio.conf.example" "$HERE/radio.conf"
fi
# shellcheck source=/dev/null
CALLSIGN=$(source "$HERE/radio.conf"; printf '%s' "${CALLSIGN:-}")
while [[ -z "$CALLSIGN" ]]; do
  read -rp "Your callsign: " CALLSIGN
  CALLSIGN=$(printf '%s' "$CALLSIGN" | tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z0-9-')
done
sed -i "s|^CALLSIGN=.*|CALLSIGN=\"$CALLSIGN\"|" "$HERE/radio.conf"
echo "Callsign: $CALLSIGN  (other settings: $HERE/radio.conf)"

step "Fedora packages: Dire Wolf, dialog (menus), Bluetooth tools, sound tools"
sudo dnf install -y direwolf dialog bluez alsa-utils curl python3

step "tncd (bridge for the TH-D75 and RadioFoundry radios) from its signed repository"
if [[ ! -f /etc/yum.repos.d/tncd.repo ]]; then
  sudo curl -fsSL https://tncd.dev/rpm/tncd.repo -o /etc/yum.repos.d/tncd.repo
fi
# tncd is only needed for the TH-D75 and RadioFoundry radios. If its package fails the signature
# check (tncd 2.0.0 was published unsigned), skip it rather than abort.
TNCD_SKIPPED=0
if sudo dnf install -y tncd; then
  # The menu runs its own copy per radio; keep the system-wide one off.
  sudo systemctl disable --now tncd.service 2>/dev/null || true
else
  TNCD_SKIPPED=1
  echo "!! tncd could not be installed (see the error above). Skipping it;"
  echo "!! only the TH-D75 modes need it. Everything else will still work."
fi

step "Graywolf (latest release from GitHub, checksum-verified)"
tag=$(curl -fsSL https://api.github.com/repos/chrissnell/graywolf/releases/latest \
        | grep -oE '"tag_name": *"[^"]+"' | cut -d'"' -f4)
ver=${tag#v}
rpm="graywolf-$ver-1.x86_64.rpm"
curl -fsSL -o "$WORK/$rpm"          "https://github.com/chrissnell/graywolf/releases/download/$tag/$rpm"
curl -fsSL -o "$WORK/checksums.txt" "https://github.com/chrissnell/graywolf/releases/download/$tag/checksums.txt"
(cd "$WORK" && grep " $rpm\$" checksums.txt | sha256sum -c -)
sudo dnf install -y "$WORK/$rpm"
# Its package turns on a system-wide service; the menu runs Graywolf per radio instead.
sudo systemctl disable --now graywolf.service 2>/dev/null || true

step "HTCommander (latest release from GitHub)"
# The project doesn't publish checksums, so this one is downloaded as-is.
curl -fsSL -o "$WORK/htcommander-linux-x64.rpm" \
  https://github.com/Ylianst/HTCommander/releases/latest/download/htcommander-linux-x64.rpm
sudo dnf install -y "$WORK/htcommander-linux-x64.rpm"

step "Pat (Winlink mail client, latest release from GitHub)"
# Installed for your account only, in ~/.local/bin (the pat service runs it from there).
# The project doesn't publish checksums, so this one is downloaded as-is.
tag=$(curl -fsSL https://api.github.com/repos/la5nta/pat/releases/latest \
        | grep -oE '"tag_name": *"[^"]+"' | cut -d'"' -f4)
ver=${tag#v}
curl -fsSL -o "$WORK/pat.tar.gz" \
  "https://github.com/la5nta/pat/releases/download/$tag/pat_${ver}_linux_amd64.tar.gz"
tar -xzf "$WORK/pat.tar.gz" -C "$WORK" --warning=no-unknown-keyword
mkdir -p "$HOME/.local/bin"
install -m 0755 "$WORK/pat_${ver}_linux_amd64/pat" "$HOME/.local/bin/pat"
"$HOME/.local/bin/pat" version

step "Serial port access for your account (dialout group)"
sudo usermod -aG dialout "$USER"

step "Digirig device names (udev rule)"
sudo install -m 0644 "$HERE/udev/70-radio-digirig.rules" /etc/udev/rules.d/70-radio-digirig.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=tty --subsystem-match=sound

step "Your account setup (no sudo)"
"$HERE/setup-user.sh"

cat <<'EOF'

All installed.

Next:
  1. Log out and back in (so the serial-port permission takes effect).
  2. Set up Pat once:  pat init   (callsign, Winlink password, grid square)
  3. Unplug and replug the Digirig if it was connected.
  4. Open "Radio Station" from the app menu, or run:  radio
EOF

if (( TNCD_SKIPPED )); then
  cat <<'EOF'

Note: tncd was skipped, so the TH-D75 and RadioFoundry Winlink modes won't start yet.
Re-run this installer later to try again (once tncd publishes a signed package).
EOF
fi
