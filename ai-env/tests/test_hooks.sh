#!/usr/bin/env bash
# Tests des hooks d'ai-env pour Copilot CLI, Gemini CLI, Cursor et Codex (formats tirés de leur documentation officielle).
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
json() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); $2" "$1"; }

CAT="$T/catalogue"; mkdir -p "$CAT"
P="$T/projet"; mkdir -p "$P/.cursor" "$P/.gemini"
git -C "$P" init -q -b main
echo '{"version": 1, "hooks": {"afterFileEdit": [{"command": ".cursor/hooks/format.sh"}]}}' > "$P/.cursor/hooks.json"
echo '{"theme": "sombre", "hooks": {"BeforeTool": [{"matcher": "write_file", "hooks": [{"name": "perso", "type": "command", "command": "perso.sh"}]}]}}' > "$P/.gemini/settings.json"
ae() { python3 "$AE" --dir "$P" --catalog "$CAT" "$@" < /dev/null; }

echo "init avec les cinq assistants"
ae init --yes --agents claude-code,copilot,gemini,cursor,codex > "$T/init.txt"; code=$?
verifie "code 0" '[ $code -eq 0 ]'
verifie "Copilot : .github/hooks/ai-env.json (version 1, preToolUse et agentStop)" 'json "$P/.github/hooks/ai-env.json" "assert d[\"version\"]==1; h=d[\"hooks\"]; assert \"--format copilot\" in h[\"preToolUse\"][0][\"bash\"] and \"hook stop\" in h[\"agentStop\"][0][\"bash\"]"'
verifie "Gemini : BeforeTool et AfterAgent ajoutés, réglages et hook existants gardés" 'json "$P/.gemini/settings.json" "assert d[\"theme\"]==\"sombre\"; b=d[\"hooks\"][\"BeforeTool\"]; assert any(h[\"name\"]==\"perso\" for g in b for h in g[\"hooks\"]); assert any(\"--format gemini\" in h[\"command\"] for g in b for h in g[\"hooks\"]); assert d[\"hooks\"][\"AfterAgent\"]"'
verifie "Cursor : preToolUse et stop ajoutés, afterFileEdit existant gardé" 'json "$P/.cursor/hooks.json" "h=d[\"hooks\"]; assert h[\"afterFileEdit\"][0][\"command\"]==\".cursor/hooks/format.sh\"; assert \"--format cursor\" in h[\"preToolUse\"][0][\"command\"] and h[\"stop\"]"'
verifie "Codex : .codex/hooks.json (PreToolUse avec apply_patch, Stop)" 'json "$P/.codex/hooks.json" "h=d[\"hooks\"]; assert \"apply_patch\" in h[\"PreToolUse\"][0][\"matcher\"]; assert \"--format codex\" in h[\"Stop\"][0][\"hooks\"][0][\"command\"]"'
verifie "impact utilisateur signalé : approbation dans Codex, avertissement de Gemini" 'grep -q "Codex demande d.approuver" "$T/init.txt" && grep -q "Gemini CLI avertit" "$T/init.txt"'
avant="$(cd "$P" && find .github .gemini .cursor .codex .claude -type f | sort | xargs md5sum)"
ae init --yes > "$T/init2.txt"
apres="$(cd "$P" && find .github .gemini .cursor .codex .claude -type f | sort | xargs md5sum)"
verifie "relance : rien ne change, pas de doublon, pas de nouvel avertissement" '[ "$avant" = "$apres" ] && ! grep -q "Codex demande" "$T/init2.txt"'
git -C "$P" add -A && git -C "$P" commit -qm init
ae doctor > "$T/doc.txt"
verifie "doctor : protection vue pour chaque assistant" '[ "$(grep -c "protection ✓" "$T/doc.txt")" = 5 ]'
verifie "doctor : hooks de Copilot (.github/hooks) comptés par événement" 'grep -q "preToolUse .*protection ai-env (copilot)" "$T/doc.txt" && grep -q "agentStop .*rappel ai-env (copilot)" "$T/doc.txt"'

