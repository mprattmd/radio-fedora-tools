#!/usr/bin/env bash
# Links Radio Station into your account. No sudo needed. Safe to re-run
# after editing anything in systemd/ or applications/.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
UNITS="$HOME/.config/systemd/user"

mkdir -p "$HOME/.local/bin" "$UNITS" "$HOME/.local/share/applications" \
         "$HOME/.local/state/radio" "$HOME/.local/share/radio"

chmod +x "$HERE/bin/radio" "$HERE/install.sh" "$HERE/setup-user.sh"
ln -sfn "$HERE/bin/radio" "$HOME/.local/bin/radio"

# Retire the earlier stand-alone Dire Wolf service (replaced by radio-direwolf@).
if [[ -f "$UNITS/direwolf.service" ]]; then
  systemctl --user disable --now direwolf.service 2>/dev/null || true
  rm -f "$UNITS/direwolf.service"
fi

# Install the services (copied, so systemd treats them as normal user units).
for u in "$HERE"/systemd/*.service; do
  install -m 0644 "$u" "$UNITS/$(basename "$u")"
done
systemctl --user daemon-reload

# Pat's web page stays up at login; the radio bridges are only started by the menu.
systemctl --user enable pat.service >/dev/null 2>&1
systemctl --user try-restart pat.service

install -m 0644 "$HERE/applications/radio.desktop" "$HOME/.local/share/applications/radio.desktop"

echo "Radio Station linked: 'radio' command, services, and app-menu entry are in place."
