#!/usr/bin/env bash
# Tests de la mémoire d'ai-env : propose, review, search, archive, index, doctor, status, sync.
set -u
ICI="$(cd "$(dirname "$0")/.." && pwd)"
AE="$ICI/ai-env"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME" "$T/bin"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)   # ln -s copie le fichier sous Git Bash : lanceurs qui appellent le vrai script (sh et cmd)
    printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$AE" > "$T/bin/ai-env"; chmod +x "$T/bin/ai-env"
    printf '@python "%s" %%*\r\n' "$(cygpath -w "$AE")" > "$T/bin/ai-env.cmd" ;;
  *) ln -s "$AE" "$T/bin/ai-env" ;;
esac
export PYTHONUTF8=1   # extraits Python des tests en UTF-8 sous Windows aussi (ai-env précise lui-même l'encodage)
export PATH="$T/bin:$PATH"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@exemple.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@exemple.invalid
# Sous Windows (Git Bash) : Python lit USERPROFILE et non HOME, et ne comprend pas les chemins /tmp/… de MSYS
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) WINDOWS=1; export USERPROFILE="$(cygpath -w "$HOME")" ;; *) WINDOWS= ;; esac
chemin() { if [ -n "$WINDOWS" ]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
unset CLAUDECODE COPILOT_CLI GEMINI_CLI AI_ENV_AGENT   # lancés depuis un assistant, les tests se comporteraient autrement
ECHECS=0
ok()  { echo "  ok   $1"; }
ko()  { echo "  ÉCHEC $1"; ECHECS=$((ECHECS+1)); }
verifie() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }
verifie_unix() { if [ -n "$WINDOWS" ]; then echo "  ignoré sous Windows : $1"; else verifie "$@"; fi; }

CAT="$T/catalogue"; mkdir -p "$CAT"   # catalogue vide : seule la mémoire est testée
P="$T/projet"; mkdir -p "$P"
git -C "$P" init -q -b main
python3 "$AE" --dir "$P" --catalog "$CAT" init --yes --agents claude-code,codex > /dev/null
git -C "$P" add -A && git -C "$P" commit -qm init
ae() { python3 "$AE" --dir "$P" --catalog "$CAT" "$@" < /dev/null; }
INDEX="$P/.ai/memory/index.md"

echo "propose : validation humaine (decisions)"
ae memory propose --category decisions --title "Zones DNS signées avec DNSSEC" --source "RFC 9364" \
   --text "Toutes les zones publiques sont signées." --files named.conf --agent claude-code > "$T/p1.txt"; code=$?
F1="$(ls "$P/.ai/inbox/proposed/" | grep '^dec-001-')"
verifie "proposition en attente, id dec-001" '[ $code -eq 0 ] && [ "$F1" = "dec-001-zones-dns-signees-avec-dnssec.md" ] && grep -q "memory review" "$T/p1.txt"'
verifie "en-tête complet (source, agent, date, fichiers)" 'grep -qx "source: RFC 9364" "$P/.ai/inbox/proposed/$F1" && grep -qx "agent: claude-code" "$P/.ai/inbox/proposed/$F1" && grep -q "^date: 20" "$P/.ai/inbox/proposed/$F1" && grep -qx "files: \[named.conf\]" "$P/.ai/inbox/proposed/$F1"'
verifie "index inchangé tant que ce n'est pas relu" 'grep -q "mémoire vide" "$INDEX"'

echo "propose : contrôles mécaniques"
ae memory propose --category decisions --title "Sans source" --text "x" > "$T/c1.txt" 2>&1; code=$?
verifie "source manquante : refus, rien d'écrit" '[ $code -ne 0 ] && grep -q -- "--source" "$T/c1.txt" && [ "$(ls "$P/.ai/inbox/proposed/" | grep -c "\.md$")" = 1 ]'
ae memory propose --category operations --title "Accès au serveur" --source "moi" --text "password: Sup3rS3cret!" > "$T/c2.txt"; code=$?
verifie "secret : refus" '[ $code -eq 1 ] && grep -q "secret probable" "$T/c2.txt" && ! grep -rq "Sup3rS3cret" "$P/.ai"'
ae memory propose --category decisions --title "Zones DNS signées avec DNSSEC" --source "x" --text "y" > "$T/c3.txt"; code=$?
verifie "doublon d'une proposition en attente : refus" '[ $code -eq 1 ] && grep -q "doublon de dec-001" "$T/c3.txt"'
python3 "$AE" --dir "$P" --catalog "$CAT" memory propose --category operations --title "Trop long" --source "x" --text - < <(seq 1 50) > "$T/c4.txt"; code=$?
verifie "texte trop long : refus" '[ $code -eq 1 ] && grep -q "trop long" "$T/c4.txt"'
ae memory propose --category decisions --title "Remplace rien" --source "x" --text "y" --replaces dec-999 > "$T/c5.txt"; code=$?
verifie "remplace une connaissance inexistante : refus" '[ $code -eq 1 ] && grep -q "dec-999 introuvable" "$T/c5.txt"'

echo "propose : validation auto (experiences)"
ae memory propose --category experiences --title "rndc reload échoue en silence si la zone a une erreur" \
   --source "journal du 2026-11-20" --text "Vérifier avec named-checkzone avant rndc reload." > "$T/p2.txt"; code=$?
verifie "publiée directement dans memory/experiences" '[ $code -eq 0 ] && ls "$P/.ai/memory/experiences/" | grep -q "^exp-001-rndc-reload" && grep -q "validation « auto »" "$T/p2.txt"'
verifie "index mis à jour" 'grep -q "^- exp-001 rndc reload échoue" "$INDEX" && grep -q "^## Expériences (1)" "$INDEX"'
verifie "agent inconnu hors terminal" 'grep -qx "agent: unknown" "$P"/.ai/memory/experiences/exp-001-*.md'
CLAUDECODE=1 ae memory propose --category experiences --title "Les tests de zone demandent named-checkconf" --source "Makefile" --text "Lancer make test." > /dev/null
verifie "agent deviné dans Claude Code" 'grep -qx "agent: claude-code" "$P"/.ai/memory/experiences/exp-002-*.md'

echo "review : refusée quand un assistant la lance"
for v in CLAUDECODE COPILOT_CLI GEMINI_CLI; do
  env "$v=1" python3 "$AE" --dir "$P" --catalog "$CAT" memory review --accept dec-001 > "$T/ra.txt" 2>&1; code=$?
  verifie "$v : --accept refusé, proposition gardée" '[ $code -ne 0 ] && grep -q "propre terminal" "$T/ra.txt" && [ -f "$P/.ai/inbox/proposed/$F1" ]'
done
COPILOT_CLI=1 python3 "$AE" --dir "$P" --catalog "$CAT" memory review --stale > "$T/ra.txt" 2>&1; code=$?
verifie "COPILOT_CLI : --stale refusé aussi" '[ $code -ne 0 ] && grep -q "propre terminal" "$T/ra.txt"'

