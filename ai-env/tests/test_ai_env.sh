#!/usr/bin/env bash
# Tests d'ai-env (installation, modules, assistants, doctor) avec un catalogue factice : HOME isolé, rien d'installé pour de vrai.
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
export PATH="$T/bin:$PATH"   # la commande ai-env est connue, comme après init
# Sous Windows (Git Bash) : Python lit USERPROFILE et non HOME, et ne comprend pas les chemins /tmp/… de MSYS
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) WINDOWS=1; export USERPROFILE="$(cygpath -w "$HOME")" ;; *) WINDOWS= ;; esac
chemin() { if [ -n "$WINDOWS" ]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
unset CLAUDECODE COPILOT_CLI GEMINI_CLI AI_ENV_AGENT COPILOT_HOME CLAUDE_CONFIG_DIR
ECHECS=0
ok()  { echo "  ok   $1"; }
ko()  { echo "  ÉCHEC $1"; ECHECS=$((ECHECS+1)); }
verifie() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }
verifie_unix() { if [ -n "$WINDOWS" ]; then echo "  ignoré sous Windows : $1"; else verifie "$@"; fi; }
json() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); $2" "$1"; }

CAT="$T/catalogue"; mkdir -p "$CAT"
cat > "$CAT/a-reglage.json" <<EOF
{"id":"t-reglage","name":"Réglage","description":"d","type":"reglage","order":1,"profiles":["minimal","solo"],"question":"?",
 "settings":{"permissions":{"allow":["Bash(ai-env run *)"],"deny":["Read(./.env)"]}}}
EOF
cat > "$CAT/b-binaire.json" <<EOF
{"id":"t-binaire","name":"Binaire","description":"d","type":"binaire","order":2,"profiles":["solo"],"question":"?",
 "detect":"test -f $T/bin-installe","install":{"linux":"touch $T/bin-installe","mac":"touch $T/bin-installe","windows":"touch $T/bin-installe"},
 "configure":["echo configure >> cfg.txt"],"gitignore":[".tbin/"],"uninstall":["echo retire >> ret.txt"],
 "telemetry":{"info":"statistiques factices","disable":"echo coupee >> tel.txt"}}
EOF
cat > "$CAT/c-mcp.json" <<EOF
{"id":"t-mcp","name":"MCP","description":"d","type":"mcp","order":3,"profiles":["solo"],"question":"?","conflicts":["t-rival"],
 "mcp":{"name":"tmcp","scope":"project","config":{"type":"http","url":"https://exemple.test/mcp"}}}
EOF
cat > "$CAT/d-rival.json" <<EOF
{"id":"t-rival","name":"Rival","description":"d","type":"mcp","order":4,"profiles":["solo"],"question":"?","conflicts":["t-mcp"],
 "mcp":{"name":"trival","scope":"project","config":{"type":"http","url":"https://rival.test/mcp"}}}
EOF
cat > "$CAT/e-plugin.json" <<EOF
{"id":"t-plugin","name":"Plugin","description":"d","type":"plugin","order":5,"profiles":[],"question":"?",
 "settings":{"permissions":{"allow":["Bash(ai-env run *)","Bash(plugin *)"]}},
 "plugin":{"name":"flow","marketplace":"flow-outils","source":{"source":"github","repo":"G5SE/flow"}}}
EOF
cat > "$CAT/f-local.json" <<EOF
{"id":"t-local","name":"Local","description":"d","type":"mcp","order":6,"profiles":["solo"],"question":"?",
 "ask":[{"key":"URL","question":"Adresse"},{"key":"JETON","question":"Jeton","secret":true}],
 "mcp":{"name":"tlocal","scope":"local","config":{"type":"stdio","command":"x","env":{"URL":"{URL}","JETON":"{JETON}"}}}}
EOF

P="$T/projet"; mkdir -p "$P/.claude"
printf '# Mon projet\nRègle existante.\n' > "$P/CLAUDE.md"
echo '{"model":"sonnet","permissions":{"allow":["Bash(npm test)"]}}' > "$P/.claude/settings.json"
printf 'def test_un():\n    assert True\n' > "$P/test_un.py"
run() { python3 "$AE" --dir "$P" --catalog "$CAT" "$@"; }

echo "Essai : rien ne change"
avant="$(cd "$P" && find . -type f | sort | xargs md5sum)"
run --yes --dry-run init > "$T/essai.txt"
apres="$(cd "$P" && find . -type f | sort | xargs md5sum)"
verifie "aucun fichier modifié en essai (options avant la commande)" '[ "$avant" = "$apres" ] && [ ! -f "$T/bin-installe" ]'
verifie "l'essai annonce l'installation" 'grep -q "installer Binaire" "$T/essai.txt"'

echo "init : profil solo, deux assistants"
run init --yes --profile solo --agents claude-code,codex > "$T/run1.txt"; code=$?
verifie "code de sortie 0" '[ $code -eq 0 ]'
verifie "arborescence .ai/ créée" 'for d in memory/architecture memory/decisions memory/operations memory/experiences inbox/proposed inbox/rejected agents integrations local; do [ -d "$P/.ai/$d" ] || exit 1; done'
verifie "config.yaml : profil, assistants et modules" 'grep -qx "profile: solo" "$P/.ai/config.yaml" && grep -q "^agents: \[claude-code, codex\] " "$P/.ai/config.yaml" && grep -qx "modules: \[t-reglage, t-binaire, t-mcp\]" "$P/.ai/config.yaml"'
verifie "binaire installé puis configuré" '[ -f "$T/bin-installe" ] && grep -q configure "$P/cfg.txt"'
verifie "télémétrie signalée puis désactivée" 'grep -q "Télémétrie : statistiques factices" "$T/run1.txt" && grep -q coupee "$P/tel.txt"'
verifie "réglages existants gardés" 'json "$P/.claude/settings.json" "assert d[\"model\"]==\"sonnet\"; a=d[\"permissions\"][\"allow\"]; assert \"Bash(npm test)\" in a and \"Bash(ai-env run *)\" in a and \"Bash(ai-env memory search*)\" in a; assert \"Read(./.env)\" in d[\"permissions\"][\"deny\"]"'
verifie "MCP projet écrit et approuvé" 'json "$P/.mcp.json" "assert \"tmcp\" in d[\"mcpServers\"]" && json "$P/.claude/settings.json" "assert d[\"enabledMcpjsonServers\"]==[\"tmcp\"]"'
verifie "module en conflit écarté" '! grep -q trival "$P/.mcp.json" && grep -q "incompatible avec t-mcp" "$T/run1.txt"'
verifie "module au choix non installé par défaut" '! grep -q enabledPlugins "$P/.claude/settings.json"'
verifie "valeur manquante : module sauté avec la commande à relancer" 'grep -q "ai-env module install t-local" "$T/run1.txt"'
verifie "AGENTS.md : bloc ai-env" 'grep -q "ai-env:debut" "$P/AGENTS.md" && grep -q "ai-env memory propose" "$P/AGENTS.md"'
verifie "CLAUDE.md : importe AGENTS.md, l'index et ses consignes ; texte d'origine gardé" 'head -4 "$P/CLAUDE.md" | grep -qx "@AGENTS.md" && grep -qx "@.ai/memory/index.md" "$P/CLAUDE.md" && grep -qx "@.ai/agents/claude-code.md" "$P/CLAUDE.md" && grep -q "Règle existante" "$P/CLAUDE.md"'
verifie "consignes Claude : instructions de résumé" 'grep -q "Compact instructions" "$P/.ai/agents/claude-code.md"'
verifie "codex : rien à générer, il lit AGENTS.md" '[ -f "$P/.ai/agents/codex.md" ] && [ ! -e "$P/.cursor" ] && [ ! -e "$P/GEMINI.md" ]'
verifie "index de la mémoire créé" 'grep -q "mémoire vide" "$P/.ai/memory/index.md"'
verifie "pas de Makefile ; ai-env run test reconnu (pytest) dans config.yaml" '[ ! -e "$P/Makefile" ] && grep -qx "  test: python -m pytest -q" "$P/.ai/config.yaml"'
verifie "AGENTS.md : signaler les améliorations hors de la tâche, sans les faire" 'grep -q "ce qui mériterait d.être amélioré hors de la tâche .*sans le faire : l.utilisateur décide" "$P/AGENTS.md"'
verifie "AGENTS.md : commandes du projet par ai-env run, consignes d'ajout et de correction" 'grep -q "Commandes du projet : \`ai-env run test\` (détail : \`ai-env run\`)" "$P/AGENTS.md" && grep -q "ai-env run --add <nom>" "$P/AGENTS.md" && grep -q "(\`--unix\` si elle demande un shell Unix" "$P/AGENTS.md" && grep -q "ne marche plus, la corriger (\`--add\` avec le même nom) ou la retirer (\`ai-env run --remove <nom>\`" "$P/AGENTS.md" && ! grep -q "make " "$P/AGENTS.md"'
verifie "ai-env run : liste les commandes" 'run run | grep -q "test *python -m pytest -q"'
mkdir -p "$T/fauxpy/pytest"; : > "$T/fauxpy/pytest/__init__.py"
printf 'import sys\nprint("faux pytest", sys.argv[1:])\n' > "$T/fauxpy/pytest/__main__.py"
PYTHONPATH="$T/fauxpy" run run test -- -k un > "$T/run-test.txt" 2>&1; code=$?
verifie_unix "ai-env run test : lance pytest, arguments après -- transmis" '[ $code -eq 0 ] && grep -q "> python -m pytest -q -k un" "$T/run-test.txt"'
verifie ".gitignore : local, réglages locaux, dossier du module" 'grep -qx ".ai/local/" "$P/.gitignore" && grep -qx ".claude/settings.local.json" "$P/.gitignore" && grep -qx ".tbin/" "$P/.gitignore"'
verifie "modules enregistrés (versionné) et configurés (machine)" '[ -f "$P/.ai/integrations/t-binaire.json" ] && json "$P/.ai/local/etat.json" "assert \"t-binaire\" in d[\"configure\"]"'

