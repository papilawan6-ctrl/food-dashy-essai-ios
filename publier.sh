#!/bin/bash
# publier.sh <nom> : met à jour la branche des résultats de ce passage. Appelé toutes les 20 secondes pendant les essais, puis une dernière fois :
# si le Mac lâche, tout ce qui a déjà été vu est publié. Le dossier du robot n'est pas touché.
set -u
NOM=$1 BRANCHE="resultats-$GITHUB_RUN_NUMBER-$1" A="$RUNNER_TEMP/branche-$1"
[ -d sortie ] || { echo "rien à publier"; exit 0; }
# Images déposées par le test : passées en JPEG une seule fois ; notes et arbres recopiés.
[ -d bruts ] && find bruts -path '*/direct/*' -type f | while read -r f; do
  d="sortie/$(dirname "$(dirname "${f#bruts/}")")"; mkdir -p "$d"
  case $f in
    *.png) j="$d/$(basename "${f%.png}").jpg"; [ -f "$j" ] || sips -s format jpeg -s formatOptions 82 -Z 1500 "$f" --out "$j" > /dev/null 2>&1;;
    *) cp "$f" "$d/";;
  esac
done
# Journal de l'outil d'Apple, en cours d'essai : il dit sur quel geste le robot est arrêté si le Mac est perdu.
[ -d bruts ] && find bruts -name journal.txt | while read -r j; do d="sortie/$(dirname "${j#bruts/}")"; mkdir -p "$d"; tail -n 60 "$j" | cut -c1-300 > "$d/journal-en-cours.txt"; done
if [ ! -d "$A" ]; then
  git config user.name "github-actions[bot]"; git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
  git worktree add -q --orphan -b "$BRANCHE" "$A" || exit 1
fi
cp -R sortie/. "$A/"; git -C "$A" add -A -f
git -C "$A" diff --cached --quiet || git -C "$A" commit -qm "Résultats du passage $GITHUB_RUN_NUMBER, $NOM"
git -C "$A" push -q origin "$BRANCHE" && echo "$(date -u +%H:%M:%S) branche $BRANCHE à jour"