echo "review : accepter"
echo "travail en cours" > "$P/autre.txt"; git -C "$P" add autre.txt
ae memory review --accept dec-001 > "$T/r1.txt"; code=$?
verifie "acceptée : rangée dans memory/decisions, sortie de l'inbox" '[ $code -eq 0 ] && [ -f "$P/.ai/memory/decisions/$F1" ] && [ ! -f "$P/.ai/inbox/proposed/$F1" ]'
verifie "index : décision listée" 'grep -q "^- dec-001 Zones DNS signées avec DNSSEC — decisions/$F1" "$INDEX"'
verifie "commit de la mémoire seule" 'git -C "$P" log -1 --format=%s | grep -q "Mémoire : 1 acceptée" && ! git -C "$P" show --stat HEAD | grep -q autre.txt && git -C "$P" diff --cached --name-only | grep -qx autre.txt'

echo "review : refuser, puis reproposer"
ae memory propose --category decisions --title "Utiliser PowerDNS à la place de BIND" --source "idée" --text "Plus simple." > /dev/null
ae memory review --reject dec-002 > "$T/r2.txt" 2>&1; code=$?
verifie "refus sans raison impossible" '[ $code -eq 2 ] && grep -q -- "--reason" "$T/r2.txt"'
ae memory review --reject dec-002 --reason "BIND9 est imposé par l'hébergeur" > /dev/null
verifie "refusée : dans inbox/rejected avec la raison" 'grep -q "^rejection_reason: BIND9 est imposé" "$P"/.ai/inbox/rejected/dec-002-*.md && [ -z "$(ls "$P/.ai/inbox/proposed/" | grep "\.md$")" ]'
ae memory propose --category decisions --title "Utiliser PowerDNS à la place de BIND9" --source "x" --text "y" > "$T/r3.txt"; code=$?
verifie "proposition très proche d'un refus : bloquée, raison rappelée" '[ $code -eq 1 ] && grep -q "ressemble à dec-002 déjà refusée (BIND9 est imposé" "$T/r3.txt"'
ae memory propose --category experiences --title "PowerDNS plus rapide que BIND en test" --source "essai" --text "Mesuré sur 1000 requêtes." > "$T/r3b.txt"; code=$?
verifie "proposition partiellement proche : acceptée mais relue par un humain, même en « auto »" '[ $code -eq 0 ] && grep -q "proche de dec-002" "$T/r3b.txt" && ls "$P/.ai/inbox/proposed/" | grep -q "^exp-003-"'
ae memory review --reject exp-003 --reason "mesure non reproductible" > /dev/null
ae memory review > "$T/r4.txt" 2>&1; code=$?
verifie "review sans proposition : message clair" '[ $code -eq 0 ] && grep -q "Aucune proposition" "$T/r4.txt"'
ae memory propose --category architecture --title "Deux serveurs : primaire et secondaire" --source "named.conf" --text "ns1 primaire, ns2 secondaire." > /dev/null
ae memory review > "$T/r5.txt" 2>&1; code=$?
verifie "review sans terminal : refus, la relecture est humaine" '[ $code -eq 2 ] && grep -q "relecture est humaine" "$T/r5.txt"'
ae memory review --accept arc-001 --no-commit > /dev/null

echo "search"
ae memory search dnssec > "$T/s1.txt"
verifie "trouve une connaissance active (accents ignorés)" 'grep -q "^dec-001  \[actif\] Zones DNS signées" "$T/s1.txt"'
ae memory search powerdns > "$T/s2.txt"
verifie "montre les refus et leur raison" 'grep -q "dec-002  \[refusé : BIND9 est imposé" "$T/s2.txt"'
ae memory search named.conf > "$T/s3.txt"
verifie "cherche aussi dans les fichiers cités" 'grep -q "dec-001" "$T/s3.txt"'
ae memory search introuvable > "$T/s4.txt"
verifie "aucun résultat : message" 'grep -q "Aucun résultat" "$T/s4.txt"'

echo "remplace et archive"
ae memory propose --category decisions --title "Zones signées sauf la zone interne" --source "réunion du 2026-11-22" --text "La zone interne reste non signée." --replaces dec-001 > /dev/null
ae memory review --accept dec-003 > /dev/null
verifie "l'ancienne passe en périmée et quitte l'index" 'grep -qx "status: superseded" "$P/.ai/memory/decisions/$F1" && ! grep -q "dec-001" "$INDEX" && grep -q "dec-003 Zones signées sauf" "$INDEX"'
ae memory search dnssec > "$T/s5.txt"
verifie "search montre la périmée comme telle" 'grep -q "dec-001  \[périmé\]" "$T/s5.txt"'
ae memory archive exp-002 > /dev/null
verifie "archivée : statut archive, absente de l'index" 'grep -qx "status: archived" "$P"/.ai/memory/experiences/exp-002-*.md && ! grep -q "exp-002" "$INDEX"'
ae memory archive exp-999 > /dev/null 2>&1; code=$?
verifie "archive d'un id inconnu : erreur" '[ $code -eq 2 ]'

echo "Titre avec caractères spéciaux"
ae memory propose --category operations --title 'Recharger : "rndc reload" # puis vérifier' --source "doc: BIND" --text "rndc reload zone" > /dev/null
verifie "relu tel quel depuis le fichier" 'ae memory search rndc | grep -q "Recharger : \"rndc reload\" # puis vérifier"'

echo "status"
ae status > "$T/st.txt"
verifie "résumé : assistants, actives, périmées, refusées" 'grep -q "Assistants : claude-code, codex" "$T/st.txt" && grep -q "Mémoire    : 4 active(s) (arc 1, dec 1, ope 1, exp 1), 1 périmée(s), 1 archivée(s)" "$T/st.txt" && grep -q "Refusées   : 2" "$T/st.txt"'

echo "doctor"
git -C "$P" add -A && git -C "$P" commit -qm "état" && touch "$P/named.conf"
ae doctor > "$T/d1.txt"; code=$?
verifie "doctor sans alerte" '[ $code -eq 0 ] && grep -q "Aucune alerte" "$T/d1.txt"' || cat "$T/d1.txt"
cp "$P"/.ai/memory/operations/ope-001-*.md "$P/.ai/memory/operations/ope-001-copie.md"
printf -- '---\nid: exp-010\ntitle: Clé\ncategory: experiences\nstatus: active\ndate: 2026-11-23\nagent: x\nsource: x\nfiles: [disparu.conf]\n---\ntoken = ghp_abcdefghijklmnopqrstuvwxyz0123\n' > "$P/.ai/memory/experiences/exp-010-cle.md"
printf 'pas un en-tête\n' > "$P/.ai/memory/operations/casse.md"
ae doctor > "$T/d2.txt"; code=$?
verifie "doctor : code 1" '[ $code -eq 1 ]'
verifie "doctor : identifiant en double" 'grep -q "identifiant ope-001 en double" "$T/d2.txt"'
verifie "doctor : secret dans la mémoire" 'grep -q "exp-010-cle.md semble contenir un secret" "$T/d2.txt"'
verifie "doctor : fichier cité disparu" 'grep -q "exp-010 : disparu.conf n.existe plus : ai-env memory review --stale" "$T/d2.txt"'
verifie "doctor : fichier illisible" 'grep -q "connaissance illisible" "$T/d2.txt"'
verifie "doctor : index pas à jour" 'grep -q "index de la mémoire pas à jour" "$T/d2.txt"'
rm "$P/.ai/memory/operations/ope-001-copie.md" "$P/.ai/memory/experiences/exp-010-cle.md" "$P/.ai/memory/operations/casse.md"