echo "Relance : idempotente"
avant="$(cd "$P" && find . -type f ! -name cfg.txt | sort | xargs md5sum)"
run init --yes > "$T/run2.txt"
apres="$(cd "$P" && find . -type f ! -name cfg.txt | sort | xargs md5sum)"
verifie "aucun fichier changé à la relance" '[ "$avant" = "$apres" ]'
verifie "binaire reconnu comme déjà installé" 'grep -q "déjà installé" "$T/run2.txt"'
verifie "configuration pas relancée" '[ "$(grep -c configure "$P/cfg.txt")" = 1 ]'
verifie "profil repris de config.yaml" 'grep -q "Profil : solo" "$T/run2.txt"'

echo "Blocs mis à jour sur place"
python3 - "$P/AGENTS.md" <<'EOF'
import sys; p=sys.argv[1]; s=open(p).read()
a=s.index("<!-- ai-env:debut -->"); b=s.index("<!-- ai-env:fin -->")
open(p,"w").write("Avant le bloc.\n"+s[:a]+"<!-- ai-env:debut -->\nANCIEN\n"+s[b:]+"Après le bloc.\n")
EOF
run context generate > /dev/null
verifie "ancien bloc remplacé, texte autour gardé" '! grep -q ANCIEN "$P/AGENTS.md" && grep -q "Avant le bloc" "$P/AGENTS.md" && grep -q "Après le bloc" "$P/AGENTS.md"'

echo "Autres assistants"
run init --yes --agents claude-code,codex,cursor,copilot,gemini > /dev/null
verifie "Cursor : règle .mdc toujours appliquée" 'grep -q "alwaysApply: true" "$P/.cursor/rules/ai-env.mdc" && grep -q AGENTS.md "$P/.cursor/rules/ai-env.mdc"'
verifie "Copilot et Gemini : bloc qui renvoie à AGENTS.md" 'grep -q "ai-env:debut" "$P/.github/copilot-instructions.md" && grep -q "AGENTS.md" "$P/GEMINI.md"'
echo "Consigne propre à Gemini." >> "$P/.ai/agents/gemini.md"
run context generate > /dev/null
verifie "consignes propres citées seulement quand elles ont du contenu" 'grep -q ".ai/agents/gemini.md" "$P/GEMINI.md" && ! grep -q ".ai/agents/copilot.md" "$P/.github/copilot-instructions.md"'
run init --yes --agents claude-code,inconnu > "$T/inc.txt" 2>&1; code=$?
verifie "assistant inconnu refusé" '[ $code -eq 2 ] && grep -q "Assistant inconnu" "$T/inc.txt"'

echo "module"
run --yes module install t-plugin > /dev/null
verifie "plugin activé avec sa marketplace, ajouté à config.yaml" 'json "$P/.claude/settings.json" "assert d[\"enabledPlugins\"][\"flow@flow-outils\"] is True" && grep -q "t-plugin" "$P/.ai/config.yaml"'
run --yes module install t-rival > "$T/rival.txt" 2>&1; code=$?
verifie "install refuse un module en conflit" '[ $code -ne 0 ] && grep -q "incompatible" "$T/rival.txt"'
run --yes module install inconnu > /dev/null 2>&1; code=$?
verifie "install refuse un module inconnu" '[ $code -ne 0 ]'
run module list > "$T/list.txt"
verifie "list montre les installés et les autres" 'grep -q "t-mcp.*installé" "$T/list.txt" && grep -q "t-rival.*-$" "$T/list.txt"'

echo "module remove"
run --yes module remove t-plugin > "$T/rm1.txt"; code=$?
verifie "plugin retiré : activation, marketplace, permission propre" '[ $code -eq 0 ] && json "$P/.claude/settings.json" "assert \"enabledPlugins\" not in d and \"extraKnownMarketplaces\" not in d; a=d[\"permissions\"][\"allow\"]; assert \"Bash(plugin *)\" not in a"'
verifie "permission partagée avec un autre module gardée" 'json "$P/.claude/settings.json" "assert \"Bash(ai-env run *)\" in d[\"permissions\"][\"allow\"]"'
verifie "retiré de config.yaml et de .ai/integrations" '! grep -q "t-plugin" "$P/.ai/config.yaml" && [ ! -f "$P/.ai/integrations/t-plugin.json" ]'
cp -r "$P" "$T/projet-sauve"
run --yes module remove t-binaire > "$T/rm2.txt"
verifie "configuration de la machine annulée, programme et fichiers locaux signalés" 'grep -q retire "$P/ret.txt" && grep -q "Le programme reste installé" "$T/rm2.txt" && grep -q "Fichiers locaux du module.*\.tbin/" "$T/rm2.txt"'
run --yes module remove t-mcp > /dev/null
verifie "serveur MCP retiré de .mcp.json et de l'approbation" 'json "$P/.mcp.json" "assert \"tmcp\" not in d[\"mcpServers\"]" && ! grep -q "\"tmcp\"" "$P/.claude/settings.json"'
run --yes module remove t-rival > "$T/rm3.txt" 2>&1; code=$?
verifie "retirer un module absent : erreur claire" '[ $code -eq 2 ] && grep -q "pas installé dans ce projet" "$T/rm3.txt"'
run module remove t-reglage < /dev/null > "$T/rm4.txt" 2>&1; code=$?
verifie "sans terminal ni --yes : refus" '[ $code -ne 0 ] && grep -q -- "--yes" "$T/rm4.txt"'
rm -rf "$P"; mv "$T/projet-sauve" "$P"; touch "$T/bin-installe"

echo "doctor"
run doctor > "$T/doc1.txt"; code=$?
verifie "doctor sans alerte sur un projet propre" '[ $code -eq 0 ] && grep -q "Aucune alerte" "$T/doc1.txt"'
verifie "doctor compte les imports de CLAUDE.md" 'grep -q "lignes  AGENTS.md" "$T/doc1.txt" && grep -q "lignes  .ai/memory/index.md" "$T/doc1.txt"'
python3 - "$P/.mcp.json" <<'EOF'
import json,sys; p=sys.argv[1]; m=json.load(open(p))
m["mcpServers"]["trival"]={"type":"http","url":"https://rival.test/mcp","env":{"API_TOKEN":"abcdefghijklmnopqrstuvwxyz"}}
json.dump(m,open(p,"w"),indent=2)
EOF
mkdir -p "$HOME/.claude"
echo '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"rtk hook claude"}]}]}}' > "$HOME/.claude/settings.json"
python3 -c "
import json; p='$(chemin "$P")/.claude/settings.json'; d=json.load(open(p))
d['hooks']={'PreToolUse':[{'matcher':'Bash','hooks':[{'type':'command','command':'autre'}]}]}
json.dump(d,open(p,'w'),indent=2)"
seq 1 250 | sed 's/^/ligne /' > "$HOME/.claude/CLAUDE.md"
rm -f "$T/bin-installe"
run doctor > "$T/doc2.txt"; code=$?
verifie "doctor : code 1 quand il y a des alertes" '[ $code -eq 1 ]'
verifie "doctor : conflit signalé" 'grep -q "t-mcp et t-rival" "$T/doc2.txt"'
verifie "doctor : secret versionné signalé" 'grep -q "semble contenir un secret" "$T/doc2.txt"'
verifie "doctor : deux hooks Bash lus par Claude Code signalés" 'grep -q "plusieurs hooks PreToolUse sur Bash pour Claude Code" "$T/doc2.txt"'
verifie "doctor : trop d'instructions signalé" 'grep -q "lignes d.instructions" "$T/doc2.txt"'
verifie "doctor : module disparu signalé" 'grep -q "t-binaire est dans .ai/config.yaml mais introuvable" "$T/doc2.txt"'

