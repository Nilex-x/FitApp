#!/bin/bash
# Installe la réinstallation automatique sur ce Mac (lancement chaque nuit à 23 h).
#
# Usage : installer.sh <identifiant de l'iPhone>   (voir `xcrun devicectl list devices`)
# Désinstaller : launchctl bootout gui/$(id -u)/com.nilexx.fitapp.reinstallation
#                puis supprimer le fichier .plist de ~/Library/LaunchAgents
#
# Tout est copié hors de ~/Documents : macOS interdit aux tâches de fond d'y lire.
set -euo pipefail

DEVICE=${1:?"identifiant de l'iPhone manquant"}
BASE="$HOME/Library/Application Support/FitApp-resign"
LABEL="com.nilexx.fitapp.reinstallation"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DEPOT=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
# Version du projet qui sert seulement à demander les profils à Apple
REF=${REF:-HEAD}

mkdir -p "$BASE/bin" "$HOME/Library/LaunchAgents"
cp "$DEPOT/Scripts/reinstallation/reinstaller.sh" "$BASE/bin/"
chmod +x "$BASE/bin/reinstaller.sh"
echo "DEVICE=$DEVICE" >"$BASE/config"
rm -rf "$BASE/source"
mkdir -p "$BASE/source"
git -C "$DEPOT" archive "$REF" | tar -x -C "$BASE/source"

cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array><string>$BASE/bin/reinstaller.sh</string></array>
    <key>StartCalendarInterval</key>
    <dict><key>Hour</key><integer>23</integer><key>Minute</key><integer>0</integer></dict>
    <key>StandardOutPath</key><string>$BASE/journal.log</string>
    <key>StandardErrorPath</key><string>$BASE/journal.log</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Programmé chaque nuit à 23 h. Journal : $BASE/journal.log"