echo "Budget de l'index"
sed -i 's/max_lines: 150/max_lines: 18/' "$P/.ai/config.yaml"
for i in 1 2 3 4 5 6 7 8; do ae memory propose --category experiences --title "Piège numéro $i du serveur" --source "essai" --text "Détail $i." > /dev/null; done
verifie "index limité au budget, avec renvoi vers search" '[ "$(wc -l < "$INDEX")" -le 18 ] && grep -q "Piège numéro 6" "$INDEX" && grep -q "plus anciennes : ai-env memory search" "$INDEX" && grep -q "Piège numéro 8" "$INDEX"'
sed -i 's/max_lines: 18/max_lines: 150/' "$P/.ai/config.yaml"
ae context generate > /dev/null
git -C "$P" add -A && git -C "$P" commit -qm "pièges"

echo "Renforcement : doublon probable (texte ou fichiers, pas seulement le titre)"
ae memory propose --category operations --title "Sauvegarde nocturne des fichiers de zone" --source "crontab" --files zones --text "Le script backup-zones copie chaque nuit les fichiers de zone vers le serveur de sauvegarde." > /dev/null
ae memory propose --category operations --title "Copie de secours quotidienne" --source "admin" --text "Chaque nuit le script backup-zones copie les fichiers de zone vers le serveur de sauvegarde." > "$T/dp1.txt"; code=$?
verifie "même texte, autre titre : doublon probable, relecture humaine même en « auto »" '[ $code -eq 0 ] && grep -q "doublon probable de ope-002 « Sauvegarde nocturne" "$T/dp1.txt" && ls "$P/.ai/inbox/proposed/" | grep -q "^ope-003-"'
ae memory propose --category operations --title "Sauvegarde des zones vers le NAS" --source "admin" --files zones --text "Destination : nas.exemple.fr." > "$T/dp2.txt"
verifie "mêmes fichiers cités et titre proche : doublon probable" 'grep -q "doublon probable de ope-002" "$T/dp2.txt"'
ae memory review --reject ope-003 --reject ope-004 --reason "doublon de ope-002" > /dev/null

echo "Renforcement : relecture par catégorie et « tout accepter »"
for t in "Premier fait" "Deuxième fait" "Troisième fait"; do ae memory propose --category decisions --title "Décision $t" --source "réunion" --text "Contenu $t." > /dev/null; done
ae memory propose --category architecture --title "Schéma réseau des serveurs" --source "named.conf" --text "ns1 et ns2 sur le même réseau." > /dev/null
pty() { [ -n "$WINDOWS" ] && return 0   # pas de module pty sous Windows
python3 - "$@" <<'PY'
import os, pty, sys, time, select
reponses = sys.argv[1].split(","); cmd = sys.argv[2:]
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
tampon, i = "", 0
while True:
    r, _, _ = select.select([fd], [], [], 3)
    if not r:
        # le programme attend sans invite (ligne suivante d'un texte) : réponse suivante, sinon on arrête
        if i < len(reponses):
            os.write(fd, (reponses[i] + "\n").encode()); i += 1; continue
        os.kill(pid, 9); break
    try: d = os.read(fd, 4096).decode("utf-8", "replace")
    except OSError: break
    if not d: break
    sys.stdout.write(d); tampon += d
    fin = tampon.rstrip(" ").rsplit("\n", 1)[-1]
    if (fin.endswith("?") or fin.endswith(":")) and i < len(reponses):
        time.sleep(0.1); os.write(fd, (reponses[i] + "\n").encode()); i += 1; tampon = ""
os.waitpid(pid, 0)
PY
}
pty "t" python3 "$AE" --dir "$P" --catalog "$CAT" memory review --category decisions > "$T/rv1.txt"
verifie_unix "« t » accepte la catégorie entière en une touche" 'grep -q "3 acceptée(s), 0 refusée(s), 0 en attente" "$T/rv1.txt" && [ "$(grep -c "Que faire ?" "$T/rv1.txt")" = 1 ]'
verifie "--category : les autres catégories restent en attente" 'ls "$P/.ai/inbox/proposed/" | grep -q "^arc-002-" && ! grep -q "Schéma réseau" "$T/rv1.txt"'
ae memory review --accept arc-002 > /dev/null
pty "experiences,Fait tapé par une personne,terminal,Saisi à la main.," python3 "$AE" --dir "$P" --catalog "$CAT" memory propose > /dev/null
verifie_unix "champs tapés en réponse aux questions : auteur « humain »" 'grep -qx "agent: human" "$P"/.ai/memory/experiences/*fait-tape-par-une-personne.md'
CLAUDECODE=1 pty "" python3 "$AE" --dir "$P" --catalog "$CAT" memory propose --category experiences --title "Fait donné en options" --source "script" --text "Par un assistant dans un pseudo-terminal." > /dev/null
verifie_unix "toutes les options données dans un pseudo-terminal : pas « humain »" 'grep -qx "agent: claude-code" "$P"/.ai/memory/experiences/*fait-donne-en-options.md'

echo "Renforcement : connaissances à revoir"
mkdir -p "$P/zones" && echo "@ IN SOA" > "$P/zones/db.exemple.fr"   # cité par ope-002
echo "options { };" > "$P/named.conf"; git -C "$P" add -A && git -C "$P" commit -qm "named.conf"
ae memory propose --category operations --title "Option de named.conf à surveiller" --source "named.conf" --files named.conf --text "Vérifier les options globales." > /dev/null
F="$(ls "$P"/.ai/memory/operations/*option-de-named*)"; sed -i 's/^date: .*/date: 2026-01-01/' "$F"
git -C "$P" add -A && git -C "$P" commit -qm "connaissance ancienne"
ae status > "$T/ar0.txt"
verifie "status signale les connaissances à revoir" 'grep -q "À revoir   : 1 → ai-env memory review --stale" "$T/ar0.txt"'
ID="$(basename "$F" | cut -d- -f1-2)"
pty "m,Les options globales sont dans named.conf.options.," python3 "$AE" --dir "$P" --catalog "$CAT" memory review --stale > "$T/ar1.txt"
verifie_unix "mise à jour interactive : nouveau texte, date de vérification" 'grep -q "named.conf.options" "$F" && grep -q "^verified: 20" "$F" && grep -q "1 mise(s) à jour" "$T/ar1.txt"'
ae memory review --stale > "$T/ar2.txt"
verifie_unix "après vérification : plus rien à revoir" 'grep -q "Aucune connaissance à revoir" "$T/ar2.txt"'
sed -i 's/^verified: .*/verifie: 2026-01-02/' "$F"
ae memory review --stale --archive "$ID" > /dev/null
verifie "--archive : statut archive, hors de l'index" 'grep -qx "status: archived" "$F" && ! grep -q "$ID" "$INDEX"'

