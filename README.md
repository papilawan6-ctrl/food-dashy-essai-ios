# Essai de l'installation de Food Dashy sur iPhone

Un robot ouvre le site public https://www.fooddashy.com dans Safari, sur le simulateur d'iPhone d'Apple, et suit le guide d'installation comme une personne. Il garde une image à chaque étape.

Il sert à vérifier que le guide montre les bons boutons dans chaque version d'iOS, sur plusieurs tailles d'iPhone et dans quatre langues.

- `configurations-26.txt`, `-27.txt`, `-273.txt` : les téléphones, les langues et les essais, par version d'iOS.
- `EssaiUITests/EssaiUITests.swift` : le parcours.
- `choisir.py`, `xcode.py` : prennent le système iOS et le Xcode les plus récents qui conviennent.
- Résultats : une branche `resultats-<passage>-<version>` par passage.

Aucun compte, aucune clé, aucun code de l'application.