echo "Programme dans ~/.local/bin hors du PATH"
P6="$T/projet6"; mkdir -p "$P6" "$HOME/.local/bin"
printf '#!/bin/sh\nexit 0\n' > "$HOME/.local/bin/outil-cache"; chmod +x "$HOME/.local/bin/outil-cache"
CATL="$T/catalogue-local"; mkdir -p "$CATL"
echo '{"id":"cache","name":"Caché","description":"d","type":"binaire","question":"?","profiles":["solo"],"detect":"outil-cache --version","install":{"linux":"false"}}' > "$CATL/cache.json"
python3 "$AE" --dir "$P6" --catalog "$CATL" init --yes > "$T/cache1.txt"
python3 "$AE" --dir "$P6" --catalog "$CATL" doctor > "$T/cache2.txt"
verifie_unix "détecté dans ~/.local/bin (pas de réinstallation)" 'grep -q "déjà installé" "$T/cache1.txt"'
verifie_unix "doctor signale le PATH" 'grep -q "outil-cache est dans ~/.local/bin, absent du PATH" "$T/cache2.txt"'

echo "Reprise d'un projet flow-setup"
P7="$T/projet7"; mkdir -p "$P7/.workflow" "$P7/docs"
printf '# Projet\n\n<!-- flow-setup:debut -->\nANCIEN BLOC\n<!-- flow-setup:fin -->\nFin.\n' > "$P7/CLAUDE.md"
echo '{"outils":{"t-reglage":{"date":"2026-11-01","valeurs":{}},"t-mcp":{"date":"2026-11-01","valeurs":{}}},"profil":"minimal"}' > "$P7/.workflow/environnement.json"
printf '# Architecture\n\n## En bref\nUn serveur DNS.\n\n## Modules\n(à rédiger)\n\n## Flux\nLes requêtes passent par named.\n' > "$P7/docs/architecture.md"
python3 "$AE" --dir "$P7" --catalog "$CAT" init --yes > "$T/rep.txt"
verifie "profil et modules repris" 'grep -qx "profile: minimal" "$P7/.ai/config.yaml" && grep -q "t-mcp" "$P7/.ai/config.yaml"'
verifie "ancien bloc flow-setup retiré, texte gardé" '! grep -q "ANCIEN BLOC" "$P7/CLAUDE.md" && grep -q "Fin." "$P7/CLAUDE.md"'
verifie "architecture.md importée : une connaissance par section remplie" '[ "$(ls "$P7/.ai/memory/architecture/" | grep -c "^arc-")" = 2 ] && grep -q "arc-002 Flux" "$P7/.ai/memory/index.md"'

echo "Erreurs"
P3="$T/projet3"; mkdir -p "$P3/.claude"; echo '{ cassé' > "$P3/.claude/settings.json"
python3 "$AE" --dir "$P3" --catalog "$CAT" init --yes --profile minimal > "$T/err.txt" 2>&1; code=$?
verifie "settings.json invalide : arrêt clair, fichier intact" '[ $code -ne 0 ] && grep -q "pas un JSON valide" "$T/err.txt" && grep -q cassé "$P3/.claude/settings.json"'
python3 "$AE" --dir "$P3" --catalog "$CAT" init --profile minimal < /dev/null > "$T/tty.txt" 2>&1; code=$?
verifie "sans terminal ni --yes : refus explicite" '[ $code -ne 0 ] && grep -q -- "--yes" "$T/tty.txt"'
P8="$T/projet8"; mkdir -p "$P8/.ai"; printf 'agents:\n  - claude-code\n' > "$P8/.ai/config.yaml"
python3 "$AE" --dir "$P8" status > "$T/yaml.txt" 2>&1; code=$?
verifie "config.yaml hors format simple : ligne indiquée" '[ $code -eq 2 ] && grep -q "config.yaml, ligne 2" "$T/yaml.txt"'

echo "Commande qui échoue : signalée, code 1"
CATF="$T/catalogue-faux"; mkdir -p "$CATF"; cp "$ICI/catalog/permissions-base.json" "$CATF/"
echo '{"id":"faux","name":"faux","description":"d","type":"binaire","question":"q","profiles":["solo"],"detect":"faux-prog --v","install":{"linux":"true","mac":"true","windows":"cd ."},"configure":["commande-inexistante-xyz"]}' > "$CATF/faux.json"
P5="$T/projet5"; mkdir -p "$P5"
python3 "$AE" --dir "$P5" --catalog "$CATF" init --yes --profile solo > "$T/echec.txt" 2>&1; code=$?
verifie "échec : code 1, ✗ et liste finale" '[ $code -eq 1 ] && grep -q "✗ exécuter : commande-inexistante-xyz" "$T/echec.txt" && grep -q "à relancer à la main" "$T/echec.txt"'
verifie "échec : module pas marqué configuré" '! json "$P5/.ai/local/etat.json" "assert \"faux\" in d[\"configure\"]" 2>/dev/null'

echo "Vrai catalogue : chaque fiche se charge, essai complet"
P4="$T/projet4"; mkdir -p "$P4"
python3 "$AE" --dir "$P4" init --yes --dry-run --profile team > "$T/vrai.txt" 2>&1; code=$?
verifie "essai sur le vrai catalogue" '[ $code -eq 0 ] && grep -q "permissions-base" "$T/vrai.txt" && [ -z "$(ls -A "$P4")" ]'
verifie "Serena écartée car CodeGraph est choisi" '! grep -q "^Serena" "$T/vrai.txt"'
python3 "$AE" --dir "$P" update --dry-run > "$T/maj.txt" 2>&1
verifie "update --dry-run : annonce la mise à jour sans rien faire" 'grep -q "git pull --ff-only" "$T/maj.txt"'

echo "Copilot seul : pas de .claude/, configuration par assistant, commandes unittest + frontend"
CATA="$T/catalogue-agents"; mkdir -p "$CATA"
cat > "$CATA/agents.json" <<EOF
{"id":"t-agents","name":"Par assistant","description":"d","type":"binaire","profiles":["minimal"],"question":"?",
 "settings":{"permissions":{"allow":["Bash(x *)"]}},
 "mcp":{"name":"tm","scope":"project","config":{"type":"http","url":"https://exemple.test/mcp"}},
 "configure":{"claude-code":["echo claude >> conf.txt"],"copilot":["echo copilot >> conf.txt"]},
 "uninstall":{"claude-code":["echo -claude >> conf.txt"],"copilot":["echo -copilot >> conf.txt"]}}