echo "Renforcement : motifs de secrets propres au projet"
printf "secrets: ['10\\\\.0\\\\.\\\\d+\\\\.\\\\d+', 'projet-orion']\n" >> "$P/.ai/config.yaml"
ae memory propose --category experiences --title "Accès au serveur interne" --source "admin" --text "Il répond sur 10.0.3.4." > "$T/se1.txt"; code=$?
verifie "adresse privée du projet : refusée" '[ $code -eq 1 ] && grep -q "motif du projet" "$T/se1.txt"'
ae memory propose --category experiences --title "Nom de code" --source "admin" --text "Le projet-orion démarre." > "$T/se2.txt"; code=$?
verifie "nom interne du projet : refusé" '[ $code -eq 1 ]'
sed -i '/^secrets:/d' "$P/.ai/config.yaml"; printf "secrets: ['(']\n" >> "$P/.ai/config.yaml"
ae memory propose --category experiences --title "x" --source "y" --text "z" > "$T/se3.txt" 2>&1; code=$?
verifie "motif invalide : erreur claire" '[ $code -eq 2 ] && grep -q "motif de secret invalide" "$T/se3.txt"'
sed -i '/^secrets:/d' "$P/.ai/config.yaml"
git -C "$P" add -A && { git -C "$P" commit -qm "renforcements" > /dev/null || true; }

echo "Renforcement : rappel pour tous les assistants (commits sans connaissance)"
for i in 1 2 3 4 5; do echo "$i" > "$P/fichier$i.txt"; git -C "$P" add "fichier$i.txt"; git -C "$P" commit -qm "travail $i"; done
ae status > "$T/rc1.txt"
verifie "status : 5 commits sans connaissance → rappel" 'grep -q "5 commits depuis la dernière connaissance" "$T/rc1.txt"'
ae memory propose --category experiences --title "Les fichiers de travail sont numérotés" --source "git log" --text "fichier1 à fichier5." > /dev/null
git -C "$P" add -A && git -C "$P" commit -qm "mémoire"
ae status > "$T/rc2.txt"
verifie "après une connaissance : plus de rappel" '! grep -q "commits depuis la dernière connaissance" "$T/rc2.txt"'

echo "Étiquettes"
ae memory propose --category operations --title "Documents d'un devis" --source "procédure commerciale" --tags "Devis,ticket" --text "Modèle de devis, grille tarifaire, conditions générales." > /dev/null
ae memory propose --category decisions --title "Classer un ticket en devis ou en demande" --source "réunion du 2026-11-26" --tags devis,demande,ticket --text "Devis si le ticket demande un chiffrage ; sinon demande." > /dev/null
ae memory review --accept "$(ls "$P/.ai/inbox/proposed/" | grep -o "^dec-[0-9]*" | tail -1)" > /dev/null
ae memory search --tag devis > "$T/tg1.txt"
verifie "search --tag : seulement les connaissances étiquetées, avec leurs étiquettes" '[ "$(grep -c "#devis" "$T/tg1.txt")" = 2 ] && grep -q "Documents d.un devis #devis #ticket" "$T/tg1.txt"'
ae memory search --tag DEVIS grille > "$T/tg2.txt"
verifie "étiquette sans distinction de casse, combinée avec des mots" '[ "$(grep -c "" "$T/tg2.txt")" = 1 ] && grep -q "Documents d.un devis" "$T/tg2.txt"'
verifie "étiquettes enregistrées en minuscules, affichées dans l'index" 'grep -qx "tags: \[devis, ticket\]" "$P"/.ai/memory/operations/*documents-d-un-devis.md && grep -q "Documents d.un devis #devis #ticket" "$INDEX"'
ae memory propose --category operations --title "Étiquette mal formée" --source "x" --tags "devis client" --text "y" > "$T/tg3.txt"; code=$?
verifie "étiquette avec une espace : refusée" '[ $code -eq 1 ] && grep -q "étiquette invalide" "$T/tg3.txt"'
ae memory search --tag inexistante > "$T/tg4.txt"
verifie "étiquette inconnue : message clair" 'grep -q "Aucun résultat pour « (étiquette inexistante) »" "$T/tg4.txt"'
git -C "$P" add -A && { git -C "$P" commit -qm "étiquettes" > /dev/null || true; }

echo "Projet aux anciens noms français : converti par context generate"
P10="$T/projet10"; mkdir -p "$P10"; git -C "$P10" init -q -b main
python3 "$AE" --dir "$P10" --catalog "$CAT" init --yes > /dev/null
cat > "$P10/.ai/config.yaml" <<'Y'
# config écrite avec les anciens noms
projet: ancien
profil: equipe
agents: [claude-code]
validation:
  architecture: humain
  decisions: humain
  operations: auto
  experiences: auto
index:
  max_lignes: 120   # gardé
rappel_memoire: non
proteger_memoire: true
verifier_commit: true
modules: []
Y
printf -- '---\nid: dec-001\ntitre: Ancienne décision\ncategorie: decisions\nstatut: actif\ndate: 2026-11-01\nagent: humain\nsource: réunion\nfichiers: [a.conf]\n---\nTexte.\n' > "$P10/.ai/memory/decisions/dec-001-ancienne-decision.md"
python3 "$AE" --dir "$P10" --catalog "$CAT" status < /dev/null > "$T/fr0.txt"
verifie "anciens noms encore lus avant conversion" 'grep -q "1 active(s)" "$T/fr0.txt" && grep -q "profil team" "$T/fr0.txt"'
python3 "$AE" --dir "$P10" --catalog "$CAT" context generate < /dev/null > "$T/fr1.txt"
verifie "config.yaml converti, commentaires et valeurs gardés" 'grep -qx "project: ancien" "$P10/.ai/config.yaml" && grep -qx "profile: team" "$P10/.ai/config.yaml" && grep -qx "  architecture: human" "$P10/.ai/config.yaml" && grep -qx "  max_lines: 120   # gardé" "$P10/.ai/config.yaml" && grep -qx "stop_reminder: off" "$P10/.ai/config.yaml" && ! grep -q "proteger_memoire\|rappel_memoire" "$P10/.ai/config.yaml"'
F10="$P10/.ai/memory/decisions/dec-001-ancienne-decision.md"
verifie "connaissance convertie (title, category, status: active, files)" 'grep -qx "title: Ancienne décision" "$F10" && grep -qx "category: decisions" "$F10" && grep -qx "status: active" "$F10" && grep -qx "files: \[a.conf\]" "$F10" && ! grep -q "^titre:" "$F10"'
verifie "conversion annoncée" 'grep -q "noms passés en anglais" "$T/fr1.txt" && grep -q "1 connaissance(s) passée(s) aux noms anglais" "$T/fr1.txt"'
verifie "stop_reminder: off respecté (pas de hook de fin de session)" '! grep -q "ai-env hook stop" "$P10/.claude/settings.json"'
python3 "$AE" --dir "$P10" --catalog "$CAT" context generate < /dev/null > "$T/fr2.txt"
verifie "deuxième passage : rien à convertir" '! grep -q "anglais" "$T/fr2.txt"'

