#!/bin/bash
# essai.sh <version majeure d'iOS> <modèles, du préféré au dernier, séparés par |> <langue du téléphone> <clair|sombre> <nom> <essais>
# essais : essai:langue de l'app, séparés par des virgules (installation:en,pages:fr)
# sortie/ : ce qui est publié. bruts/ : images d'origine, journaux et résultats de Xcode, jamais publiés.
set -u
VERSION=$1 MODELES=$2 TEL=$3 THEME=$4 NOM=$5 ESSAIS=$6
D=sortie/$NOM; mkdir -p "$D"
charge() { sysctl -n vm.loadavg | tr -d '{}' | awk '{print $1}'; }
memoire() { echo "$(sysctl -n vm.swapusage | sed 's/total = //; s/used = /échange /; s/free = .*//') libre $(memory_pressure -Q 2>/dev/null | tail -1 | grep -o '[0-9]*%')"; }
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

# Battement : la charge, la mémoire et les trois programmes qui prennent le plus de mémoire, toutes les 10 secondes. Si le Mac se fige, on voit ce qui a précédé.
gros() { ps -Ao rss=,comm= -m | head -3 | awk '{n=split($0,t,"/"); printf "%s %d Mo ; ", t[n], $1/1024}'; }
(while true; do echo "$(date -u +%H:%M:%S) charge $(charge) $(memoire) | $(gros)"; sleep 10; done >> "$D/battement.txt") & BATTEMENT=$!
# iOS 27 : le simulateur ne se calme jamais seul sur ces Mac ; les programmes qui ne servent à rien ici sont mis en pause pendant tout l'essai.
# iOS 26 se calme seul en 10 minutes : aucune pause.
CALME=; [ "$VERSION" -ge 27 ] && { bash calme.sh "$D/pauses.txt" & CALME=$!; }

# Un programme en pause ne répond pas à l'ordre d'arrêt : le simulateur ne s'éteindrait pas. Ceux-là sont arrêtés pour de bon avant.
eteint() { ps -Ao pid=,state= | awk '$2 ~ /T/ {print $1}' | xargs sudo -n kill -KILL 2>/dev/null; xcrun simctl shutdown "$UDID"; }
demarre() { xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null; dit "démarré, charge $(charge)"; }
demarre
# Langue du téléphone, puis redémarrage pour que tout le système la prenne. L'anglais des États-Unis est déjà là.
if [ "$TEL" != en-US ]; then
  xcrun simctl spawn "$UDID" defaults write "Apple Global Domain" AppleLanguages -array "$TEL"
  xcrun simctl spawn "$UDID" defaults write "Apple Global Domain" AppleLocale -string "${TEL//-/_}"
  eteint; demarre
fi
if [ "$THEME" = sombre ]; then xcrun simctl ui "$UDID" appearance dark; else xcrun simctl ui "$UDID" appearance light; fi

# Le Mac est surchargé juste après le premier démarrage : le simulateur prépare tout (widgets, photos, index). 10 minutes d'attente au plus,
# puis un redémarrage : le deuxième est bien plus léger, et la mémoire est libérée.
calme() {
  for i in $(seq 1 $2); do
    C=$(charge); awk "BEGIN{exit !($C < $1)}" && break
    [ $((i % 8)) = 1 ] && { dit "charge $C $(memoire)"; ps -Ao pcpu,pmem,state,comm -r | head -12 | sed 's#/.*RuntimeRoot/#SIM /#; s#/private/var/run/[^ ]*SimulatorRuntime[^/]*/#SIM /#' | cut -c1-150 >> "$D/machine.txt"; }
    sleep 15
  done
}
# « Calme » : animations et transparence réduites dans les réglages d'accessibilité. Moins de travail pour le Mac, mêmes places à l'écran.
# Le système ne lit ces réglages qu'au démarrage : le simulateur est redémarré quand ils changent.
regle() { for r in ReduceMotionEnabled EnhancedBackgroundContrastEnabled; do xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility $r -int $1; done; ACTUEL=$1; }
calme 40 40; case $ESSAIS in installation-calme*|sombre*) regle 1;; *) regle 0;; esac; eteint; demarre; calme 40 20

