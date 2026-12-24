#!/bin/bash
# essai.sh <version majeure d'iOS> <modèles, du préféré au dernier, séparés par |> <langue du téléphone> <clair|sombre> <nom> <essais>
# essais : essai:langue de l'app, séparés par des virgules (installation:en,pages:fr)
# sortie/ : ce qui est publié. bruts/ : images d'origine, journaux et résultats de Xcode, jamais publiés.
set -u
VERSION=$1 MODELES=$2 TEL=$3 THEME=$4 NOM=$5 ESSAIS=$6
D=sortie/$NOM; mkdir -p "$D"
charge() { sysctl -n vm.loadavg | tr -d '{}' | awk '{print $1}'; }
dit() { echo "$(date -u +%H:%M:%S) $*" | tee -a "$D/machine.txt"; }

# Du plus récent au plus ancien, le premier système de cette version qui accepte ce modèle : certains sont réservés à l'iPhone Duo.
UDID=
IFS='|' read -ra LISTE <<< "$MODELES"
for MODELE in "${LISTE[@]}"; do
  for RUNTIME in $(xcrun simctl list runtimes -j | python3 choisir.py "$VERSION" "$MODELE"); do
    UDID=$(xcrun simctl create "essai-$NOM" "$MODELE" "$RUNTIME" 2>>"$D/machine.txt") && break 2
    UDID=
  done
done
[ -n "$UDID" ] || { dit "Aucun iOS $VERSION pour $MODELES"; xcrun simctl list runtimes | tee -a "$D/machine.txt"; exit 1; }
dit "$NOM : $MODELE, $RUNTIME, $UDID, charge $(charge)"

# Pendant tout l'essai, les programmes qui ne servent à rien ici sont mis en pause : ils étouffent le Mac.
bash calme.sh "$D/pauses.txt" & CALME=$!

demarre() { xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null; dit "démarré, charge $(charge)"; }
demarre
# Langue du téléphone, puis redémarrage pour que tout le système la prenne. L'anglais des États-Unis est déjà là.
if [ "$TEL" != en-US ]; then
  xcrun simctl spawn "$UDID" defaults write "Apple Global Domain" AppleLanguages -array "$TEL"
  xcrun simctl spawn "$UDID" defaults write "Apple Global Domain" AppleLocale -string "${TEL//-/_}"
  xcrun simctl shutdown "$UDID"; demarre
fi
if [ "$THEME" = sombre ]; then xcrun simctl ui "$UDID" appearance dark; else xcrun simctl ui "$UDID" appearance light; fi

# Le Mac est surchargé juste après le démarrage : 10 minutes d'attente au plus.
for i in $(seq 1 20); do
  C=$(charge); awk "BEGIN{exit !($C < 40)}" && break
  [ $((i % 4)) = 1 ] && { dit "charge $C"; ps -Ao pcpu,state,comm -r | head -12 | sed 's#/Library/Developer/.*/RuntimeRoot/#SIM /#' >> "$D/machine.txt"; }
  sleep 30
done

# Un essai après l'autre, chacun avec ses images : si l'un se bloque (35 minutes au plus), les images des autres restent.
for E in ${ESSAIS//,/ }; do
  ESSAI=${E%%:*} APP=${E##*:} CALMES=0
  case $ESSAI in
    installation) TEST=testInstallation;;
    installation-calme) TEST=testInstallation CALMES=1;; # « Réduire les animations » : images fixes, bien moins de travail pour le Mac
    pages) TEST=testPages;;
    sombre) TEST=testSombre;;
    *) dit "essai inconnu : $ESSAI"; continue;;
  esac
  S=$D/$ESSAI-$APP; B=bruts/$NOM/$ESSAI-$APP; J=$B/journal.txt; mkdir -p "$S" "$B/direct"
  xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -int $CALMES
  dit "$E : départ, charge $(charge)"
  TEST_RUNNER_LANGUE_APP=$APP TEST_RUNNER_LANGUE_TELEPHONE=$TEL TEST_RUNNER_DOSSIER="$PWD/$B/direct" xcodebuild test-without-building \
    -project Essai.xcodeproj -scheme Essai -derivedDataPath construit -destination "platform=iOS Simulator,id=$UDID" -destination-timeout 900 \
    -parallel-testing-enabled NO -only-testing:"EssaiUITests/EssaiUITests/$TEST" -resultBundlePath "$B/resultat.xcresult" > "$J" 2>&1 &
  P=$!
  for i in $(seq 1 420); do kill -0 $P 2>/dev/null || break; sleep 5; done
  kill -0 $P 2>/dev/null && { echo "ARRÊT : 35 minutes dépassées" >> "$J"; kill -INT $P; }
  wait $P; dit "$E : code du test $?, charge $(charge)"
  if [ ! -f "$B/direct/releve.txt" ]; then
    xcrun xcresulttool export attachments --path "$B/resultat.xcresult" --output-path "$B/pieces" >> "$J" 2>&1
    python3 ranger.py "$B/pieces" "$S"
  fi
  grep "NOTE \[" "$J" | sed 's/^.*NOTE \[/[/' | tail -60
  grep -n -i "error\|failed\|crash" "$J" | cut -c1-300 | head -40 > "$S/erreurs.txt"
  tail -n 80 "$J" > "$S/fin-du-journal.txt"
done
kill $CALME 2>/dev/null
xcrun simctl shutdown "$UDID"
exit 0