echo "Rappel de fin de session (hook Stop de Claude Code)"
verifie "hook Stop installé dans .claude/settings.json" 'python3 -c "import json,sys; d=json.load(open(sys.argv[1])); assert d[\"hooks\"][\"Stop\"][0][\"hooks\"][0][\"command\"]==\"ai-env hook stop; exit 0\"" "$P/.claude/settings.json"'
TR="$T/transcript.jsonl"
cat > "$TR" <<'J'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"/x/named.conf.local"}}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"python3 scripts/verifier.py"}}]}}
J
stop() { printf '{"session_id":"%s","transcript_path":"%s","stop_hook_active":%s}' "$1" "$(chemin "$2")" "${3:-false}" | python3 "$AE" --dir "$P" hook stop; }
verifie "mode bloquer par défaut dans config.yaml" 'grep -q "^stop_reminder: block" "$P/.ai/config.yaml"'
stop s0 "$TR" > "$T/h0.txt"; code=$?
verifie "défaut : Claude doit répondre au rappel, code 0" '[ $code -eq 0 ] && grep -q "\"decision\": \"block\"" "$T/h0.txt" && grep -q "1 fichier(s) modifié(s)" "$T/h0.txt"'
sed -i 's/^stop_reminder: block/stop_reminder: message/' "$P/.ai/config.yaml"
stop s1 "$TR" > "$T/h1.txt"; code=$?
verifie "mode message : message pour l'utilisateur seulement" '[ $code -eq 0 ] && grep -q "\"systemMessage\": \"ai-env : 1 fichier(s) modifié(s)" "$T/h1.txt" && ! grep -q decision "$T/h1.txt"'
stop s1 "$TR" > "$T/h2.txt"
verifie "un seul rappel par session" '[ ! -s "$T/h2.txt" ]'
stop s2 "$TR" true > "$T/h3.txt"
verifie "pas de rappel quand Claude répond déjà à un hook" '[ ! -s "$T/h3.txt" ]'
TR2="$T/transcript2.jsonl"; cp "$TR" "$TR2"
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"ai-env memory propose --category experiences --title x"}}]}}' >> "$TR2"
stop s3 "$TR2" > "$T/h4.txt"
verifie "proposition faite : pas de rappel" '[ ! -s "$T/h4.txt" ]'
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Write","input":{"file_path":"/x/.ai/inbox/proposed/a.md"}}]}}' > "$T/tr3.jsonl"
stop s4 "$T/tr3.jsonl" > "$T/h5.txt"
verifie "seulement .ai/ touché : pas de rappel" '[ ! -s "$T/h5.txt" ]'
sed -i 's/^stop_reminder: message/stop_reminder: off/' "$P/.ai/config.yaml"
stop s6 "$TR" > "$T/h7.txt"
verifie "mode non : silence" '[ ! -s "$T/h7.txt" ]'
ae context generate > /dev/null
verifie "stop_reminder: off retire le hook déjà installé" '! grep -q "ai-env hook stop" "$P/.claude/settings.json"'
sed -i 's/^stop_reminder: off/stop_reminder: peut-etre/' "$P/.ai/config.yaml"
ae context generate > "$T/h10.txt" 2>&1; code=$?
verifie "valeur inconnue : erreur claire avec les valeurs possibles" '[ $code -eq 2 ] && grep -q "block, message, off" "$T/h10.txt"'
sed -i 's/^stop_reminder: peut-etre/stop_reminder: false/' "$P/.ai/config.yaml"
ae context generate > /dev/null; code=$?
verifie "stop_reminder: false compris comme « non »" '[ $code -eq 0 ] && ! grep -q "ai-env hook stop" "$P/.claude/settings.json"'
sed -i 's/^stop_reminder: false/stop_reminder: block/' "$P/.ai/config.yaml"
ae context generate > /dev/null
verifie "retour à bloquer : hook réinstallé" 'grep -q "ai-env hook stop" "$P/.claude/settings.json"'
echo "pas du json" | python3 "$AE" --dir "$P" hook stop > "$T/h8.txt" 2>&1; code=$?
printf '{"session_id":"z"}' | python3 "$AE" --dir "$T/inexistant" hook stop > "$T/h9.txt" 2>&1; code2=$?
verifie "entrée invalide ou dossier absent : code 0, silence (jamais bloquant)" '[ $code -eq 0 ] && [ $code2 -eq 0 ] && [ ! -s "$T/h8.txt" ] && [ ! -s "$T/h9.txt" ]'

echo "Garde-fou : Claude ne modifie pas la mémoire directement (hook PreToolUse)"
verifie "hook PreToolUse installé" 'grep -q "ai-env hook pretool" "$P/.claude/settings.json"'
pre() { python3 -c 'import json,sys; print(json.dumps({"tool_name":sys.argv[1],"tool_input":{("command" if sys.argv[1]=="Bash" else "file_path"):sys.argv[2]}}))' "$1" "$2" | python3 "$AE" --dir "$P" hook pretool; }
refuse() { pre "$1" "$2" | grep -q '"permissionDecision": "deny"'; }
verifie "Edit d'un fichier de .ai/memory : refusé, avec la commande à utiliser" 'refuse Edit "$P/.ai/memory/decisions/x.md" && pre Edit "$P/.ai/memory/decisions/x.md" | grep -q "ai-env memory propose"'
verifie "Write dans .ai/inbox (chemin relatif) : refusé" 'refuse Write ".ai/inbox/proposed/y.md"'
verifie "Edit d'un fichier du projet : autorisé" '[ -z "$(pre Edit "$P/named.conf")" ] && [ -z "$(pre Edit "$P/.ai/config.yaml")" ]'
verifie "Bash qui écrit dans la mémoire : refusé (>, sed -i, mv, python)" 'refuse Bash "echo x > .ai/memory/operations/a.md" && refuse Bash "sed -i s/a/b/ .ai/memory/decisions/d.md" && refuse Bash "mv /tmp/a.md .ai/inbox/proposed/" && refuse Bash "python3 -c \"open(\x27.ai/memory/a.md\x27,\x27w\x27)\""'
verifie "Bash qui lit la mémoire : autorisé" '[ -z "$(pre Bash "cat .ai/memory/index.md 2>&1 | head")" ] && [ -z "$(pre Bash "grep -r dnssec .ai/memory > /dev/null")" ]'
verifie "Bash qui passe par ai-env : autorisé" '[ -z "$(pre Bash "cd $P && ai-env memory propose --category experiences --title x --source y --text z > .ai/local/x")" ] && [ -z "$(pre Bash "python3 /opt/ai-env/ai-env memory archive exp-001")" ]'
echo "pas du json" | python3 "$AE" --dir "$P" hook pretool > "$T/pt.txt" 2>&1; code=$?
verifie "entrée invalide : code 0, silence" '[ $code -eq 0 ] && [ ! -s "$T/pt.txt" ]'
ae doctor > "$T/pt-doc.txt"
verifie "doctor ne prend pas la protection pour un second réécrivain de Bash" '! grep -q "plusieurs hooks PreToolUse" "$T/pt-doc.txt" && grep -q "protection ai-env" "$T/pt-doc.txt"'
printf "protect_memory: false\n" >> "$P/.ai/config.yaml"; ae context generate > /dev/null
verifie "protect_memory: false retire le hook" '! grep -q "ai-env hook pretool" "$P/.claude/settings.json"'
sed -i '/^protect_memory: false/d' "$P/.ai/config.yaml"; ae context generate > /dev/null

