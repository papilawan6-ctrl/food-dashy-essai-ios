#!/bin/bash
# calme.sh <journal> : met en pause (signal STOP) les programmes du simulateur et du Mac qui ne servent pas à l'essai, toutes les 10 secondes.
# Widgets, analyse des photos, santé, Siri, modèles d'IA, rapports de plantage, index de Spotlight. Rien de ce qu'utilisent Safari, la feuille
# de partage ou l'écran d'accueil.
MOTIFS='WidgetExtension|MapsWidget|WidgetsExtension|mediaanalysisd|photoanalysisd|healthd|FitnessIntelligence|FitnessCoaching|amsengagementd|siriinferenced|siriknowledged|SetStoreUpdateService|ntelligencePlatform|modelcatalog|modelmanagerd|generativeexperiences|warmd|newsd|weatherd|triald|geoanalyticsd|spindump|ReportCrash|mds_stores|mdworker|mdbulkimport'
while true; do
  ps -Ao pid=,state=,pcpu=,comm= | awk -v m="$MOTIFS" '$2 !~ /T/ { p=$1; c=$3; $1=$2=$3=""; n=split($0, t, "/"); if (t[n] ~ m) print p, c, t[n] }' | while read -r pid cpu nom; do
    sudo -n kill -STOP "$pid" 2>/dev/null && echo "$(date -u +%H:%M:%S) pause ($cpu %) $nom" >> "$1"
  done
  sleep 10
done