EOF
P9="$T/projet9"; mkdir -p "$P9/tests" "$P9/frontend"
printf '[project]\nname = "p"\n' > "$P9/pyproject.toml"
printf 'import unittest\n\nclass T(unittest.TestCase):\n    pass\n' > "$P9/tests/test_un.py"
echo '{"scripts":{"test":"ng test"}}' > "$P9/frontend/package.json"
python3 "$AE" --dir "$P9" --catalog "$CATA" init --yes --profile minimal --agents copilot,gemini > "$T/cop.txt" 2>&1; code=$?
verifie "init sans Claude Code : code 0, pas de .claude/" '[ $code -eq 0 ] && [ ! -e "$P9/.claude" ] && ! grep -q "settings.local.json" "$P9/.gitignore"'
verifie "MCP de projet écrit dans .mcp.json, sans approbation Claude" 'json "$P9/.mcp.json" "assert \"tm\" in d[\"mcpServers\"]"'
verifie "configuration lancée pour Copilot seulement, Gemini signalé" '[ "$(cat "$P9/conf.txt" | tr -d " \r")" = "copilot" ] && grep -q "rien à configurer pour gemini" "$T/cop.txt"'
verifie "ai-env run test : unittest, puis npm test du frontend sans surveillance" 'grep -qx "  test: \[python -m unittest, cd frontend && npm test -- --watch=false\]" "$P9/.ai/config.yaml"'
python3 "$AE" --dir "$P9" --catalog "$CATA" --yes module remove t-agents > /dev/null 2>&1
verifie "retrait : annulation pour Copilot seulement" 'tail -1 "$P9/conf.txt" | grep -qx -- "-copilot *"'
git -C "$P9" init -q && git -C "$P9" add -A && git -C "$P9" -c user.name=t -c user.email=t@exemple.invalid commit -qm init
echo "connaissance" > "$P9/.ai/memory/experiences/x.md"
printf '{"sessionId":"s8"}' | COPILOT_CLI=1 python3 "$AE" --dir "$P9" hook stop --format copilot > "$T/stop8.txt"
mkdir -p "$P9/.ai/docs"; echo "état" > "$P9/.ai/docs/STATE.md"; rm "$P9/.ai/memory/experiences/x.md"
printf '{"sessionId":"s9"}' | COPILOT_CLI=1 python3 "$AE" --dir "$P9" hook stop --format copilot > "$T/stop9.txt"
verifie "rappel de fin : .ai/docs compte comme du travail, pas .ai/memory" '[ ! -s "$T/stop8.txt" ] && grep -q "fichier(s) modifié(s)" "$T/stop9.txt"'
COPILOT_CLI=1 python3 "$AE" --dir "$P9" --catalog "$CATA" --dry-run module install t-agents < /dev/null > "$T/essai9.txt" 2>&1; code=$?
verifie "--dry-run sans terminal : réponses par défaut, rien d'appliqué" '[ $code -eq 0 ] && grep -q "Essai terminé" "$T/essai9.txt"'
mkdir -p "$HOME/.copilot/hooks"
echo '{"version":1,"hooks":{"PreToolUse":[{"type":"command","command":"rtk hook copilot"}]}}' > "$HOME/.copilot/hooks/rtk-rewrite.json"
python3 "$AE" --dir "$P9" --catalog "$CATA" doctor > "$T/doc9.txt" 2>&1
verifie "doctor sans Claude Code : hooks utilisateur de Copilot listés, pas d'alerte .claude" 'grep -q "copilot utilisateur rtk-rewrite" "$T/doc9.txt" && ! grep -q "settings.local.json" "$T/doc9.txt"'
rm -rf "$HOME/.copilot"

echo "Choix des assistants : « tous », puis retrait de ceux qu'on ne garde pas"
P10="$T/projet10"; mkdir -p "$P10/.claude"
printf '# Notes\nMa règle.\n' > "$P10/GEMINI.md"
echo '{"model":"sonnet"}' > "$P10/.claude/settings.json"
python3 "$AE" --dir "$P10" --catalog "$CAT" init --yes --profile minimal --agents tous > "$T/tous.txt" 2>&1; code=$?
verifie "--agents tous : les cinq assistants préparés" '[ $code -eq 0 ] && grep -q "copilot" "$P10/.ai/config.yaml" && grep -q "cursor" "$P10/.ai/config.yaml" && [ -f "$P10/CLAUDE.md" ] && [ -f "$P10/.cursor/rules/ai-env.mdc" ] && [ -f "$P10/.github/hooks/ai-env.json" ]'
echo "Ma consigne Cursor" >> "$P10/.ai/agents/cursor.md"
python3 "$AE" --dir "$P10" --catalog "$CAT" init --yes --profile minimal --agents 4 > "$T/retrait.txt" 2>&1; code=$?
verifie "choix par numéro : Copilot seul gardé" '[ $code -eq 0 ] && grep -q "^agents: \[copilot\]" "$P10/.ai/config.yaml"'
verifie "Claude retiré : CLAUDE.md supprimé, réglages de l'utilisateur gardés" '[ ! -e "$P10/CLAUDE.md" ] && json "$P10/.claude/settings.json" "assert d == {\"model\": \"sonnet\"}, d"'
verifie "Cursor retiré : règle et hooks supprimés, consignes écrites gardées" '[ ! -e "$P10/.cursor/rules/ai-env.mdc" ] && [ ! -e "$P10/.cursor/hooks.json" ] && [ -f "$P10/.ai/agents/cursor.md" ] && [ ! -e "$P10/.ai/agents/codex.md" ]'
verifie "Gemini retiré : texte de l'utilisateur gardé sans le bloc ai-env" 'grep -q "Ma règle" "$P10/GEMINI.md" && ! grep -q "ai-env" "$P10/GEMINI.md" && [ ! -e "$P10/.gemini" ]'
verifie "Copilot toujours en place" '[ -f "$P10/.github/hooks/ai-env.json" ] && grep -q "AGENTS.md" "$P10/.github/copilot-instructions.md"'
python3 "$AE" --dir "$P10" --catalog "$CAT" init --yes --profile minimal --agents claude-code > /dev/null 2>&1
verifie "Copilot retiré : hooks et instructions supprimés" '[ ! -e "$P10/.github" ] && [ ! -e "$P10/.ai/agents/copilot.md" ] && grep -q "@AGENTS.md" "$P10/CLAUDE.md"'
python3 "$AE" --dir "$P10" --catalog "$CAT" init --yes --profile minimal --agents inconnu > "$T/inconnu.txt" 2>&1; code=$?
verifie "assistant inconnu : refus" '[ $code -ne 0 ] && grep -q "inconnu" "$T/inconnu.txt"'

echo "consignes des modules dans AGENTS.md"
CATI="$T/catalogue-instructions"; mkdir -p "$CATI"
cat > "$CATI/a-graphe.json" <<EOF
{"id":"t-graphe","name":"Graphe","description":"d","type":"mcp","order":1,"profiles":["solo"],"question":"?",
 "mcp":{"name":"tgraphe","scope":"project","config":{"type":"http","url":"https://graphe.test/mcp"}},
 "instructions":"interroger le graphe avant de lire les fichiers."}
EOF
cat > "$CATI/b-outil.json" <<EOF
{"id":"t-outil","name":"Outil","description":"d","type":"reglage","order":2,"profiles":[],"question":"?",
 "instructions":"lancer outil avant de committer."}