echo "Garde-fou : vérification avant chaque commit (hook Git, tous les assistants)"
PC="$(git -C "$P" rev-parse --git-path hooks)/pre-commit"; case "$PC" in /*) ;; *) PC="$P/$PC";; esac
verifie "hook pre-commit installé et exécutable" '[ -x "$PC" ] && grep -q "ai-env hook pre-commit" "$PC"'
verifie "hook pre-commit : fins de ligne LF, plus de « exec python3 » (absent sous Windows)" '! grep -q "$(printf "\r")" "$PC" && ! grep -q "exec python3" "$PC"'
sed "s#$(dirname "$AE")/ai-env#/introuvable/ai-env#g" "$PC" > "$T/pc-sans.sh"
(cd "$P" && env PATH=/usr/bin:/bin sh "$T/pc-sans.sh" > /dev/null 2>&1); code=$?
verifie "hook pre-commit sans ai-env ni interpréteur utilisable : commit autorisé (code 0)" '[ $code -eq 0 ]'
git -C "$P" add -A && { git -C "$P" commit -qm "avant garde-fou" > /dev/null || true; }
F="$(ls "$P"/.ai/memory/decisions/*.md | head -1)"
cp "$F" "$T/sauve.md"; echo "mot de passe = Hunter2Secret!" >> "$F"; git -C "$P" add "$F"
git -C "$P" commit -qm "secret" > "$T/pc1.txt" 2>&1; code=$?
verifie "secret ajouté à la main (par un assistant sans hook) : commit refusé" '[ $code -ne 0 ] && grep -q "commit refusé" "$T/pc1.txt" && grep -q "secret probable" "$T/pc1.txt"'
cp "$T/sauve.md" "$F"; sed -i 's/^source: .*/source: ""/' "$F"; git -C "$P" add "$F"
git -C "$P" commit -qm "sans source" > "$T/pc2.txt" 2>&1; code=$?
verifie "source effacée : commit refusé" '[ $code -ne 0 ] && grep -q "champ « source » vide" "$T/pc2.txt"'
cp "$T/sauve.md" "$F"; git -C "$P" add "$F"
printf -- '---\nid: exp-090\ntitle: Ajout manuel valide\ncategory: experiences\nstatus: active\ndate: 2026-11-25\nagent: codex\nsource: essai\n---\nTexte.\n' > "$P/.ai/memory/experiences/exp-090-ajout-manuel-valide.md"
git -C "$P" add -A && git -C "$P" commit -qm "ajout manuel" > "$T/pc3.txt" 2>&1; code=$?
verifie "ajout manuel valide : commit accepté, index recalculé dans le même commit" '[ $code -eq 0 ] && git -C "$P" show --stat HEAD | grep -q "index.md" && grep -q "exp-090 Ajout manuel valide" "$INDEX" && [ -z "$(git -C "$P" status --short .ai)" ]'
echo "x" > "$P/autre-fichier.txt"; git -C "$P" add autre-fichier.txt
git -C "$P" commit -qm "hors mémoire" > "$T/pc4.txt" 2>&1; code=$?
verifie "commit sans .ai/ : aucune vérification" '[ $code -eq 0 ] && [ ! -s "$T/pc4.txt" ]'
P9="$T/projet9"; mkdir -p "$P9"; git -C "$P9" init -q; printf '#!/bin/sh\necho hook perso\n' > "$P9/.git/hooks/pre-commit"
python3 "$AE" --dir "$P9" --catalog "$CAT" init --yes > "$T/pc5.txt"
verifie "hook pre-commit déjà présent : gardé, avec la ligne à ajouter" 'grep -q "hook perso" "$P9/.git/hooks/pre-commit" && grep -q "ai-env hook pre-commit || exit 1" "$T/pc5.txt"'
printf "check_commit: false\n" >> "$P/.ai/config.yaml"; ae context generate > /dev/null
verifie "check_commit: false retire le hook Git" '[ ! -e "$PC" ]'
sed -i '/^check_commit: false/d' "$P/.ai/config.yaml"; ae context generate > /dev/null
git -C "$P" add -A && { git -C "$P" commit -qm "garde-fous" > /dev/null || true; }

echo "sync entre deux clones"
git init -q --bare -b main "$T/distant.git"
git -C "$P" remote add origin "$T/distant.git" && git -C "$P" push -q -u origin main
git clone -q "$T/distant.git" "$T/clone"
Q="$T/clone"
aq() { python3 "$AE" --dir "$Q" --catalog "$CAT" "$@" < /dev/null; }
ae memory propose --category operations --title "Rotation des journaux de named" --source "logrotate.d/named" --text "logrotate chaque semaine, 8 semaines gardées." > /dev/null
aq memory propose --category operations --title "Supervision du port 53" --source "nagios" --text "Alerte si le port 53 ne répond pas." > /dev/null
ae sync > "$T/y1.txt"; code=$?
verifie "sync sans --push : commit, puis rien n'est envoyé sans accord" '[ $code -eq 0 ] && grep -q "1 commit(s) à envoyer" "$T/y1.txt" && git -C "$P" log -1 --format=%s | grep -q "synchronisation"'
ae sync --push > "$T/y2.txt"; code=$?
verifie "sync --push : envoyé" '[ $code -eq 0 ] && grep -q "envoyé vers origin/main" "$T/y2.txt"'
aq sync --push > "$T/y3.txt"; code=$?
verifie "deuxième clone : index en conflit recalculé, les deux connaissances présentes" '[ $code -eq 0 ] && grep -q "Rotation des journaux" "$Q/.ai/memory/index.md" && grep -q "Supervision du port 53" "$Q/.ai/memory/index.md"' || cat "$T/y3.txt"
verifie "même identifiant créé sur deux machines : la connaissance locale est renumérotée" 'grep -q "existe déjà ailleurs : renuméroté" "$T/y3.txt" && [ "$(grep -o "^- ope-[0-9]*" "$Q/.ai/memory/index.md" | sort | uniq -d)" = "" ]'
aq doctor > "$T/y4.txt"
verifie "doctor ne voit plus de doublon" '! grep -q "en double" "$T/y4.txt"'
ae sync > /dev/null
verifie "premier clone : récupère la connaissance renumérotée" 'grep -q "Supervision du port 53" "$INDEX"'
printf -- '---\nid: ope-001\ntitle: Copie\ncategory: operations\nstatus: active\ndate: 2026-11-23\nagent: x\nsource: x\n---\ny\n' > "$P/.ai/memory/operations/ope-001-copie.md"
ae doctor > "$T/y5.txt"
verifie "doublon hors synchronisation : signalé par doctor" 'grep -q "identifiant ope-001 en double" "$T/y5.txt"'

