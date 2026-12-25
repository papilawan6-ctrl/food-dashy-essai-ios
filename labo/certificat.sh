#!/bin/bash
# certificat.sh <dossier> : une autorité d'essai et un certificat pour localhost, fabriqués sur le Mac et jetés avec lui. Rien n'est enregistré dans le dépôt.
set -e; mkdir -p "$1"; cd "$1"
printf '[req]\ndistinguished_name=n\nprompt=no\n[n]\nCN=Essai local\n[ca]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n[feuille]\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:localhost,DNS:essai.example.com,IP:127.0.0.1\n' > c.cnf
openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 90 -config c.cnf -extensions ca -keyout racine.key -out racine.pem 2>/dev/null
openssl req -new -newkey rsa:2048 -nodes -sha256 -subj "/CN=localhost" -config c.cnf -keyout feuille.key -out feuille.csr 2>/dev/null
openssl x509 -req -sha256 -days 90 -in feuille.csr -CA racine.pem -CAkey racine.key -CAcreateserial -extfile c.cnf -extensions feuille -out feuille.pem 2>/dev/null
cat feuille.pem racine.pem > chaine.pem; openssl verify -CAfile racine.pem feuille.pem