EOF
cat > "$CATI/c-muet.json" <<EOF
{"id":"t-muet","name":"Muet","description":"d","type":"reglage","order":3,"profiles":["solo"],"question":"?"}
EOF
P11="$T/projet11"; mkdir -p "$P11"
ai() { python3 "$AE" --dir "$P11" --catalog "$CATI" "$@" < /dev/null; }
ai init --yes --profile solo --agents claude-code,codex > /dev/null
verifie "MCP : ligne marquée Claude Code quand d'autres assistants n'ont pas le serveur" 'grep -qx -- "- Graphe (Claude Code) : interroger le graphe avant de lire les fichiers." "$P11/AGENTS.md"'
verifie "module sans consigne : rien ; titre dans le bloc ai-env" '! grep -q Muet "$P11/AGENTS.md" && sed -n "/ai-env:debut/,/ai-env:fin/p" "$P11/AGENTS.md" | grep -q "Outils installés"'
ai --yes module install t-outil > /dev/null
verifie "module install : ligne ajoutée, sans mention d'assistant" 'grep -qx -- "- Outil : lancer outil avant de committer." "$P11/AGENTS.md"'
ai --yes module remove t-graphe > /dev/null
verifie "module remove : ligne retirée" '! grep -q "Graphe" "$P11/AGENTS.md" && grep -q "Outil :" "$P11/AGENTS.md"'
ai init --yes --agents codex > /dev/null
ai --yes module install t-graphe > /dev/null
verifie "sans Claude Code : pas de ligne pour un MCP qu'aucun assistant n'a" '! grep -q "Graphe" "$P11/AGENTS.md" && grep -q "Outil :" "$P11/AGENTS.md"'
ai init --yes --agents claude-code > /dev/null
verifie "Claude Code seul : ligne sans mention d'assistant ; init sans assistant retiré garde les modules" 'grep -qx -- "- Graphe : interroger le graphe avant de lire les fichiers." "$P11/AGENTS.md"'
ai init --yes --agents claude-code,copilot > /dev/null
verifie "Claude Code et Copilot CLI : tous deux lisent .mcp.json, ligne sans mention" 'grep -qx -- "- Graphe : interroger le graphe avant de lire les fichiers." "$P11/AGENTS.md"'
ai init --yes --agents copilot,codex > "$T/cop1.txt"
verifie "Copilot CLI sans Claude Code : ligne marquée Copilot CLI, serveur gardé dans .mcp.json" 'grep -qx -- "- Graphe (Copilot CLI) : interroger le graphe avant de lire les fichiers." "$P11/AGENTS.md" && json "$P11/.mcp.json" "assert \"tgraphe\" in d[\"mcpServers\"]"'
P12="$T/projet12"; mkdir -p "$P12"
python3 "$AE" --dir "$P12" --catalog "$CATI" init --yes --profile solo --agents copilot < /dev/null > "$T/cop2.txt"
verifie "Copilot CLI seul : .mcp.json écrit, pas de .claude, message sur la confiance du dossier" 'json "$P12/.mcp.json" "assert d[\"mcpServers\"][\"tgraphe\"][\"type\"]==\"http\"" && [ ! -e "$P12/.claude" ] && grep -q "Copilot CLI lit aussi .mcp.json" "$T/cop2.txt"'
echo "Serena : configuration et langages (doctor)"
CATS="$T/catalogue-serena"; mkdir -p "$CATS"
python3 - "$ICI/catalog/serena.json" "$CATS/serena.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
d["detect"] = "true"; d["install"] = {"linux": "true", "mac": "true", "windows": "true"}
json.dump(d, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
EOF
P13="$T/projet13"; mkdir -p "$P13/node_modules/@angular/core" "$P13/frontend" "$P13/api"
echo '{}' > "$P13/frontend/angular.json"; echo '<Project/>' > "$P13/api/Api.csproj"
s13() { python3 "$AE" --dir "$P13" --catalog "$CATS" "$@" < /dev/null; }
s13 init --yes --profile minimal --agents claude-code,copilot > /dev/null; s13 --yes module install serena > /dev/null
verifie "Serena : lancé par la commande serena, mémoire de Serena désactivée, contexte claude-code" 'json "$P13/.mcp.json" "c=d[\"mcpServers\"][\"serena\"]; assert c[\"command\"]==\"serena\" and c[\"args\"][:2]==[\"start-mcp-server\",\"--context\"] and \"no-memories\" in c[\"args\"] and \"--project-from-cwd\" in c[\"args\"]"'
verifie "AGENTS.md : ligne Serena sans mention (Claude Code et Copilot CLI l'ont), mémoire désactivée" 'grep -q "^- Serena : .*mémoire du projet est celle d.ai-env" "$P13/AGENTS.md"'
s13 doctor > "$T/s1.txt"
verifie "doctor : project.yml absent signalé, Angular à ajouter à la main" 'grep -q "project.yml absent" "$T/s1.txt" && grep -q "sauf Angular" "$T/s1.txt"'
mkdir -p "$P13/.serena"; printf 'project_name: p13\nlanguages:\n- python\n- typescript\nignored_paths: []\n' > "$P13/.serena/project.yml"
s13 doctor > "$T/s2.txt"
verifie "doctor : ancienne clé languages: lue, angular et csharp manquants signalés (projets dans des sous-dossiers)" 'grep -q "Angular (frontend/angular.json), mais « angular » absent de language_servers:" "$T/s2.txt" && grep -q ".NET (api/Api.csproj), mais « csharp » absent" "$T/s2.txt" && ! grep -q "« python » absent" "$T/s2.txt"'
printf 'language_servers: [csharp, angular, typescript]  # commentaire\n' > "$P13/.serena/project.yml"
s13 doctor > "$T/s3.txt"
verifie "doctor : liste entre crochets lue, typescript à retirer avec angular" 'grep -q "retirer « typescript » et « html »" "$T/s3.txt" && ! grep -q "absent de language_servers" "$T/s3.txt"'
printf 'project_name: p13\nlanguage_servers:\n  - csharp_omnisharp\n  - angular\nlanguages_note: x\n' > "$P13/.serena/project.yml"
s13 doctor > "$T/s4.txt"
verifie "doctor : forme « - name: », variante csharp_omnisharp acceptée, rien à signaler" 'grep -q "configuration et langages cohérents" "$T/s4.txt"'
mv "$P13/node_modules" "$P13/frontend/node_modules"
s13 doctor > "$T/s5.txt"
verifie "doctor : @angular/core seulement dans frontend/node_modules, signalé (Serena le cherche à la racine)" 'grep -q "cherche @angular/core dans node_modules à la racine du projet" "$T/s5.txt" && grep -q "frontend/node_modules ne suffit pas" "$T/s5.txt" && grep -q "workspace npm" "$T/s5.txt"'
mv "$P13/frontend/node_modules" "$P13/node_modules"
python3 - "$P13/.mcp.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["mcpServers"]["serena"] = {"type": "stdio", "command": "uvx", "args": ["--from", "git+https://github.com/oraios/serena", "serena", "start-mcp-server"]}
json.dump(d, open(sys.argv[1], "w"))
EOF
s13 doctor > "$T/s6.txt"
verifie "doctor : ancienne configuration (uvx) signalée, avec la commande qui la met à jour" 'grep -q "configuration ancienne dans .mcp.json" "$T/s6.txt" && grep -q "ai-env module install serena" "$T/s6.txt"'
s13 --yes module install serena > /dev/null
verifie "module install serena : .mcp.json remis à jour" 'json "$P13/.mcp.json" "assert d[\"mcpServers\"][\"serena\"][\"command\"]==\"serena\""'
verifie "Serena sous Windows : uv avec le magasin de certificats du système (proxy)" 'json "$ICI/catalog/serena.json" "w=d[\"install\"][\"windows\"]; assert \"UV_SYSTEM_CERTS=true\" in w and \"UV_NATIVE_TLS=true\" in w and w.index(\"UV_SYSTEM_CERTS\") < w.index(\"uv tool install\")"'
verifie "Serena du catalogue : contexte claude-code, projet du dossier courant" 'grep -q "\"claude-code\"" "$ICI/catalog/serena.json" && grep -q "project-from-cwd" "$ICI/catalog/serena.json" && ! grep -q ide-assistant "$ICI/catalog/serena.json"'
ctx_serena() { json "$P13/.mcp.json" "a=d[\"mcpServers\"][\"serena\"][\"args\"]; print(a[a.index(\"--context\")+1])"; }
s13 init --yes --agents copilot > /dev/null
verifie "Copilot CLI seul : Serena en contexte copilot-cli, mémoire toujours désactivée" '[ "$(ctx_serena)" = copilot-cli ] && json "$P13/.mcp.json" "assert \"no-memories\" in d[\"mcpServers\"][\"serena\"][\"args\"]"'
s13 doctor > "$T/s7.txt"
verifie "doctor : contexte cohérent avec les assistants, rien à signaler" '! grep -q "contexte « " "$T/s7.txt"'
s13 init --yes --agents claude-code,copilot > /dev/null
verifie "Claude Code revenu : contexte claude-code" '[ "$(ctx_serena)" = claude-code ]'
s13 init --yes --agents copilot > /dev/null
python3 -c 'import json, sys
d = json.load(open(sys.argv[1])); a = d["mcpServers"]["serena"]["args"]; a[a.index("copilot-cli")] = "claude-code"
json.dump(d, open(sys.argv[1], "w"))' "$P13/.mcp.json"
s13 doctor > "$T/s8.txt"
verifie "doctor : contexte claude-code alors que seul Copilot CLI est choisi, signalé" 'grep -q "contexte « claude-code » dans .mcp.json, « copilot-cli » attendu" "$T/s8.txt"'
s13 init --yes --agents claude-code,copilot > /dev/null

echo "doctor : serveurs MCP de la configuration utilisateur (HOME isolé)"
python3 -c 'import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8")); d["detect"] = "true"
json.dump(d, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)' "$ICI/catalog/codegraph.json" "$CATS/codegraph.json"
s13 doctor > "$T/u0.txt"
verifie "rien hors du projet : aucune alerte de ce côté" 'grep -q "aucun module du catalogue" "$T/u0.txt" && ! grep -q "MCP Claude Code\|MCP Copilot" "$T/u0.txt"'
python3 -c 'import json, sys
d = {"mcpServers": {"codegraph": {"command": "codegraph", "args": ["serve", "--mcp"], "env": {"JETON": "secret-ne-pas-afficher"}},
                    "serena": {"command": "serena", "args": ["start-mcp-server"]}},
     "projects": {sys.argv[2]: {"mcpServers": {"serena-local": {"command": "uvx", "args": ["--from", "git+https://github.com/oraios/serena", "serena", "start-mcp-server"]}}}}}
json.dump(d, open(sys.argv[1], "w"))' "$HOME/.claude.json" "$(chemin "$P13")"
mkdir -p "$HOME/.copilot"
echo '{"mcpServers":{"graphe":{"type":"local","command":"codegraph.exe","args":["serve","--mcp"]},"serena":{"command":"serena","args":["start-mcp-server","--context","ide-assistant"]}}}' > "$HOME/.copilot/mcp-config.json"
s13 doctor > "$T/u1.txt"; code=$?
verifie "CodeGraph en portée utilisateur Claude Code à côté de Serena : signalé, avec la commande de retrait" '[ $code -eq 1 ] && grep -q "MCP Claude Code, portée utilisateur : codegraph (codegraph) incompatible avec serena" "$T/u1.txt" && grep -q "claude mcp remove codegraph -s user" "$T/u1.txt"'
verifie "CodeGraph reconnu par sa commande dans la configuration de Copilot CLI" 'grep -q "MCP Copilot CLI, configuration utilisateur : graphe (codegraph) incompatible" "$T/u1.txt" && grep -q "copilot mcp remove graphe" "$T/u1.txt"'
verifie "Serena locale (prioritaire sur .mcp.json) sans no-memories : signalée" 'grep -q "portée locale : serena-local lance Serena avec sa propre mémoire active" "$T/u1.txt" && grep -q "claude mcp remove serena-local -s local" "$T/u1.txt"'
verifie "Claude Code : Serena utilisateur masquée par celle de .mcp.json (approuvée), pas signalée" '! grep -q "portée utilisateur : serena lance" "$T/u1.txt"'
verifie "Copilot CLI, dossier non accepté : sa Serena utilisateur est chargée, mémoire active signalée avec la raison" 'grep -q "configuration utilisateur : serena lance Serena avec sa propre mémoire active.*le charge à la place de celui de .mcp.json tant que le dossier n.est pas accepté" "$T/u1.txt" && grep -q "i Copilot CLI : ce dossier n.est pas accepté durablement" "$T/u1.txt"'
verifie "Serena choisie par le projet : pas d'alerte « incompatible » pour elle, seulement pour CodeGraph" '! grep -q "serena (serena) incompatible" "$T/u1.txt"'
verifie "seuls les noms sont affichés, jamais la configuration" '! grep -q "secret-ne-pas-afficher" "$T/u1.txt"'
python3 -c 'import json, sys; f = open(sys.argv[1], "w"); f.write("// User settings belong in settings.json.\n// This file is managed automatically.\n"); json.dump({"trustedFolders": [sys.argv[2]]}, f)' "$HOME/.copilot/config.json" "$(chemin "$T")"
s13 doctor > "$T/u3.txt"
verifie "dossier accepté (parent dans trustedFolders, config.json ouvert par des commentaires //) : .mcp.json l'emporte, Serena utilisateur de Copilot pas signalée" '! grep -q "configuration utilisateur : serena lance" "$T/u3.txt" && ! grep -q "pas accepté durablement" "$T/u3.txt" && grep -q "graphe (codegraph) incompatible" "$T/u3.txt"'
echo '{"trustedFolders":[]}' > "$HOME/.copilot/config.json"
echo '{"mcpServers":{"serena":{"command":"serena","args":["start-mcp-server","--add-mode","no-memories"]}}}' > "$HOME/.copilot/mcp-config.json"
s13 doctor > "$T/u4.txt"
verifie "même nom que .mcp.json, dossier non accepté : risque signalé même sans problème de mémoire" 'grep -q "configuration utilisateur : serena porte le même nom qu.un serveur de .mcp.json" "$T/u4.txt" && grep -q "Yes, and remember this folder" "$T/u4.txt"'
echo '{"mcpServers":{"graphe":{"command":"codegraph","args":["serve","--mcp"]}}}' > "$HOME/.copilot/mcp-config.json"
rm -f "$HOME/.copilot/config.json"
COPILOT_HOME="$T/copilot-ailleurs" s13 doctor > "$T/u2.txt"
verifie "COPILOT_HOME respecté" '! grep -q "graphe (codegraph)" "$T/u2.txt"'
rm -f "$T/home/.claude.json" "$T/home/.copilot/mcp-config.json" "$T/home/.copilot/config.json"

echo "ai-env run : commandes du projet"
verifie "aucune commande reconnue : AGENTS.md le dit et explique l'ajout" 'grep -q "Commandes du projet : aucune enregistrée" "$P13/AGENTS.md"'
s13 run --add lint "ruff check . # style" > /dev/null
verifie "--add : config.yaml (commentaire gardé dans la valeur) et AGENTS.md à jour" 'grep -q "^  lint: \"ruff check . # style\"" "$P13/.ai/config.yaml" && grep -q "Commandes du projet : \`ai-env run lint\`" "$P13/AGENTS.md"'
s13 run --add serve "python -m http.server" --local > /dev/null
verifie "--local : .ai/local/commands.yaml, pas dans AGENTS.md, listée" 'grep -qx "serve: python -m http.server" "$P13/.ai/local/commands.yaml" && ! grep -q "run serve" "$P13/AGENTS.md" && s13 run | grep -q "serve .*(cette machine)"'
s13 run --add echoue "exit 3" > /dev/null; s13 run echoue > /dev/null 2>&1; code=$?
verifie "code de sortie de la commande rendu" '[ $code -eq 3 ]'
s13 run --add deux "[echo un > un.txt, exit 4, echo trois > trois.txt]" > /dev/null 2>&1
python3 -c 'import sys
f = sys.argv[1]; t = open(f).read()
open(f, "w").write(t.replace("  deux: \"[echo un > un.txt, exit 4, echo trois > trois.txt]\"", "  deux: [echo un > un.txt, exit 4, echo trois > trois.txt]"))' "$P13/.ai/config.yaml"
s13 run deux > /dev/null 2>&1; code=$?
verifie "liste : lancée dans l'ordre depuis la racine, arrêt au premier échec" '[ $code -eq 4 ] && [ -f "$P13/un.txt" ] && [ ! -e "$P13/trois.txt" ]'
s13 run deux > "$T/kg0.txt" 2>&1
verifie "arrêt au premier échec : étapes non lancées signalées, pas de bilan" 'grep -q "1 étape(s) non lancée(s)" "$T/kg0.txt" && ! grep -q "Bilan" "$T/kg0.txt"'
rm -f "$P13/un.txt" "$P13/trois.txt"
s13 run deux --keep-going > "$T/kg1.txt" 2>&1; code=$?
verifie "--keep-going : toutes les étapes lancées, code du premier échec, bilan par étape" '[ $code -eq 4 ] && [ -f "$P13/un.txt" ] && [ -f "$P13/trois.txt" ] && grep -q "^Bilan de deux :" "$T/kg1.txt" && grep -q "✓ echo un > un.txt" "$T/kg1.txt" && grep -q "✗ exit 4 .*(code 4)" "$T/kg1.txt" && grep -q "✓ echo trois > trois.txt" "$T/kg1.txt"'
rm -f "$P13/un.txt" "$P13/trois.txt"
s13 run --add reussit "[echo un > un.txt, echo deux > deux.txt]" > /dev/null 2>&1
python3 -c 'import sys
f = sys.argv[1]; t = open(f).read()
open(f, "w").write(t.replace("  reussit: \"[echo un > un.txt, echo deux > deux.txt]\"", "  reussit: [echo un > un.txt, echo deux > deux.txt]"))' "$P13/.ai/config.yaml"
s13 run reussit -k > "$T/kg2.txt" 2>&1; code=$?
verifie "--keep-going : tout réussit, code 0 et aucun ✗" '[ $code -eq 0 ] && grep -q "^Bilan de reussit :" "$T/kg2.txt" && ! grep -q "✗" "$T/kg2.txt"'
rm -f "$P13/un.txt" "$P13/deux.txt"
s13 run --dry-run reussit -k > "$T/kg3.txt" 2>&1
verifie "--dry-run avec --keep-going : rien n'est lancé, pas de bilan" '[ ! -e "$P13/un.txt" ] && ! grep -q "Bilan" "$T/kg3.txt"'
rm -f "$P13/un.txt" "$P13/deux.txt" "$P13/trois.txt"
s13 run --remove reussit > /dev/null
s13 run inconnue > "$T/inc.txt" 2>&1; code=$?
verifie "commande inconnue : erreur claire" '[ $code -eq 2 ] && grep -q "Commande inconnue : inconnue" "$T/inc.txt"'
s13 run --remove echoue > /dev/null; s13 run --remove deux > /dev/null
verifie "--remove : retirée" '! grep -q "echoue\|deux" "$P13/.ai/config.yaml"'

echo "ai-env run --unix et --shell : commandes unix lancées par bash ou dans WSL"
s13 run --shell > "$T/sh0.txt"
verifie_unix "--shell sans valeur : bash par défaut hors Windows" 'grep -q "Shell des commandes unix sur cette machine : bash (régler" "$T/sh0.txt"'
s13 run --shell cmd > "$T/sh1.txt" 2>&1; code=$?
verifie "--shell inconnu : refusé" '[ $code -ne 0 ] && grep -q "Shell inconnu : cmd" "$T/sh1.txt" && [ ! -e "$P13/.ai/local/config.yaml" ]'
s13 run --local --add x "echo x" --unix > "$T/sh1b.txt" 2>&1; code=$?
verifie "--unix refusé avec --local" '[ $code -ne 0 ] && grep -q "pas --local" "$T/sh1b.txt"'
s13 run --add syntaxe "[[ 1 == 1 ]] && echo oui > b.txt" --unix > /dev/null
s13 run --add args "python -c \"import sys; open('args.txt','w').write('|'.join(sys.argv[1:]))\"" --unix > /dev/null
s13 run --add systeme "[[ 1 == 1 ]] && echo oui > c.txt" > /dev/null
verifie "--unix : noté dans unix_commands de config.yaml" 'grep -qx "unix_commands: \[syntaxe, args\]" "$P13/.ai/config.yaml"'
s13 run --add syntaxe "[[ 2 == 2 ]] && echo oui > b.txt" > /dev/null
verifie "--add sans --unix : la marque est gardée" 'grep -qx "unix_commands: \[syntaxe, args\]" "$P13/.ai/config.yaml" && grep -q "2 == 2" "$P13/.ai/config.yaml"'
s13 run --shell bash > /dev/null
verifie "--shell bash : noté dans .ai/local/config.yaml (ignoré par Git)" 'grep -qx "shell: bash" "$P13/.ai/local/config.yaml" && [ -z "$(git -C "$P13" status --porcelain -- .ai/local)" ]'
s13 run syntaxe > /dev/null 2>&1; s13 run args -- "a b" c > /dev/null 2>&1; s13 run systeme > /dev/null 2>&1
verifie "unix : syntaxe bash comprise, python du projet, arguments transmis" 'grep -qx oui "$P13/b.txt" && [ "$(cat "$P13/args.txt")" = "a b|c" ]'
verifie "commande non marquée : shell du système, pas bash" '[ ! -e "$P13/c.txt" ]'
s13 run > "$T/sh2.txt"
verifie "liste : commandes unix marquées, shell affiché" 'grep -q "^  syntaxe .*(unix)$" "$T/sh2.txt" && ! grep -q "^  systeme .*(unix)" "$T/sh2.txt" && grep -q "Commandes unix lancées par : bash" "$T/sh2.txt"'
s13 run --shell wsl:docker-infomil > /dev/null
FW="$T/faux-wsl"; mkdir -p "$FW"; printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/wsl-args.txt"\n' "$T" > "$FW/wsl"; chmod +x "$FW/wsl"
PATH="$FW:$PATH" s13 run args -- "a b" > /dev/null 2>&1; code=$?
verifie_unix "wsl : distribution, dossier, bash -lc sans shell par défaut, python3 de Linux" '[ $code -eq 0 ] && [ "$(sed -n "1,3p;5,7p" "$T/wsl-args.txt" | tr "\n" " ")" = "-d docker-infomil --cd --exec bash -lc " ] && [ "$(sed -n 4p "$T/wsl-args.txt")" = "$P13" ] && sed -n 8p "$T/wsl-args.txt" | grep -q "^python3 -c .*'"'"'a b'"'"'$"'
rm -f "$T/wsl-args.txt"; s13 run --shell --no-login > /dev/null
verifie "--no-login : noté dans .ai/local/config.yaml, shell conservé, affiché par --shell" 'grep -qx "shell_login: false" "$P13/.ai/local/config.yaml" && grep -qx "shell: wsl:docker-infomil" "$P13/.ai/local/config.yaml" && s13 run --shell | grep -q "sans shell de connexion"'
PATH="$FW:$PATH" s13 run args -- "a b" > /dev/null 2>&1; code=$?
verifie_unix "wsl --no-login : bash -c et non bash -lc" '[ $code -eq 0 ] && [ "$(sed -n 6,7p "$T/wsl-args.txt" | tr "\n" " ")" = "bash -c " ]'
s13 run --shell --login > /dev/null
verifie "--login : shell_login retiré, shell conservé" '! grep -q "shell_login" "$P13/.ai/local/config.yaml" && grep -qx "shell: wsl:docker-infomil" "$P13/.ai/local/config.yaml"'
s13 run --shell wsl:docker-infomil --no-login > /dev/null
verifie "--shell avec --no-login en une fois" 'grep -qx "shell_login: false" "$P13/.ai/local/config.yaml"'
s13 run --shell --no-login deux > "$T/shl.txt" 2>&1; code=$?
verifie "--no-login avec un nom de commande : refusé" '[ $code -ne 0 ] && grep -q "s.utilise seul" "$T/shl.txt"'
s13 run --shell wsl:docker-infomil --login > /dev/null
rm -f "$T/wsl-args.txt"; PATH="$FW:$PATH" s13 run systeme > /dev/null 2>&1
verifie_unix "wsl : commande non marquée lancée hors WSL" '[ ! -e "$T/wsl-args.txt" ]'
s13 run args > "$T/sh3.txt" 2>&1; code=$?
verifie_unix "wsl absent : erreur claire" '[ $code -ne 0 ] && grep -q "wsl introuvable" "$T/sh3.txt"'
s13 run --shell none > /dev/null
verifie "--shell none : réglage retiré" '! grep -q "shell" "$P13/.ai/local/config.yaml"'
s13 run --remove syntaxe > /dev/null; s13 run --remove args > /dev/null; s13 run --remove systeme > /dev/null
verifie "--remove : marque retirée, unix_commands supprimé quand vide" '! grep -q "unix_commands" "$P13/.ai/config.yaml"'
rm -f "$P13/b.txt" "$P13/c.txt" "$P13/args.txt"

echo "Ancien Makefile posé par ai-env : repris puis supprimé"
python3 -c 'import re, sys
f = sys.argv[1]; t = open(f).read()
open(f, "w").write(re.sub(r"commands:.*\n(  .*\n)*", "", t))' "$P13/.ai/config.yaml"
printf 'PYTHON ?= $(firstword $(wildcard .venv/Scripts/python.exe .venv/bin/python) python3)\n\n.PHONY: test lint build coverage\n\ntest:\n\t$(PYTHON) -m pytest -q\n\tcd frontend && npm test\n\nlint:\n\truff check .\n\nbuild:\n\t@echo "make build : non configuré pour ce projet" && exit 1\n' > "$P13/Makefile"
cp "$ICI/catalog/permissions-base.json" "$CATS/"
python3 -c 'import json, re, sys
f = sys.argv[1]; t = open(f).read()
open(f, "w").write(re.sub(r"^modules: \[", "modules: [permissions-base, ", t, flags=re.M))
s = sys.argv[2]; d = json.load(open(s))
d.setdefault("permissions", {}).setdefault("allow", []).append("Bash(make *)")
json.dump(d, open(s, "w"), indent=2)' "$P13/.ai/config.yaml" "$P13/.claude/settings.json"
s13 context generate > "$T/mk.txt"
verifie "Bash(make *) remplacé par ai-env run *, accord demandé pour --add et --remove" 'json "$P13/.claude/settings.json" "p=d[\"permissions\"]; assert \"Bash(make *)\" not in p[\"allow\"] and \"Bash(ai-env run *)\" in p[\"allow\"]; assert p[\"ask\"]==[\"Bash(ai-env run --add*)\",\"Bash(ai-env run --remove*)\"]; assert \"Bash(git status*)\" not in p[\"allow\"]"'
verifie "commandes reprises, Makefile supprimé" '[ ! -e "$P13/Makefile" ] && grep -qx "  test: \[python -m pytest -q, cd frontend && npm test\]" "$P13/.ai/config.yaml" && grep -qx "  lint: ruff check ." "$P13/.ai/config.yaml" && ! grep -q "build:" "$P13/.ai/config.yaml"'
python3 -c 'import re, sys
f = sys.argv[1]; t = open(f).read()
open(f, "w").write(re.sub(r"commands:.*\n(  .*\n)*", "", t))' "$P13/.ai/config.yaml"
printf 'all: build\nbuild:\n\tgcc x.c\ntest:\n\t./lancer-tests\n' > "$P13/Makefile"
s13 context generate > /dev/null
python3 -c 'import json, sys
s = sys.argv[1]; d = json.load(open(s)); d["permissions"]["allow"].append("Bash(make *)"); json.dump(d, open(s, "w"), indent=2)' "$P13/.claude/settings.json"
s13 context generate > /dev/null
verifie "Makefile du projet : Bash(make *) gardé" 'json "$P13/.claude/settings.json" "assert \"Bash(make *)\" in d[\"permissions\"][\"allow\"]"'
verifie "Makefile du projet : gardé, ses cibles citées dans AGENTS.md" '[ -f "$P13/Makefile" ] && grep -q "Makefile : \`make test\`, \`make build\`" "$P13/AGENTS.md"'
rm -f "$P13/Makefile" "$P13/un.txt"
echo "Serena : .serena/project.yml créé à l'installation"
SB="$T/serena-bin"; mkdir -p "$SB"
cat > "$SB/serena.py" <<'PYEOF'
import os, sys
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "appels.txt"), "a").write(" ".join(sys.argv[1:]) + "\n")
if sys.argv[1:3] == ["project", "create"]:
    langues = [sys.argv[i + 1] for i, a in enumerate(sys.argv) if a == "--language"]
    if os.path.exists(".serena/project.yml"):
        sys.exit("Project already exists")
    os.makedirs(".serena", exist_ok=True)
    open(".serena/project.yml", "w").write("project_name: p\nlanguage_servers: [" + ", ".join(langues) + "]\n")