echo
echo "Copilot CLI"
COPILOT_CLI=1 ae memory propose --category experiences --title "Copilot CLI propose aussi" --source "essai" --text "Agent deviné." > /dev/null
verifie "agent deviné dans Copilot CLI" 'grep -qx "agent: copilot" "$P"/.ai/memory/experiences/*copilot-cli-propose-aussi.md'

echo
echo "import : une proposition par section, relue par un humain"
mkdir -p "$P/docs/lots"
{ printf '# Lot 11\nIntro ignorée.\n\n## 2026-10-20 — Redirecteurs secondaires\nLes redirecteurs secondaires sont gérés par zone.\n\n## Vide\n\n'
  printf '## Exemple\n```\n## pas un titre\n```\n\n## Trop long\n'; seq 1 45; } > "$P/docs/lots/LOT11.md"
ae memory import docs/lots/LOT11.md --category operations --tags lot-11 > "$T/i1.txt"; code=$?
FI="$(grep -l "source: docs/lots/LOT11.md#2026-10-20-redirecteurs-secondaires" "$P"/.ai/inbox/proposed/*.md)"
verifie "section datée : proposition en attente, date du titre, étiquette, fichier cité" '[ $code -eq 0 ] && [ -n "$FI" ] && grep -qx "date: 2026-10-20" "$FI" && grep -q "lot-11" "$FI" && grep -qx "files: \[docs/lots/LOT11.md\]" "$FI"'
verifie "section vide ignorée, titre dans un bloc de code non coupé" '! grep -lq "Vide" "$P"/.ai/inbox/proposed/*.md && grep -l "LOT11.md#exemple" "$P"/.ai/inbox/proposed/*.md | xargs grep -q "pas un titre"'
verifie "section trop longue : écartée avec la raison" 'grep -q "écartée « Trop long » : texte trop long" "$T/i1.txt" && grep -q "2 proposition(s)" "$T/i1.txt"'
verifie "rien de publié sans relecture, même en catégorie auto" '! grep -q "Redirecteurs secondaires" "$INDEX"'
ae memory import docs/lots/LOT11.md --tags lot-11 > "$T/i2.txt"
verifie "import relancé : sections déjà importées écartées" 'grep -q "0 proposition(s)" "$T/i2.txt" && grep -q "déjà importée" "$T/i2.txt"'
ae memory import docs/absent.md > "$T/i3.txt" 2>&1; code=$?
verifie "fichier absent : erreur claire" '[ $code -ne 0 ] && grep -q "introuvable" "$T/i3.txt"'

echo
echo "remplacer une proposition en attente (décision qui change avant la relecture)"
PR="$T/projet-remplace"; mkdir -p "$PR"; git -C "$PR" init -q -b main
python3 "$AE" --dir "$PR" --catalog "$CAT" init --yes --agents claude-code > /dev/null
git -C "$PR" add -A && git -C "$PR" commit -qm init
ar() { python3 "$AE" --dir "$PR" --catalog "$CAT" "$@" < /dev/null; }
idp() { basename "$(grep -l "^title: $1\$" "$PR"/.ai/inbox/proposed/*.md "$PR"/.ai/memory/*/*.md 2>/dev/null | head -1)" | cut -d- -f1-2; }
verifie "AGENTS.md : consigne --replaces quand une décision change" 'grep -q -- "--replaces <id>" "$PR/AGENTS.md"'
verifie "AGENTS.md : erreur signalée, cause avec preuves et étiquettes de cause" 'grep -q "Quand l.utilisateur signale une erreur" "$PR/AGENTS.md" && grep -q "contexte.*ambiguite.*consigne.*execution" "$PR/AGENTS.md"'
ar memory propose --category decisions --title "Base de données" --source "réunion 1" --text "MySQL." > /dev/null
A="$(idp "Base de données")"
ar memory propose --category decisions --title "Base de données" --source "réunion 2" --text "MariaDB." --replaces "$A" > "$T/rp1.txt"; code=$?
B="$(ls "$PR"/.ai/inbox/proposed/ | grep -v "^$A-" | cut -d- -f1-2)"
verifie "même titre accepté quand il remplace, avec avertissement" '[ $code -eq 0 ] && [ -n "$B" ] && grep -q "remplace la proposition en attente $A" "$T/rp1.txt"'
ar memory propose --category decisions --title "SGBD retenu : PostgreSQL" --source "réunion 3" --text "PostgreSQL 16." --replaces "$B" > /dev/null
C="$(ls "$PR"/.ai/inbox/proposed/ | grep -v "^$A-\|^$B-" | cut -d- -f1-2)"   # titre avec « : », écrit entre guillemets
ar memory propose --category operations --title "Sauvegarde MySQL" --source "réunion 1" --text "mysqldump chaque nuit." --replaces "$A" > "$T/rp2.txt"
verifie "remplacer une proposition en attente : relecture humaine même en auto" 'grep -q "relecture humaine obligatoire" "$T/rp2.txt" && ! ls "$PR"/.ai/memory/operations/ | grep -q sauvegarde'
O="$(idp "Sauvegarde MySQL")"; ar memory review --reject "$O" --reason "essai" > /dev/null
ar memory propose --category decisions --title "Autre" --source "x" --text "y" --replaces dec-999 > "$T/rp3.txt"; code=$?
verifie "cible inconnue : refus clair" '[ $code -eq 1 ] && grep -q "dans les propositions en attente" "$T/rp3.txt"'
if [ -n "$WINDOWS" ]; then   # sans pseudo-terminal : même effet, pour la suite du scénario
  ar memory review --reject "$C" --reason "trop tôt" > /dev/null; ar memory review --accept "$B" > /dev/null
else
  pty "r,trop tôt,a" python3 "$AE" --dir "$PR" --catalog "$CAT" memory review > "$T/rp4.txt"
fi
verifie_unix "relecture : la plus récente d'abord, l'ancienne cachée tant que sa remplaçante attend" 'grep -q "2 d.entre elles remplacée" "$T/rp4.txt" && [ "$(grep -c "^Proposition " "$T/rp4.txt")" = 2 ] && grep -q "$C" "$T/rp4.txt" && ! grep -q "MySQL\." "$T/rp4.txt"'
verifie_unix "remplaçante refusée : la précédente revient, acceptée elle écarte la plus ancienne" 'grep -q "1 acceptée(s), 1 refusée(s), 1 écartée(s) car remplacée(s), 0 en attente" "$T/rp4.txt" && grep -qx "rejection_reason: remplacée par $B" "$PR"/.ai/inbox/rejected/$A-*.md && grep -q "MariaDB" "$PR"/.ai/memory/decisions/$B-*.md && ! grep -q "^replaces:" "$PR"/.ai/memory/decisions/$B-*.md'
ar memory propose --category decisions --title "Base de données" --source "réunion 4" --text "PostgreSQL 17." --replaces "$B" > "$T/rp6.txt"; code=$?
D="$(ls "$PR"/.ai/inbox/proposed/ | cut -d- -f1-2)"
verifie "même titre qu'une version écartée car remplacée : accepté, avec relecture" '[ $code -eq 0 ] && [ -n "$D" ] && grep -q "proche de $A déjà refusée" "$T/rp6.txt"'
ar memory propose --category decisions --title "Base de données (version finale)" --source "réunion 5" --text "PostgreSQL 17, réplication." --replaces "$D" > /dev/null
E="$(idp "Base de données (version finale)")"
ar memory review --accept "$E" > "$T/rp5.txt"; code=$?
verifie "--accept en chaîne : l'intermédiaire écarté, la publiée périmée, replaces pointe sur la publiée" '[ $code -eq 0 ] && grep -q "1 écartée(s) car remplacée(s), 0 en attente" "$T/rp5.txt" && grep -qx "replaces: $B" "$PR"/.ai/memory/decisions/$E-*.md && grep -qx "status: superseded" "$PR"/.ai/memory/decisions/$B-*.md && [ -f "$(ls "$PR"/.ai/inbox/rejected/$D-*.md)" ]'
verifie "index : seule la version finale" 'grep -q "version finale" "$PR/.ai/memory/index.md" && ! grep -q "$B " "$PR/.ai/memory/index.md"'

