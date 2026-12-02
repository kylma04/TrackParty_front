#!/usr/bin/env bash
# Génère ios/Flutter/Secrets.xcconfig (clés natives iOS) à partir d'un fichier dart_defines.
#   Usage : scripts/ios_secrets.sh dart_defines/prod.json
# Clés lues (toutes optionnelles) :
#   GOOGLE_MAPS_API_KEY_IOS  clé Maps restreinte au bundle iOS (repli : GOOGLE_MAPS_API_KEY)
#   GOOGLE_IOS_CLIENT_ID     client OAuth iOS (repli : CLIENT_ID de ios/Runner/GoogleService-Info.plist)
#   GOOGLE_WEB_CLIENT_ID     client OAuth web (serverClientId, pour le token backend)
set -euo pipefail
cd "$(dirname "$0")/.."
DEFINES="${1:-dart_defines/prod.json}"
[ -f "$DEFINES" ] || { echo "❌ $DEFINES introuvable" >&2; exit 1; }

python3 - "$DEFINES" <<'PY'
import json, plistlib, sys, os
d = json.load(open(sys.argv[1]))
maps = d.get("GOOGLE_MAPS_API_KEY_IOS") or d.get("GOOGLE_MAPS_API_KEY", "")
ios_client = d.get("GOOGLE_IOS_CLIENT_ID", "")
gsi = "ios/Runner/GoogleService-Info.plist"
if not ios_client and os.path.exists(gsi):
    ios_client = plistlib.load(open(gsi, "rb")).get("CLIENT_ID", "")
suffix = ".apps.googleusercontent.com"
reversed_id = ("com.googleusercontent.apps." + ios_client[: -len(suffix)]) if ios_client.endswith(suffix) else ""
vals = {
    "GOOGLE_MAPS_API_KEY": maps,
    "GOOGLE_IOS_CLIENT_ID": ios_client,
    "GOOGLE_IOS_REVERSED_CLIENT_ID": reversed_id,
    "GOOGLE_WEB_CLIENT_ID": d.get("GOOGLE_WEB_CLIENT_ID", ""),
}
for k, v in vals.items():
    if "/" in v:  # '//' = commentaire en xcconfig
        sys.exit(f"❌ {k} contient '/', non supporté en xcconfig")
with open("ios/Flutter/Secrets.xcconfig", "w") as f:
    f.write("// Généré par scripts/ios_secrets.sh — NE PAS VERSIONNER\n")
    for k, v in vals.items():
        f.write(f"{k}={v}\n")
for k, v in vals.items():
    print(f"  {'✅' if v else '⚠️ '} {k}{'' if v else ' (vide)'}")
PY
echo "✅ ios/Flutter/Secrets.xcconfig généré"