PYEOF
printf '#!/bin/sh\nexec python3 "$(dirname "$0")/serena.py" "$@"\n' > "$SB/serena"; chmod +x "$SB/serena"
printf '@python "%%~dp0serena.py" %%*\r\n' > "$SB/serena.cmd"
P14="$T/projet14"; mkdir -p "$P14/web" "$P14/api" "$P14/node_modules/@angular/core"
echo '{}' > "$P14/web/angular.json"; echo '<Project/>' > "$P14/api/Api.csproj"; echo 'print(1)' > "$P14/outil.py"
s14() { PATH="$SB:$PATH" python3 "$AE" --dir "$P14" --catalog "$CATS" "$@" < /dev/null; }
s14 init --yes --profile minimal --agents claude-code > /dev/null; s14 --yes module install serena > "$T/sp1.txt"
verifie "project.yml créé par serena project create, langages du projet (angular sans typescript ni html)" 'grep -qx "project create --language python --language csharp --language angular" "$SB/appels.txt" && grep -qx "language_servers: \[python, csharp, angular\]" "$P14/.serena/project.yml" && grep -q "npm install » à la racine" "$T/sp1.txt"'
s14 --yes module install serena > /dev/null
verifie "project.yml existant : pas recréé" '[ "$(grep -c "project create" "$SB/appels.txt")" = 1 ]'
s14 doctor > "$T/sp2.txt"
verifie "doctor : project.yml créé par ai-env cohérent avec le projet" 'grep -q "configuration et langages cohérents" "$T/sp2.txt"'
P15="$T/projet15"; mkdir -p "$P15"; echo 'print(1)' > "$P15/a.py"
PATH="$SB:$PATH" python3 "$AE" --dir "$P15" --catalog "$CATS" --yes --dry-run module install serena > "$T/sp3.txt" 2>&1
verifie "essai : création annoncée, rien d'écrit" 'grep -q "créer .serena/project.yml : serena project create --language python" "$T/sp3.txt" && [ ! -e "$P15/.serena" ]'
python3 "$AE" --dir "$P15" --catalog "$CATS" init --yes --profile minimal --agents claude-code < /dev/null > /dev/null
python3 "$AE" --dir "$P15" --catalog "$CATS" --yes module install serena < /dev/null > "$T/sp4.txt"
verifie "commande serena introuvable : commande à lancer plus tard, pas d'échec" 'grep -q "créer .serena/project.yml plus tard avec « serena project create --language python »" "$T/sp4.txt" && [ ! -e "$P15/.serena" ]'
echo "doctor : hooks rtk de Claude Code et de Copilot CLI comptés par assistant"
P17="$T/projet17"; mkdir -p "$P17"
python3 "$AE" --dir "$P17" --catalog "$CATS" init --yes --profile minimal --agents claude-code,copilot < /dev/null > /dev/null
mkdir -p "$HOME/.claude" "$HOME/.copilot/hooks"
echo '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"rtk hook claude"}]}]}}' > "$HOME/.claude/settings.json"
echo '{"version":1,"hooks":{"PreToolUse":[{"type":"command","command":"rtk hook copilot"}]}}' > "$HOME/.copilot/hooks/rtk-rewrite.json"
python3 "$AE" --dir "$P17" --catalog "$CATS" doctor < /dev/null > "$T/h1.txt" 2>&1
verifie "un hook rtk pour chacun : listés, pas additionnés" 'grep -q "Bash (utilisateur)" "$T/h1.txt" && grep -q "copilot utilisateur rtk-rewrite" "$T/h1.txt" && ! grep -q "plusieurs hooks PreToolUse" "$T/h1.txt"'
echo '{"version":1,"hooks":{"preToolUse":[{"type":"command","bash":"autre-filtre"}]}}' > "$HOME/.copilot/hooks/autre.json"
python3 "$AE" --dir "$P17" --catalog "$CATS" doctor < /dev/null > "$T/h2.txt" 2>&1
verifie "deux hooks shell lus par Copilot CLI (PreToolUse et preToolUse) : signalés pour lui seul" 'grep -q "plusieurs hooks PreToolUse sur Bash pour Copilot CLI" "$T/h2.txt" && ! grep -q "sur Bash pour Claude Code" "$T/h2.txt"'
P18="$T/projet18"; mkdir -p "$P18"
python3 "$AE" --dir "$P18" --catalog "$CATS" init --yes --profile minimal --agents copilot < /dev/null > /dev/null
mkdir -p "$P18/.claude"; echo '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"filtre-projet"}]}]}}' > "$P18/.claude/settings.json"
rm -f "$HOME/.copilot/hooks/autre.json"   # reste : rtk de Copilot CLI et rtk de Claude Code
python3 "$AE" --dir "$P18" --catalog "$CATS" doctor < /dev/null > "$T/h3.txt" 2>&1
verifie "Copilot CLI seul : hooks de Claude Code (~/.claude/settings.json) non listés, .claude/settings.json du projet listé (Copilot le lit)" '! grep -q "(utilisateur)" "$T/h3.txt" && grep -q "Bash (projet)" "$T/h3.txt" && grep -q "copilot utilisateur rtk-rewrite" "$T/h3.txt"'
verifie "Copilot CLI seul : son rtk et le hook du projet comptés ensemble" 'grep -q "plusieurs hooks PreToolUse sur Bash pour Copilot CLI" "$T/h3.txt"'
rm -rf "$HOME/.copilot" "$HOME/.claude/settings.json"