# Un essai après l'autre, chacun avec ses images : si l'un se bloque (35 minutes au plus), les images des autres restent.
for E in ${ESSAIS//,/ }; do
  ESSAI=${E%%:*} APP=${E##*:} CALMES=0
  case $ESSAI in
    installation) TEST=testInstallation;;
    installation-calme) TEST=testInstallation CALMES=1;; # animations et transparence réduites
    pages) TEST=testPages;;
    sombre) TEST=testSombre CALMES=1;; # le guide animé étouffe ces Mac sans carte graphique : il est perdu dès l'ouverture (passages 10, 13, 20, 21, 23)
    champs) TEST=testChamps;;
    labo) TEST=testLabo CALMES=1; python3 -m http.server 8123 --bind 127.0.0.1 --directory labo > /dev/null 2>&1 &
          ;;
    signe) TEST=testSigne CALMES=1;; # la page et son serveur : labo/signe.html, labo/serveur.py
    session) TEST=testSession CALMES=1;; # la page et son serveur : labo/session.html, labo/serveur-session.py
    *) dit "essai inconnu : $ESSAI"; continue;;
  esac
  S=$D/$ESSAI-$APP; B=bruts/$NOM/$ESSAI-$APP; J=$B/journal.txt; mkdir -p "$S" "$B/direct"
  [ "$ESSAI" = signe ] && { python3 labo/serveur.py labo "$PWD/$S/signes.txt" > /dev/null 2>&1 & }
  [ "$ESSAI" = session ] && {
    C="$PWD/bruts/certificat"; bash labo/certificat.sh "$C" 2>&1 | tee -a "$D/machine.txt"
    grep -q essai.example.com /etc/hosts || echo "127.0.0.1 essai.example.com" | sudo -n tee -a /etc/hosts > /dev/null
    sudo -n python3 labo/serveur-session.py labo "$PWD/$S/cookies.txt" "$C/chaine.pem" "$C/feuille.key" > "$S/serveur.txt" 2>&1 &
  }
  [ "$CALMES" = "$ACTUEL" ] || { regle $CALMES; eteint; demarre; calme 40 20; }
  [ "$ESSAI" = session ] && { xcrun simctl keychain "$UDID" add-root-cert "$PWD/bruts/certificat/racine.pem" 2>&1 | tee -a "$D/machine.txt"; dit "certificat d'essai ajouté au simulateur"; }
  # iOS 16.4 : une fois sur deux environ, le programme de test est lancé mais ne commence jamais (« Test runner never began executing tests »,
  # passages 35, 76 et 85), dans n'importe quelle langue. Quand il démarre, son premier relevé arrive en 17 à 81 secondes. Sans relevé après
  # 150 secondes (240 depuis iOS 26), l'essai est coupé, le simulateur redémarré, et on recommence : cinq fois au plus.
  for LANCEMENT in 1 2 3 4 5; do
  dit "$E : départ, charge $(charge)"; rm -rf "$B/resultat.xcresult"
  TEST_RUNNER_LANGUE_APP=$APP TEST_RUNNER_LANGUE_TELEPHONE=$TEL TEST_RUNNER_DOSSIER="$PWD/$B/direct" xcodebuild test-without-building \
    -project Essai.xcodeproj -scheme Essai -derivedDataPath construit -destination "platform=iOS Simulator,id=$UDID" -destination-timeout 900 \
    -parallel-testing-enabled NO -only-testing:"EssaiUITests/EssaiUITests/$TEST" -resultBundlePath "$B/resultat.xcresult" > "$J" 2>&1 &
  P=$!; bash guet.sh "$B/direct" "$S" & GUET=$!
  PATIENCE=30; [ "$VERSION" -ge 26 ] && PATIENCE=48
  for i in $(seq 1 420); do
    kill -0 $P 2>/dev/null || break
    [ $i = $PATIENCE ] && [ ! -f "$B/direct/releve.txt" ] && { echo "ARRÊT : aucun relevé après $((PATIENCE * 5)) secondes" >> "$J"; kill -INT $P; sleep 8; kill -KILL $P 2>/dev/null; }
    sleep 5
  done
  kill -0 $P 2>/dev/null && { echo "ARRÊT : 35 minutes dépassées" >> "$J"; kill -INT $P; }
  wait $P; dit "$E : code du test $?, charge $(charge)"; kill $GUET 2>/dev/null
  [ -f "$B/direct/releve.txt" ] && break
  cp "$J" "$B/journal-lancement-$LANCEMENT.txt"; dit "$E : le programme de test n'a pas commencé (lancement $LANCEMENT), simulateur redémarré"
  [ $LANCEMENT -lt 5 ] && { eteint; demarre; calme 40 20; }
  done
  if [ ! -f "$B/direct/releve.txt" ]; then
    xcrun xcresulttool export attachments --path "$B/resultat.xcresult" --output-path "$B/pieces" >> "$J" 2>&1
    python3 ranger.py "$B/pieces" "$S"
  fi
  grep "NOTE \[" "$J" | sed 's/^.*NOTE \[/[/' | tail -60
  grep -n -i "error\|failed\|crash" "$J" | cut -c1-300 | head -40 > "$S/erreurs.txt"
  tail -n 80 "$J" > "$S/fin-du-journal.txt"
done
kill $BATTEMENT ${CALME:-} 2>/dev/null
eteint
exit 0