echo "Protection de la mémoire : chaque format"
pre() { printf '%s' "$2" | python3 "$AE" --dir "$P" hook pretool --format "$1"; }
verifie "Copilot (camelCase, toolArgs en texte JSON) : edit dans .ai/memory refusé" 'pre copilot "{\"toolName\":\"edit\",\"toolArgs\":\"{\\\"path\\\":\\\".ai/memory/decisions/a.md\\\"}\"}" | grep -q "\"permissionDecision\": \"deny\""'
verifie "Copilot : bash qui écrit dans .ai/inbox refusé, view autorisé" 'pre copilot "{\"toolName\":\"bash\",\"toolArgs\":\"{\\\"command\\\":\\\"echo x > .ai/inbox/proposed/a.md\\\"}\"}" | grep -q deny && [ -z "$(pre copilot "{\"toolName\":\"view\",\"toolArgs\":\"{\\\"path\\\":\\\".ai/memory/index.md\\\"}\"}")" ]'
verifie "Copilot (format compatible snake_case) : Write refusé" 'pre copilot "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\".ai/memory/x.md\"}}" | grep -q deny'
ps_copilot() { python3 -c 'import json,sys; print(json.dumps({"toolName":"powershell","toolArgs":json.dumps({"command":sys.argv[1]})}))' "$1" | python3 "$AE" --dir "$P" hook pretool --format copilot; }
for c in 'Set-Content .ai\inbox\proposed\a.md x' 'Remove-Item -Recurse .AI\Memory\decisions' '"x" | Out-File -FilePath .ai/memory/a.md' \
         "[System.IO.File]::WriteAllText('.ai\\memory\\a.md','x')" 'ni .ai\memory\a.md' 'echo x > .ai\memory\a.md' 'echo "x > .ai/memory/a.md' \
         'cat $(del .ai\memory\a.md)' 'type .ai\memory\a.md & del .ai\memory\b.md' 'grep x .ai/memory/a.md > .ai/memory/b.md' \
         'ls .ai\memory\*.md | % { del $_ }' 'gci .ai\memory -Recurse | ri' 'del.exe .ai\memory\a.md' 'grep -rl x .ai/memory | xargs sed -i s/x/y/' \
         'grep "$(rm .ai/memory/a.md)" x' 'grep "a" b; rm ".ai/memory/a.md"' $'cat <<F\nl\'a\nF\nrm .ai/memory/a.md # l\'b'; do
  verifie "Copilot sous Windows : écriture refusée : $c" 'ps_copilot "$c" | grep -q deny'
done
for c in 'grep copy .ai/memory/index.md 2>&1' 'rg del .ai/memory' 'git diff del -- .ai/memory' 'grep python .ai/memory/index.md' \
         "grep -r 'rm' .ai/memory" "grep -E 'cp|mv' .ai/memory/index.md" "grep 'a;del' .ai/memory/index.md" 'grep "x > y" .ai/memory/index.md' \
         'Get-Content .ai\memory\index.md | Select-String del' 'cat .ai/memory/index.md | tee /tmp/copie.txt' 'Select-String -Pattern copy -Path .ai\memory\index.md' \
         'Get-Content .ai\memory\index.md' 'Select-String -Path .ai\memory\*.md -Pattern ttl 2>$null' \
         '& C:\outils\ai-env\ai-env.cmd memory propose --title t --source ".ai\memory\index.md"' \
         'python "C:\outils\ai-env\ai-env" memory archive dec-001 ; type .ai\memory\index.md'; do
  verifie "Copilot sous Windows : autorisé : $c" '[ -z "$(ps_copilot "$c")" ]'