echo "Fins de ligne"
P16="$T/projet16"; mkdir -p "$P16"; printf '# Projet\r\nRègle maison.\r\n' > "$P16/AGENTS.md"
python3 "$AE" --dir "$P16" --catalog "$CATS" init --yes --profile minimal --agents claude-code < /dev/null > /dev/null
verifie "fichier existant en CRLF : gardé en CRLF, bloc ai-env compris" '[ "$(grep -c $'"'"'\r$'"'"' "$P16/AGENTS.md")" = "$(wc -l < "$P16/AGENTS.md")" ] && grep -q "ai-env:debut" "$P16/AGENTS.md"'
verifie "fichiers créés par ai-env : fins de ligne LF, sur toutes les machines" '! grep -q $'"'"'\r'"'"' "$P16/.ai/config.yaml" "$P16/CLAUDE.md" "$P16/.claude/settings.json" "$P16/.ai/memory/index.md"'
printf '\xef\xbb\xbf# Projet\nR\xc3\xa8gle.\n' > "$P16/GEMINI.md"; printf 'R\xe8gle en latin-1.\n' > "$P16/AGENTS.md"
python3 "$AE" --dir "$P16" --catalog "$CATS" context generate < /dev/null > "$T/enc1.txt" 2>&1; code=$?
verifie "fichier qui n'est pas en UTF-8 : erreur claire, pas de trace Python" '[ $code -eq 2 ] && grep -q "AGENTS.md n.est pas en UTF-8" "$T/enc1.txt" && ! grep -q Traceback "$T/enc1.txt"'
printf '\xef\xbb\xbf# Projet\nR\xc3\xa8gle.\n' > "$P16/AGENTS.md"
python3 "$AE" --dir "$P16" --catalog "$CATS" context generate < /dev/null > /dev/null 2>&1; code=$?
verifie "fichier UTF-8 avec BOM (Bloc-notes) : lu, bloc ajouté, texte gardé" '[ $code -eq 0 ] && grep -q "ai-env:debut" "$P16/AGENTS.md" && grep -q "Règle." "$P16/AGENTS.md"'
echo
if [ $ECHECS -eq 0 ]; then echo "TOUT PASSE"; else echo "$ECHECS ÉCHEC(S)"; exit 1; fi