echo
echo "relecture : accepter comme nouvelle version d'une connaissance publiée (remplacement non déclaré)"
PN="$T/projet-nouvelle"; mkdir -p "$PN"; git -C "$PN" init -q -b main
python3 "$AE" --dir "$PN" --catalog "$CAT" init --yes --agents claude-code > /dev/null
git -C "$PN" add -A && git -C "$PN" commit -qm init
an() { python3 "$AE" --dir "$PN" --catalog "$CAT" "$@" < /dev/null; }
an memory propose --category decisions --title "Journaux centralisés" --source "réunion" --text "Syslog vers le serveur central." > /dev/null
an memory propose --category decisions --title "Serveur web Apache" --source "réunion" --text "Le serveur web est Apache 2.4." --files conf/web.conf > /dev/null
an memory review --accept dec-001 --accept dec-002 > /dev/null
an memory propose --category decisions --title "Passage du serveur web à Nginx" --source "réunion 2" --text "Le serveur web est Nginx." --files conf/web.conf > /dev/null
if [ -n "$WINDOWS" ]; then
  an memory review --accept dec-003 --replaces dec-002 > /dev/null
else
  pty "n,dec-999,,n,1" python3 "$AE" --dir "$PN" --catalog "$CAT" memory review > "$T/n1.txt"
fi
verifie_unix "option proposée, la plus proche en premier, identifiant inconnu redemandé, Entrée revient au menu" 'grep -q "Accepter comme nouvelle version" "$T/n1.txt" && grep -A1 "les plus proches d.abord" "$T/n1.txt" | grep -q "1  dec-002" && grep -q "dec-999 : introuvable" "$T/n1.txt" && [ "$(grep -c "Que faire ?" "$T/n1.txt")" = 2 ]'
verifie_unix "nouvelle version publiée avec replaces, l'ancienne périmée et hors de l'index" 'grep -qx "replaces: dec-002" "$PN"/.ai/memory/decisions/dec-003-*.md && grep -qx "status: superseded" "$PN"/.ai/memory/decisions/dec-002-*.md && ! grep -q "dec-002" "$PN/.ai/memory/index.md"'
an memory propose --category decisions --title "Journaux conservés un an" --source "audit" --text "Rétention d'un an." > /dev/null
an memory propose --category decisions --title "Sauvegardes chiffrées" --source "audit" --text "Chiffrement des sauvegardes." > /dev/null
an memory review --accept dec-004 --accept dec-005 --replaces dec-001 > "$T/n2.txt" 2>&1; code=$?
verifie "--replaces avec deux --accept : refus clair" '[ $code -ne 0 ] && grep -q "une seule proposition" "$T/n2.txt"'
an memory review --accept dec-004 --replaces dec-002 > "$T/n3.txt" 2>&1; code=$?
verifie "--replaces vers une connaissance déjà périmée : refus" '[ $code -ne 0 ] && grep -q "dec-002 : introuvable" "$T/n3.txt" && [ -f "$(ls "$PN"/.ai/inbox/proposed/dec-004-*.md)" ]'
an memory review --accept dec-004 --replaces dec-001 > "$T/n4.txt"; code=$?
verifie "--accept --replaces : sans terminal, même effet" '[ $code -eq 0 ] && grep -qx "replaces: dec-001" "$PN"/.ai/memory/decisions/dec-004-*.md && grep -qx "status: superseded" "$PN"/.ai/memory/decisions/dec-001-*.md'

echo
echo "--replaces en chaîne : le titre d'une version plus ancienne de la même chaîne peut revenir"
PC="$T/projet-chaine"; mkdir -p "$PC"; git -C "$PC" init -q -b main
python3 "$AE" --dir "$PC" --catalog "$CAT" init --yes --agents claude-code > /dev/null
ac() { python3 "$AE" --dir "$PC" --catalog "$CAT" "$@" < /dev/null; }
ac memory propose --category decisions --title "Format des journaux" --source "réunion 1" --text "Texte brut." > /dev/null
ac memory review --accept dec-001 > /dev/null
ac memory propose --category decisions --title "Journaux au format JSON" --source "réunion 2" --text "JSON." --replaces dec-001 > /dev/null
ac memory propose --category decisions --title "Format des journaux" --source "réunion 3" --text "Texte brut, finalement." --replaces dec-002 > "$T/ch1.txt"; code=$?
verifie "C remplace B qui remplace A publiée : le titre de A n'est pas un doublon" '[ $code -eq 0 ] && ! grep -q "doublon de dec-001" "$T/ch1.txt" && [ -f "$(ls "$PC"/.ai/inbox/proposed/dec-003-*.md)" ]'
ac memory propose --category decisions --title "Format des journaux" --source "réunion 4" --text "Autre." > "$T/ch2.txt"; code=$?
verifie "hors de la chaîne, le même titre reste un doublon" '[ $code -eq 1 ] && grep -q "doublon de dec-001" "$T/ch2.txt"'
ac memory review --accept dec-003 > "$T/ch3.txt"; code=$?
verifie "acceptée : la version intermédiaire écartée, la publiée périmée" '[ $code -eq 0 ] && grep -qx "status: superseded" "$PC"/.ai/memory/decisions/dec-001-*.md && [ -f "$(ls "$PC"/.ai/inbox/rejected/dec-002-*.md)" ]'
ac memory propose --category decisions --title "Niveau des journaux" --source "réunion 5" --text "INFO." > /dev/null
ac memory propose --category decisions --title "Niveau des journaux : DEBUG" --source "réunion 6" --text "DEBUG." --replaces dec-004 > /dev/null
ac memory propose --category decisions --title "Niveau des journaux" --source "réunion 7" --text "INFO, finalement." --replaces dec-005 > "$T/ch4.txt"; code=$?
verifie "même cas quand A attend encore sa relecture" '[ $code -eq 0 ] && ! grep -q "doublon de dec-004" "$T/ch4.txt"'

if [ $ECHECS -eq 0 ]; then echo "TOUT PASSE"; else echo "$ECHECS ÉCHEC(S)"; exit 1; fi