done
verifie "Gemini : write_file refusé (decision deny + reason)" 'pre gemini "{\"tool_name\":\"write_file\",\"tool_input\":{\"file_path\":\"$(chemin "$P")/.ai/memory/operations/a.md\",\"content\":\"x\"}}" | grep -q "\"decision\": \"deny\", \"reason\""'
verifie "Gemini : run_shell_command qui écrit refusé, replace ailleurs autorisé" 'pre gemini "{\"tool_name\":\"run_shell_command\",\"tool_input\":{\"command\":\"sed -i s/a/b/ .ai/memory/decisions/d.md\"}}" | grep -q deny && [ -z "$(pre gemini "{\"tool_name\":\"replace\",\"tool_input\":{\"file_path\":\"$P/named.conf\"}}")" ]'
verifie "Cursor : Write refusé (permission deny, message pour l'agent et pour l'utilisateur)" 'pre cursor "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$(chemin "$P")/.ai/memory/a.md\"}}" | grep -q "\"permission\": \"deny\".*user_message.*agent_message"'
verifie "Cursor : outil autorisé → réponse « allow » explicite (Cursor bloque sur une réponse vide)" 'pre cursor "{\"tool_name\":\"Shell\",\"tool_input\":{\"command\":\"ls\"}}" | grep -qx "{\"permission\": \"allow\"}"'
verifie "Cursor : entrée illisible → « allow »" 'pre cursor "pas du json" | grep -qx "{\"permission\": \"allow\"}"'
verifie "Codex : apply_patch qui touche la mémoire refusé" 'pre codex "{\"tool_name\":\"apply_patch\",\"tool_input\":{\"command\":\"*** Begin Patch\n*** Update File: .ai/memory/decisions/a.md\n@@\n-x\n+y\n*** End Patch\"}}" | grep -q "\"permissionDecision\": \"deny\""'
verifie "Codex : apply_patch ailleurs autorisé" '[ -z "$(pre codex "{\"tool_name\":\"apply_patch\",\"tool_input\":{\"command\":\"*** Begin Patch\n*** Add File: notes.txt\n+x\n*** End Patch\"}}")" ]'

echo "ai-env absent de la machine : l'assistant n'est jamais bloqué"
cmd_cursor="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["preToolUse"][0]["command"])' "$P/.cursor/hooks.json")"
cmd_copilot="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["preToolUse"][0]["bash"])' "$P/.github/hooks/ai-env.json")"
sortie_cursor="$(echo '{}' | env PATH=/usr/bin:/bin sh -c "$cmd_cursor")"
echo '{}' | env PATH=/usr/bin:/bin sh -c "$cmd_copilot" > "$T/sans.txt"; code=$?
verifie "Cursor : « allow » même sans ai-env" '[ "$sortie_cursor" = "{\"permission\": \"allow\"}" ]'
verifie "Copilot : code 0 et silence sans ai-env (un échec refuserait l'outil)" '[ $code -eq 0 ] && [ ! -s "$T/sans.txt" ]'
verifie "Copilot : variante PowerShell (Windows) qui finit par exit 0, et cwd à la racine du dépôt" 'json "$P/.github/hooks/ai-env.json" "h=d[\"hooks\"]; assert all(\"Get-Command ai-env\" in e[0][\"powershell\"] and e[0][\"powershell\"].endswith(\"exit 0\") and e[0][\"cwd\"]==\".\" for e in h.values())"'
cmd_claude="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["PreToolUse"][0]["hooks"][0]["command"])' "$P/.claude/settings.json")"
echo '{}' | env PATH=/usr/bin:/bin sh -c "$cmd_claude" > /dev/null 2>&1; code=$?
verifie "Claude Code (fichier aussi lu par Copilot CLI) : code 0 sans ai-env" '[ $code -eq 0 ]'
if command -v pwsh > /dev/null; then
  cmd_ps="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["preToolUse"][0]["powershell"])' "$P/.github/hooks/ai-env.json")"
  echo '{}' | env PATH=/usr/bin:/bin "$(command -v pwsh)" -NoProfile -Command "$cmd_ps" > "$T/ps.txt" 2>/dev/null; code=$?
  verifie "PowerShell : code 0 et rien sur la sortie sans ai-env" '[ $code -eq 0 ] && [ ! -s "$T/ps.txt" ]'
fi
python3 - "$P/.claude/settings.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1]))
d["hooks"]["PreToolUse"] = [{"matcher": "Edit|Write|MultiEdit|NotebookEdit|Bash", "hooks": [{"type": "command", "command": "ai-env hook pretool"}]}]
d["hooks"]["Stop"] = [{"hooks": [{"type": "command", "command": "ai-env hook stop"}]}]
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
ae context generate > /dev/null
verifie "mise à jour : anciens hooks Claude (commande nue) remplacés, sans doublon" 'json "$P/.claude/settings.json" "h=d[\"hooks\"]; c=[x[\"command\"] for e in (\"PreToolUse\",\"Stop\") for g in h[e] for x in g[\"hooks\"]]; assert c==[\"ai-env hook pretool; exit 0\",\"ai-env hook stop; exit 0\"], c"'
PYTHONIOENCODING=ascii ae doctor > "$T/ascii.txt" 2>&1
verifie "sortie redirigée dans un encodage non UTF-8 : pas de plantage sur « ✓ »" '! grep -q UnicodeEncodeError "$T/ascii.txt" && grep -q "✓" "$T/ascii.txt"'

