#!/bin/bash
# Instalador de una sola vez. Ejecutar en Terminal del Mac:
#   sudo bash ./mac-setup/install-keep-awake.sh
# Desinstalar:
#   sudo bash ./mac-setup/install-keep-awake.sh --uninstall
set -euo pipefail

LABEL="com.example.keep-awake-on-ac"
DAEMON="/usr/local/bin/keep-awake-on-ac.sh"
PLIST="/Library/LaunchDaemons/${LABEL}.plist"
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ "${1:-}" = "--uninstall" ]; then
  launchctl bootout "system/${LABEL}" 2>/dev/null || true
  rm -f "$PLIST" "$DAEMON"
  pmset -a disablesleep 0
  echo "Desinstalado: el Mac vuelve a dormir normal siempre."
  exit 0
fi

install -m 755 "${SRC_DIR}/keep-awake-on-ac.sh" "$DAEMON"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>${DAEMON}</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict>
</plist>
EOF
chown root:wheel "$PLIST" "$DAEMON"

# Enchufado: sistema sin dormir y pantalla apagada a los 15 min.
# En batería no se toca nada.
pmset -c sleep 0 displaysleep 15 womp 1

launchctl bootout "system/${LABEL}" 2>/dev/null || true
launchctl bootstrap system "$PLIST"
echo "Instalado. Enchufado: no duerme ni con la tapa cerrada (pantalla se apaga a los 15 min)."
echo "En batería: comportamiento normal."
