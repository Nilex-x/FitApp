#!/bin/bash
# Renouvelle le profil gratuit (7 jours) de FitApp et réinstalle l'app sur l'iPhone.
#
# Le code n'est jamais recompilé : on reprend la dernière app que Xcode a compilée
# pour l'iPhone, on y place un profil neuf et on la re-signe.
#
# Une app dont le schéma de données est plus ancien que la base de l'iPhone plante au
# lancement. On ne reprend donc pas une compilation au schéma plus ancien que la
# dernière reprise, et on n'installe rien qui soit en retard sur la base.
#
# Usage : reinstaller.sh [--force]
set -euo pipefail

BASE="$HOME/Library/Application Support/FitApp-resign"
# shellcheck source=/dev/null
. "$BASE/config" # DEVICE=<identifiant de l'iPhone>

BUNDLE_ID="com.nilexx.fitapp"
TEAM="K4K3948BD7"
MARGE_JOURS=3
PROFILS="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
APP="$BASE/app/FitApp.app"
WORK="$BASE/work"

FORCE=0
# Le fichier « forcer » permet de forcer aussi un lancement fait par launchd
if [ "${1:-}" = "--force" ] || [ -f "$BASE/forcer" ]; then FORCE=1; rm -f "$BASE/forcer"; fi

journal() { echo "$(date '+%F %T') $*"; }
notifier() { osascript -e "display notification \"$1\" with title \"FitApp\"" >/dev/null 2>&1 || true; }
echec() { NOTIFIE=1; journal "ÉCHEC : $*"; notifier "Réinstallation impossible : $*"; exit 1; }

# Date de modification la plus récente du binaire d'une app
date_binaire() {
    local max=0 f t
    for f in "$1/FitApp" "$1/FitApp.debug.dylib"; do
        [ -f "$f" ] || continue
        t=$(stat -f %m "$f")
        [ "$t" -gt "$max" ] && max=$t
    done
    echo "$max"
}

# Numéro du schéma de données le plus récent que l'app sait ouvrir (0 si introuvable)
schema_app() {
    local f v
    v=$(for f in "$1/FitApp" "$1/FitApp.debug.dylib"; do
            if [ -f "$f" ]; then nm "$f" 2>/dev/null || true; fi
        done | xcrun swift-demangle | { grep -oE 'FitApp\.SchemaV[0-9]+' || true; } \
        | sed 's/.*SchemaV//' | sort -n | tail -1)
    echo "${v:-0}"
}

# Numéro du schéma d'une base SwiftData. Échoue s'il est illisible.
schema_base() {
    local tmp="$WORK/base" v
    rm -rf "$tmp" && mkdir -p "$tmp"
    cp "$1"* "$tmp/" # la lecture se fait sur une copie, la sauvegarde reste intacte
    v=$(sqlite3 "$tmp/default.store" 'select hex(Z_PLIST) from Z_METADATA' | xxd -r -p \
        | plutil -extract NSStoreModelVersionIdentifiers.0 raw -o - -) || return 1
    rm -rf "$tmp"
    v=${v%%.*}
    [[ "$v" =~ ^[0-9]+$ ]] && echo "$v"
}

# Lit une clé d'un profil (.mobileprovision)
cle_profil() {
    security cms -D -i "$1" 2>/dev/null | plutil -extract "$2" raw -o - -
}

# Expiration d'un profil, en secondes depuis 1970
expiration() {
    date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$(cle_profil "$1" ExpirationDate)" +%s
}

mkdir -p "$BASE/app" "$WORK" "$BASE/sauvegardes"
# Un verrou de plus de 2 h vient d'un lancement interrompu (Mac éteint, etc.)
find "$BASE/verrou" -maxdepth 0 -mmin +120 -exec rmdir {} \; 2>/dev/null || true
mkdir "$BASE/verrou" 2>/dev/null || { journal "Déjà en cours, abandon."; exit 0; }
NOTIFIE=0
fin_script() {
    local code=$?
    rmdir "$BASE/verrou"
    if [ "$code" -ne 0 ] && [ "$NOTIFIE" -eq 0 ]; then
        notifier "Réinstallation interrompue, voir le journal."
    fi
}
trap fin_script EXIT