echo "Rappel de fin de session : chaque format"
stop() { printf '%s' "$2" | python3 "$AE" --dir "$P" hook stop --format "$1"; }
echo "zone" > "$P/named.conf"
verifie "Copilot (agentStop) : decision block" 'stop copilot "{\"sessionId\":\"c1\",\"stopReason\":\"end_turn\"}" | grep -q "\"decision\": \"block\""'
verifie "un seul rappel par session" '[ -z "$(stop copilot "{\"sessionId\":\"c1\"}")" ]'
verifie "Gemini (AfterAgent) : decision deny (relance l'agent)" 'stop gemini "{\"session_id\":\"g1\",\"prompt_response\":\"fini\"}" | grep -q "\"decision\": \"deny\""'
verifie "Cursor (stop) : followup_message" 'stop cursor "{\"conversation_id\":\"k1\",\"status\":\"completed\",\"loop_count\":0}" | grep -q "followup_message"'
verifie "Cursor : pas de nouveau rappel dans la boucle relancée" '[ -z "$(stop cursor "{\"conversation_id\":\"k2\",\"status\":\"completed\",\"loop_count\":1}")" ]'
verifie "Codex (Stop) : decision block, sauf si déjà relancé" 'stop codex "{\"session_id\":\"x1\",\"stop_hook_active\":false}" | grep -q block && [ -z "$(stop codex "{\"session_id\":\"x2\",\"stop_hook_active\":true}")" ]'
ae memory propose --category experiences --title "named.conf réécrit" --source "essai" --text "Contenu remplacé." > /dev/null
verifie "mémoire touchée pendant la session : pas de rappel" '[ -z "$(stop copilot "{\"sessionId\":\"c3\"}")" ]'
git -C "$P" add -A && git -C "$P" commit -qm "travail"
echo "autre" > "$P/autre.txt"
sed -i 's/^stop_reminder: block/stop_reminder: message/' "$P/.ai/config.yaml"
verifie "mode message : Gemini affiche un message, Copilot se tait" 'stop gemini "{\"session_id\":\"g5\"}" | grep -q systemMessage && [ -z "$(stop copilot "{\"sessionId\":\"c5\"}")" ]'
ae context generate > /dev/null
verifie "mode message : rappel retiré de Copilot, Cursor et Codex, gardé chez Gemini" '! json "$P/.github/hooks/ai-env.json" "assert \"agentStop\" in d[\"hooks\"]" 2>/dev/null && ! grep -q "hook stop" "$P/.cursor/hooks.json" "$P/.codex/hooks.json" && grep -q "hook stop" "$P/.gemini/settings.json"'

echo "Désactivation"
sed -i 's/^stop_reminder: message/stop_reminder: off/; s/^protect_memory: true/protect_memory: false/' "$P/.ai/config.yaml"
ae context generate > /dev/null
verifie "plus rien : fichier Copilot supprimé, fichier Codex supprimé" '[ ! -e "$P/.github/hooks/ai-env.json" ] && [ ! -e "$P/.codex/hooks.json" ]'
ae doctor > "$T/doc2.txt"
verifie "doctor : protection désactivée, pas d'alerte à ce sujet" '! grep -q "protection de la mémoire absente" "$T/doc2.txt"'
verifie "Cursor et Gemini : nos hooks retirés, ceux de l'utilisateur gardés" '! grep -q "ai-env hook" "$P/.cursor/hooks.json" "$P/.gemini/settings.json" && grep -q format.sh "$P/.cursor/hooks.json" && grep -q perso.sh "$P/.gemini/settings.json" && grep -q sombre "$P/.gemini/settings.json"'

echo
if [ $ECHECS -eq 0 ]; then echo "TOUT PASSE"; else echo "$ECHECS ÉCHEC(S)"; exit 1; fi
