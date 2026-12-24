#!/bin/bash
# calme.sh <journal> : met en pause (signal STOP) les programmes du simulateur et du Mac qui ne servent pas à l'essai, toutes les 10 secondes.
# Widgets, analyse des photos, santé, Siri, modèles d'IA, rapports de plantage, index de Spotlight. Rien de ce qu'utilisent Safari, la feuille
# de partage ou l'écran d'accueil.
# Garde-fou : s'il reste moins de 12 % de mémoire, le programme qui en prend le plus est arrêté. L'essai échoue, mais le Mac survit et on sait qui.
MOTIFS='WidgetExtension|MapsWidget|WidgetsExtension|mediaanalysisd|photoanalysisd|healthd|FitnessIntelligence|FitnessCoaching|amsengagementd|siriinferenced|siriknowledged|SetStoreUpdateService|ntelligencePlatform|modelcatalog|modelmanagerd|generativeexperiences|warmd|newsd|weatherd|triald|geoanalyticsd|spindump|ReportCrash|mds_stores|mdworker|mdbulkimport'
(while true; do
  libre=$(memory_pressure -Q 2>/dev/null | tail -1 | grep -o '[0-9]*%' | tr -d '%')
  if [ -n "$libre" ] && [ "$libre" -lt 12 ]; then
    read -r pid rss nom <<< "$(ps -Ao pid=,rss=,comm= -m | head -1)"
    echo "$(date -u +%H:%M:%S) MÉMOIRE $libre % : arrêt de ${nom##*/} ($((rss / 1024)) Mo)" >> "$1"; sudo -n kill -KILL "$pid"
  fi
  sleep 3
done) &
trap "kill $!" EXIT; trap exit TERM
while true; do
  ps -Ao pid=,state=,pcpu=,comm= | awk -v m="$MOTIFS" '$2 !~ /T/ { p=$1; c=$3; $1=$2=$3=""; n=split($0, t, "/"); if (t[n] ~ m) print p, c, t[n] }' | while read -r pid cpu nom; do
    sudo -n kill -STOP "$pid" 2>/dev/null && echo "$(date -u +%H:%M:%S) pause ($cpu %) $nom" >> "$1"
  done
  sleep 10
done