# 1. Reprendre la compilation Xcode la plus récente
for candidate in "$HOME"/Library/Developer/Xcode/DerivedData/FitApp-*/Build/Products/*-iphoneos/FitApp.app; do
    [ -f "$candidate/embedded.mobileprovision" ] || continue
    codesign --verify --deep "$candidate" 2>/dev/null || continue
    ancienne=0
    [ -d "$APP" ] && ancienne=$(date_binaire "$APP")
    if [ "$(date_binaire "$candidate")" -gt "$ancienne" ]; then
        schema=$(schema_app "$candidate")
        retenu=0
        [ -d "$APP" ] && retenu=$(schema_app "$APP")
        if [ "$schema" -eq 0 ] || [ "$schema" -lt "$retenu" ]; then
            journal "Compilation écartée (schéma V$schema, V$retenu attendu) : $candidate"
            continue
        fi
        rm -rf "$APP"
        cp -Rp "$candidate" "$APP"
        journal "Nouvelle compilation reprise : $candidate"
    fi
done
[ -d "$APP" ] || echec "aucune compilation pour iPhone. Lance l'app depuis Xcode une fois."

# 2. Faut-il agir ? On retient la validité la plus longue connue sur l'iPhone.
fin=$(expiration "$APP/embedded.mobileprovision")
if [ -f "$BASE/expiration" ] && [ "$(cat "$BASE/expiration")" -gt "$fin" ]; then
    fin=$(cat "$BASE/expiration")
fi
restant=$(( (fin - $(date +%s)) / 3600 ))
if [ "$FORCE" -eq 0 ] && [ "$restant" -gt $(( MARGE_JOURS * 24 )) ]; then
    journal "Profil encore valable ${restant} h, rien à faire."
    exit 0
fi

xcrun devicectl device info details --device "$DEVICE" >/dev/null 2>&1 \
    || echec "iPhone injoignable (${restant} h restantes). Branche-le ou mets-le sur le même Wi-Fi."

# 3. Obtenir des profils neufs : on écarte ceux en cache, puis on compile
#    une copie figée du projet, qui ne sert qu'à demander les profils à Apple.
ecartes="$WORK/profils-ecartes"
rm -rf "$ecartes" "$WORK/dd"
mkdir -p "$ecartes"
for p in "$PROFILS"/*.mobileprovision; do
    [ -f "$p" ] || continue
    case "$(cle_profil "$p" 'Entitlements.application-identifier')" in
        "$TEAM.$BUNDLE_ID"|"$TEAM.$BUNDLE_ID.widgets") mv "$p" "$ecartes/" ;;
    esac
done
if ! xcodebuild build -project "$BASE/source/FitApp.xcodeproj" -scheme FitApp \
    -destination 'generic/platform=iOS' -derivedDataPath "$WORK/dd" \
    -allowProvisioningUpdates >"$WORK/xcodebuild.log" 2>&1; then
    mv "$ecartes"/*.mobileprovision "$PROFILS"/ 2>/dev/null || true
    echec "Xcode n'a pas pu renouveler le profil. Vérifie ton compte dans Xcode."
fi
sonde="$WORK/dd/Build/Products/Debug-iphoneos/FitApp.app"
nouvelle_fin=$(expiration "$sonde/embedded.mobileprovision")
[ "$nouvelle_fin" -gt "$fin" ] || [ "$FORCE" -eq 1 ] || echec "le profil obtenu n'est pas plus récent."

# 4. Re-signer : de l'intérieur vers l'extérieur
signee="$WORK/FitApp.app"
rm -rf "$signee"
cp -Rp "$APP" "$signee"
cp "$sonde/embedded.mobileprovision" "$signee/embedded.mobileprovision"
cp "$sonde/PlugIns/FitWidgets.appex/embedded.mobileprovision" "$signee/PlugIns/FitWidgets.appex/embedded.mobileprovision"

identite=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
[ -n "$identite" ] || echec "certificat de développement introuvable."

signer() {
    local bundle=$1 lib
    for lib in "$bundle"/*.dylib "$bundle"/Frameworks/*; do
        [ -e "$lib" ] || continue
        codesign --force --sign "$identite" --timestamp=none "$lib"
    done
    codesign -d --entitlements - --xml "$bundle" >"$WORK/droits.plist" 2>/dev/null
    codesign --force --sign "$identite" --timestamp=none --generate-entitlement-der \
        --entitlements "$WORK/droits.plist" "$bundle"
}
signer "$signee/PlugIns/FitWidgets.appex" || echec "signature du widget."
signer "$signee" || echec "signature de l'app."
codesign --verify --deep --strict "$signee" || echec "signature invalide."

# 5. Sauvegarder les données de l'iPhone avant d'installer
copie="$BASE/sauvegardes/$(date +%Y-%m-%d_%H%M%S)"
mkdir -p "$copie"
for dossier in "Application Support" "Preferences"; do
    xcrun devicectl device copy from --device "$DEVICE" \
        --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
        --source "Library/$dossier" --destination "$copie/$dossier" >"$WORK/copie.log" 2>&1 \
        || { rm -rf "$copie"; echec "sauvegarde des données impossible, rien n'a été installé."; }
done
# La base copiée fait foi : elle peut venir d'une compilation que ce script n'a jamais vue
base="$copie/Application Support/default.store"
if [ -f "$base" ]; then
    version_base=$(schema_base "$base") \
        || echec "version de la base illisible, rien n'a été installé."
    version_app=$(schema_app "$signee")
    [ "$version_app" -ge "$version_base" ] \
        || echec "app en retard (V$version_app) sur les données (V$version_base). Lance la bonne branche depuis Xcode."
fi
# On garde les 8 dernières copies datées
ls -d "$BASE"/sauvegardes/20* | sort -r | tail -n +9 | while read -r vieille; do rm -rf "$vieille"; done

# 6. Installer par-dessus (même identifiant et même équipe : les données restent)
xcrun devicectl device install app --device "$DEVICE" "$signee" >"$WORK/installation.log" 2>&1 \
    || echec "installation refusée. Déverrouille l'iPhone ; détail dans work/installation.log."

echo "$nouvelle_fin" >"$BASE/expiration"
journal "Réinstallé, valable jusqu'au $(date -r "$nouvelle_fin" '+%F %H:%M')."
notifier "Réinstallée, valable jusqu'au $(date -r "$nouvelle_fin" '+%d/%m à %H:%M')."
