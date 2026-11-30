#!/usr/bin/env bash
# Crée le projet BIND9 de démonstration utilisé dans docs/essai-ai-env.md.
# Usage : creer-projet-bind9.sh <dossier>
set -eu
D="$1"; mkdir -p "$D/zones" "$D/scripts"; cd "$D"; git init -q -b main
printf '# bind9-demo\nServeur DNS BIND9 qui sert les zones de exemple.fr.\n' > README.md
cat > AGENTS.md <<'E'
# Consignes du projet
- Répondre en français.
- Ne jamais redémarrer named en production : utiliser `rndc reload <zone>`.
- Lire STATE.md pour savoir où on en est.
E
printf '# État\n- Zone exemple.fr en service.\n- À faire : ajouter les zones de test et de développement.\n' > STATE.md
cat > named.conf.local <<'E'
// Zones servies par ce serveur
zone "exemple.fr" {
    type master;
    file "/etc/bind/zones/db.exemple.fr";
    allow-transfer { 192.0.2.53; };
};
E
cat > zones/db.exemple.fr <<'E'
$TTL 3600
@   IN SOA ns1.exemple.fr. hostmaster.exemple.fr. (
        2026112001 ; serial (AAAAMMJJnn)
        3600 900 1209600 300 )
    IN NS  ns1.exemple.fr.
    IN NS  ns2.exemple.fr.
ns1 IN A   192.0.2.1
ns2 IN A   192.0.2.53
www IN A   192.0.2.10
E
cat > scripts/verifier.py <<'E'
"""Vérifie les zones : déclaration dans named.conf.local, chemin, serial, transfert vers le secondaire."""
import re, sys
from pathlib import Path

RACINE = Path(__file__).resolve().parent.parent
SECONDAIRE = "192.0.2.53"


def erreurs():
    conf = (RACINE / "named.conf.local").read_text()
    declarees = dict(re.findall(r'zone "([^"]+)" \{[^}]*?file "([^"]+)"', conf, re.S))
    pb = []
    for f in sorted((RACINE / "zones").glob("db.*")):
        zone = f.name[3:]
        if zone not in declarees:
            pb.append(f"{zone} : absente de named.conf.local")
        elif declarees[zone] != f"/etc/bind/zones/db.{zone}":
            pb.append(f"{zone} : chemin attendu /etc/bind/zones/db.{zone}")
        bloc = re.search(r'zone "%s" \{(.*?)\n\};' % re.escape(zone), conf, re.S)
        if bloc and f"allow-transfer {{ {SECONDAIRE}; }}" not in bloc.group(1):
            pb.append(f"{zone} : allow-transfer vers {SECONDAIRE} manquant (le secondaire ne recevrait pas la zone)")
        m = re.search(r"(\d+)\s*; serial", f.read_text())
        if not m or not re.fullmatch(r"20\d{6}\d{2}", m.group(1)):
            pb.append(f"{zone} : serial au format AAAAMMJJnn attendu")
    return pb


if __name__ == "__main__":
    pb = erreurs()
    print("\n".join(pb) or "zones correctes")
    sys.exit(1 if pb else 0)
E
cat > test_zones.py <<'E'
import importlib.util, pathlib
spec = importlib.util.spec_from_file_location("verifier", pathlib.Path(__file__).parent / "scripts" / "verifier.py")
verifier = importlib.util.module_from_spec(spec); spec.loader.exec_module(verifier)

def test_zones():
    assert verifier.erreurs() == []
E
git add -A && git -c user.name=demo -c user.email=demo@exemple.invalid commit -qm "Projet BIND9 de démonstration"
