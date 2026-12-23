#!/bin/bash
# Range les images et les relevés dans une branche à part, une par passage. Le dossier du robot n'est pas touché.
set -eu
BRANCHE="resultats-$GITHUB_RUN_NUMBER-$1"
[ -d sortie ] || { echo "rien à publier"; exit 0; }
git config user.name "github-actions[bot]"; git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
A="$RUNNER_TEMP/branche-$1"
git worktree add -q --orphan -b "$BRANCHE" "$A"
cp -R sortie/. "$A/"
git -C "$A" add -A -f
git -C "$A" commit -qm "Résultats du passage $GITHUB_RUN_NUMBER, $1"
git -C "$A" push -q origin "$BRANCHE"
echo "branche $BRANCHE publiée"
