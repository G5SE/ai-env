# ai-env

Prépare un projet pour plusieurs assistants IA (Claude Code, Codex, Cursor, Copilot, Gemini) et leur donne une **mémoire commune, courte et versionnée dans Git**. Il installe aussi les outils éprouvés (rtk, CodeGraph, Context7, Jira…) sans les recoder.

Script Python 3 sans dépendance, lancé dans le terminal : **il ne consomme aucun token**. Relançable sans risque. Spécification : [`docs/ai-env.md`](../docs/ai-env.md).

État : **v0.1.0**, testée (`tests/test_ai_env.sh`, `tests/test_memory.sh` et `tests/test_hooks.sh`, 332 vérifications, sous Linux et sous Windows à chaque push (`.github/workflows/tests.yml`)) et essayée sur un projet BIND9 de démonstration avec de vraies sessions Claude Code (`docs/essai-ai-env.md`, projet recréé par `tests/demo/create-bind9-project.sh`). Pas encore essayée sur un vrai projet.

```bash
git clone https://github.com/G5SE/ai-env.git   # une seule fois
cd mon-projet
python3 /chemin/vers/ai-env/ai-env/ai-env init --dry-run   # voir ce qui serait fait
python3 /chemin/vers/ai-env/ai-env/ai-env init           # questions puis installation
```

`init` propose de créer la commande `ai-env` (lien dans `~/.local/bin`) : les assistants l'appellent pour chercher et proposer des connaissances. `~/.local/bin` doit être dans le PATH. Sous Windows, ajouter ce dossier (celui du lanceur `ai-env.cmd`) au PATH de l'utilisateur : `init` affiche la commande PowerShell.

## Commandes

| Commande | Effet |
|---|---|
| `ai-env init` | questions (profil, assistants, modules), puis création de `.ai/`, des instructions et installation des modules |
| `ai-env doctor` | bilan complet ; code 1 s'il y a une alerte |
| `ai-env status` | résumé : assistants, modules, connaissances, propositions en attente |
| `ai-env update` | met à jour ai-env (`git pull` de ce dépôt), puis régénère instructions et index |
| `ai-env module list` / `install <nom>` / `remove <nom>` | catalogue des modules ; ajout ; retrait du projet (réglages, serveur MCP, plugin, configuration de la machine) |
| `ai-env run <nom>` | lance une commande du projet depuis sa racine et rend son code de sortie ; arguments à transmettre après `--` (`ai-env run test -- -k zone`). Sans nom : la liste. `--add <nom> "<commande>"` / `--remove <nom>` pour la tenir à jour, `--local` pour une commande propre à la machine |
| `ai-env context generate` | régénère le bloc d'`AGENTS.md`, les fichiers de chaque assistant et l'index |
| `ai-env memory search "<mots>"` / `--tag <étiquette>` | cherche dans la mémoire, les propositions et les refus, par mots ou par étiquette |
| `ai-env memory propose` | propose une connaissance (options, ou questions dans un terminal) |
| `ai-env memory import <fichier>` | reprend un document existant (décisions, journal de lot…) : une proposition par section `##`, toujours relue par un humain ; `--category` (decisions par défaut), `--tags`, `--level N`. Date prise dans le titre si présente ; sections vides, trop longues (> 40 lignes) ou déjà importées écartées |
| `ai-env memory review` | relecture humaine : accepter, tout accepter pour une catégorie, accepter comme nouvelle version d'une connaissance publiée (choisie parmi les plus proches ou par son id ; l'ancienne devient périmée), refuser (avec raison), passer ; sans terminal : `--accept ID --replaces ANCIEN` ; `--category` pour une seule catégorie. Refusée quand elle est lancée par un assistant (variables `CLAUDECODE`, `COPILOT_CLI`, `GEMINI_CLI`), même avec `--accept` |
| `ai-env memory review --stale` | connaissances dont un fichier cité a changé : confirmer, mettre à jour, archiver |
| `ai-env memory archive <id>` | archive une connaissance |
| `ai-env sync` | commit de la mémoire, `git pull --rebase`, envoi seulement sur accord (`--push`) |
| `ai-env hook stop` / `pretool` / `pre-commit` | appelés par les hooks des assistants et de Git : rappel de fin de session, protection et vérification de la mémoire |

Options communes : `--dir`, `--yes` (réponses par défaut), `--dry-run` (ne change rien ; sans terminal, réponses par défaut), `--catalog`. Pour `init` : `--profile minimal|solo|team`, `--agents claude-code,codex,…` (ou `tous`). Pour `memory propose` : `--category`, `--title`, `--source`, `--text`, `--files`, `--tags`, `--replaces`, `--agent`.

**Commandes du projet** (`ai-env run`) : elles remplacent le Makefile, que `make` rendait inutilisable sous Windows. Elles sont dans la section `commands` de `.ai/config.yaml` (versionnée), et celles propres à une machine dans `.ai/local/commands.yaml` (ignoré par Git, prioritaire) :

```yaml
commands:
  test: [python -m pytest -q, cd frontend && npm test -- --watch=false]   # liste : lancée dans l'ordre, arrêt au premier échec
  lint: ruff check .
```

- Chaque commande est lancée depuis la racine du projet par le shell du système (`sh` sous Linux, `cmd` sous Windows) : écrire des commandes valables dans les deux (`&&` l'est).
- `python` ou `python3` en tête est remplacé par le Python du `.venv` (ou `venv`) du projet s'il existe, sinon par celui qui lance ai-env.
- **Commandes unix** (`ai-env run --add <nom> "<commande>" --unix`, notées dans `unix_commands` de `config.yaml`) : celles qui demandent un shell Unix (bash, Docker…). Hors Windows, elles sont lancées par bash. Sous Windows, par le shell réglé pour la machine (`ai-env run --shell …`, noté dans `.ai/local/config.yaml`, ignoré par Git) : `wsl` ou `wsl:<distribution>` les lance dans WSL (`wsl -d <distribution> --cd <projet> --exec bash -lc "<commande>"`, `python` y devient le Python Linux du `.venv` s'il existe, sinon `python3`), `bash` par Git Bash ; sans réglage, elles refusent de partir avec la commande à lancer. Les autres commandes restent lancées par le shell du système. `--add` sans `--unix` garde la marque d'une commande déjà marquée ; `--remove` l'enlève. `--shell` seul affiche le réglage, `--shell none` le retire. `--shell --no-login` lance WSL par `bash -c` au lieu de `bash -lc` (plus de bannière du profil de connexion) ; `--login` revient au défaut. `ai-env run <nom> --keep-going` (`-k`) lance toutes les étapes d'une liste malgré un échec, avec un bilan par étape. Ainsi `config.yaml` reste le même partout, et le nom de la distribution reste sur la machine.
- `init` remplit `test` une fois, si pytest, unittest, `npm test`, `go test` ou `cargo test` est reconnu (+ `npm test` des sous-dossiers comme `frontend/`).
- `AGENTS.md` cite les commandes partagées (`ai-env run test`…) et demande aux assistants d'enregistrer avec `--add` une commande utile qui manque, en le signalant. La ligne est recalculée à chaque `--add`, `--remove` et `context generate`.
- Un `Makefile` posé par une version précédente d'ai-env est repris dans `commands` puis supprimé par `ai-env update` (ou `context generate`). Un Makefile écrit pour le projet est gardé, et ses cibles configurées restent citées dans `AGENTS.md`.
- `ai-env run` seul (la liste) est autorisé sans demande pour Claude Code. Avec le module `permissions-base`, `ai-env run *` l'est aussi, mais `--add` et `--remove` demandent l'accord, car une commande enregistrée peut tout faire.

**Choix des assistants** : sans `--agents`, `init` affiche un menu numéroté (1 à 5, puis « tous ») ; on répond par numéros ou par noms (`4` ou `copilot,gemini`). Par défaut : les assistants déjà choisis, sinon ceux installés sur la machine (marqués « installé »), sinon Claude Code. Seuls les fichiers des assistants choisis sont créés. Un assistant retiré de la liste à un nouvel `init` perd ce qu'ai-env avait posé pour lui (bloc d'instructions, règle Cursor, hooks, réglages ai-env de `.claude/settings.json`, consignes restées vides) ; le texte et les réglages de l'utilisateur sont gardés, et la configuration des modules sur la machine (`rtk init -g`…) n'est pas défaite (la commande pour le faire est affichée).

Les noms techniques (options, clés de `config.yaml`, champs des connaissances et du catalogue) sont en anglais ; les messages et la documentation sont en français. Un projet préparé avec les anciens noms français est converti par `ai-env context generate`.

## Ce qu'il crée dans le projet

```text
AGENTS.md                 bloc ai-env : instructions communes à tous les assistants
CLAUDE.md                 bloc ai-env : @AGENTS.md, @.ai/memory/index.md, @.ai/agents/claude-code.md
.ai/config.yaml           profile, agents, validation, index, stop_reminder, protect_memory, check_commit, secrets, modules
.ai/memory/index.md       généré : une ligne par connaissance active, seul fichier lu à chaque session
.ai/memory/<catégorie>/   architecture, decisions, operations, experiences : un fait court par fichier
.ai/inbox/proposed/       propositions en attente de relecture
.ai/inbox/rejected/       refus et leur raison (un agent ne repropose pas la même chose)
.ai/agents/<assistant>.md consignes propres à un assistant (facultatif)
.ai/integrations/         modules installés et leurs réglages sans secret
.ai/local/                propre à la machine, ignoré par git
```

Fichiers selon les assistants : voir le tableau plus bas. Hooks : `.claude/settings.json`, `.github/hooks/ai-env.json`, `.gemini/settings.json`, `.cursor/hooks.json`, `.codex/hooks.json`. Les fichiers existants sont gardés : seuls des blocs balisés `<!-- ai-env:debut/fin -->` ou les entrées d'ai-env sont ajoutés, vos propres réglages et hooks restent.

Pour Claude Code (et seulement s'il fait partie des assistants choisis), il ajoute aussi les réglages `.claude/settings.json` (permissions, serveurs MCP pré-approuvés, plugins) ; `.mcp.json` est écrit pour les serveurs MCP de portée projet. Les secrets (jeton Jira) ne sont jamais écrits dans le projet.

## La mémoire

Un fichier par connaissance, avec un en-tête :

```markdown
---
id: dec-003
title: Zones DNS signées avec DNSSEC
category: decisions
status: active
date: 2026-11-23
agent: claude-code
source: RFC 9364 ; discussion du 2026-11-23
files: [named.conf]
tags: [dnssec, zones]
replaces: dec-001
---
Toutes les zones publiques sont signées.
```

Cycle : `propose` → contrôles sans token → `inbox/proposed/` → `review` par un humain → `memory/` + index + commit. Dans les catégories en validation `auto` (par défaut : opérations et expériences), la connaissance est publiée après les contrôles.

Contrôles : catégorie, titre d'une ligne, **source obligatoire**, texte de 40 lignes au plus, secrets (jetons, clés, mots de passe, et motifs propres au projet : clé `secrets` de `config.yaml`), doublon d'un titre actif ou en attente, ressemblance avec un refus. Une forte ressemblance avec un refus bloque. Une ressemblance partielle avec un refus, ou un **doublon probable** (même texte sous un autre titre, ou mêmes fichiers cités et titre proche), impose une relecture humaine, même en `auto`.

`replaces` passe l'ancienne connaissance en `superseded` ; `memory archive` en `archived`. `replaces` peut aussi viser une proposition en attente : `review` ne montre que la plus récente, et l'accepter classe l'ancienne dans `inbox/rejected/` (« remplacée par … »), en suivant la chaîne s'il y en a plusieurs. Une proposition qui remplace une proposition en attente est toujours relue par un humain. La version remplacée peut garder le même titre. Rien n'est supprimé : Git garde l'historique.

Une connaissance qui cite des fichiers (`files:`) est **à revoir** quand l'un d'eux disparaît ou change (commit) après sa date : `status` et `doctor` le signalent, `memory review --stale` permet de la confirmer (champ `verified:` mis à la date du jour), de la mettre à jour ou de l'archiver.

Pour tous les assistants, `status`, `sync` et `doctor` rappellent quand 5 commits hors des fichiers gérés par ai-env ont été faits depuis la dernière connaissance. Les fichiers gérés sont `.ai/memory`, `.ai/inbox`, `.ai/agents`, `.ai/integrations`, `.ai/local` et `.ai/config.yaml` : le reste de `.ai/` (par exemple `.ai/docs/`) compte comme du travail du projet.

Les **étiquettes** (`tags:`, posées avec `memory propose --tags devis,ticket`) regroupent les connaissances d'un même sujet, au-delà des quatre catégories : `memory search --tag devis` les rend toutes, et l'index les affiche (`#devis`). Elles sont choisies par vous ou par l'assistant (en reprenant les existantes) : minuscules, sans espace.

L'index tient dans `index.max_lines` (150 par défaut, environ 3 000 tokens) : au-delà, chaque catégorie ne montre que ses entrées les plus récentes et renvoie à `memory search`.

### Ce qui est pris en charge, assistant par assistant

| Assistant | Instructions | Protection de la mémoire | Rappel de fin de session | Vérification avant commit | À faire de votre côté |
|---|---|---|---|---|---|
| Claude Code | `CLAUDE.md` (importe `AGENTS.md` et l'index) | oui | oui (`block` ou `message`) | oui | accepter une fois la confiance du dossier ; le rappel s'affiche « stop hook problem », c'est voulu |
| GitHub Copilot CLI | `.github/copilot-instructions.md` → `AGENTS.md` | oui | oui (`block`) | oui | rien |
| Gemini CLI | `GEMINI.md` → `AGENTS.md` | oui | oui (`block` ou `message`) | oui | accepter les hooks du projet quand Gemini le demande (premier lancement, puis après une mise à jour d'ai-env) |
| Cursor | `.cursor/rules/ai-env.mdc` → `AGENTS.md` | oui | oui (`block`) | oui | rien (le dossier doit être de confiance, comme pour tout hook de projet) |
| Codex | `AGENTS.md` | oui | oui (`block`) | oui | approuver une fois les hooks du projet : commande `/hooks` dans Codex |

En mode `message`, seuls Claude Code et Gemini CLI peuvent afficher le rappel à vous seul : Copilot, Cursor et Codex n'en reçoivent pas.

Claude Code est essayé en vrai ; les hooks de Copilot CLI, Gemini CLI, Cursor et Codex suivent leur documentation officielle (novembre 2026) mais n'ont pas encore été essayés avec ces assistants.

### Rappel de fin de session

Les assistants ne proposent pas spontanément ce qu'ils apprennent (essai du 2026-11-23). ai-env installe donc, pour chaque assistant, un hook de fin de réponse : si la session a modifié des fichiers (hors fichiers gérés par ai-env) sans rien proposer à la mémoire, il le rappelle **une fois par session**, sans appel au modèle. Réglage `stop_reminder` dans `config.yaml` :

- `block` (défaut, choisi après l'essai) : l'assistant doit répondre au rappel avant de s'arrêter (un tour de plus, environ 0,001 $ avec Haiku) ; il propose ou dit que rien n'est à garder.
- `message` : un message pour vous seulement (Claude Code, Gemini CLI) ; à vous de demander « propose à la mémoire ce que tu as appris ».
- `off` : pas de rappel.

### Garde-fous

Les contrôles de `memory propose` (source, secrets, doublons, relecture) ne servent que si l'on passe par lui. Deux garde-fous empêchent de les contourner :

- **Protection de la mémoire** : un hook placé avant chaque outil refuse toute modification directe de `.ai/memory/` et `.ai/inbox/` (édition de fichier, patch, ou commande shell qui y écrit) et indique `ai-env memory propose`. La lecture reste libre. Réglage `protect_memory: true|false`.
- **Vérification avant commit (tous les assistants, par Git)** : un hook Git `pre-commit`, installé sur la machine, vérifie un commit qui touche `.ai/` : fichiers lisibles, champs obligatoires (id, titre, source), catégorie et statut valides, pas de secret, identifiants uniques. En cas de problème le commit est refusé avec la liste ; un index pas à jour est recalculé et ajouté au commit. `git commit --no-verify` passe outre. Un hook `pre-commit` déjà présent est gardé : ai-env indique la ligne à y ajouter. Réglage `check_commit: true|false`.

Les hooks ne bloquent jamais un assistant par erreur : si ai-env est absent ou en panne, l'outil ou le commit passe.

`sync` gère le travail à plusieurs : l'index en conflit est recalculé au lieu d'être fusionné, et une connaissance locale qui reprend un identifiant déjà créé ailleurs est renumérotée.

## Le catalogue des modules

Un module = un fichier dans `catalog/`. Tous les champs sauf les cinq premiers sont facultatifs et se combinent.

| Champ | Rôle |
|---|---|
| `id`, `name`, `description`, `type`, `question` | obligatoires ; `type` : binaire, mcp, plugin, skill, hook, reglage |
| `order`, `profiles` | ordre de passage ; profils où le module est proposé par défaut (vide = au choix) |
| `conflicts` | modules qui font le même travail : un seul des deux est installé |
| `detect`, `install` (`linux`, `mac`, `windows`), `install_help` | binaire : test de présence (PATH et `~/.local/bin`), puis commande d'installation |
| `configure`, `gitignore` | commandes lancées une fois par machine (une liste, ou une liste par assistant : `{"copilot": [...], "*": [...]}`) ; lignes ajoutées à .gitignore |
| `uninstall` | commandes qui annulent `configure` sur la machine, proposées par `module remove` ; liste ou liste par assistant, comme `configure` |
| `telemetry` (`info`, `disable`) | signalée à l'installation ; `disable` est proposé |
| `settings` | fusionné dans `.claude/settings.json` (si Claude Code est choisi) |
| `{ai_env}` | dans `install`, `configure` et `uninstall` : dossier d'ai-env (scripts fournis, comme `scripts/install-rtk.ps1`) |
| `mcp` (`name`, `scope` project ou local, `config`, `copilot_config`) | serveur MCP ; `{CLE}` est remplacé par une valeur demandée ; `copilot_config`, facultatif, remplace `config` quand Copilot CLI est le seul assistant choisi à lire `.mcp.json` |
| `ask` (`key`, `question`, `secret`) | valeurs à demander (adresse, jeton) |
| `plugin` (`name`, `marketplace`, `source`) | plugin Claude Code activé pour le projet |
| `instructions` | une ligne d'usage pour l'assistant, ajoutée au bloc ai-env d'`AGENTS.md` (« Outils installés par ai-env ») tant que le module est installé ; pour un serveur MCP, seulement si un assistant choisi le reçoit (Claude Code ; Copilot CLI pour la portée projet), avec leur nom quand d'autres assistants choisis ne l'ont pas |
| `global_scope`, `after`, `source` | avertissement si le module touche à tous les projets ; étape à faire ensuite ; page du module |

Les commandes des modules sont lancées sans entrée clavier : les questions des outils tiers (« Patch settings.json? », télémétrie) prennent leur réponse par défaut.

| Module | Profils par défaut | Ce que fait ai-env |
|---|---|---|
| permissions-base | tous | interdit `.env`, `secrets/`, `*.pem`, `*.key` ; autorise make, git status/diff/log, rtk |
| rtk | tous | installe (Windows : `scripts/install-rtk.ps1`, somme SHA-256 vérifiée ; `RTK_EDITION=oss` pour l'édition Apache-2.0), puis `rtk init -g` pour chaque assistant choisi (`--copilot`, `--gemini`, `--codex`, `--agent cursor` ; hook global, signalé) |
| CodeGraph | solo, team | installe, serveur MCP, permissions, `codegraph init`, propose de couper sa télémétrie |
| Serena | au choix | exclu si CodeGraph est choisi (et inversement) ; `uv tool install -p 3.13 serena-agent` (uv installé au besoin, Linux, macOS, Windows) ; serveur MCP `serena start-mcp-server --context claude-code --project-from-cwd --add-mode no-memories` (sa mémoire est désactivée au profit de celle d'ai-env ; contexte `copilot-cli` quand Copilot CLI est le seul assistant choisi, champ `copilot_config` du catalogue) ; `.serena/project.yml` créé s'il manque par `serena project create --language …` (python, csharp, angular d'après les fichiers du projet) ; `doctor` vérifie `.serena/project.yml` face aux projets Angular et .NET |
| Context7 | au choix | serveur MCP http |
| Jira Cloud | au choix | serveur officiel Atlassian, connexion ensuite avec `/mcp` |
| Jira d'entreprise | au choix | adresse et jeton demandés, serveur `mcp-atlassian` en portée locale |
| GitHub (gh) | team | vérifie gh et `gh auth status`, autorise les lectures de PR et tickets |

Profils : **minimal** = permissions + rtk ; **solo** = + CodeGraph ; **team** = + GitHub.

## Bilan : `ai-env doctor`

Modules présents et configurés sur cette machine, programme installé dans `~/.local/bin` mais absent du PATH, conflits, instructions et protection de chaque assistant, commande `ai-env` accessible, vérification avant commit installée sur cette machine, hooks par événement des fichiers lus par les assistants choisis, y compris ceux de `~/.copilot/hooks` (alerte si deux hooks PreToolUse visent le shell pour un même assistant : le hook rtk de Claude Code et celui de Copilot CLI ne s'additionnent pas), lignes chargées à chaque session par Claude Code (imports compris, alerte au-delà de 200), mémoire (fichiers illisibles, identifiants en double, propositions en attente depuis plus de 14 jours, secrets, fichiers cités disparus ou modifiés depuis, index pas à jour), secrets dans `.mcp.json` et `.claude/settings.json`, fichiers locaux non ignorés par git. Serveurs MCP hors du projet, lus sans rien modifier et cités par leur nom seulement : `~/.claude.json` (portées utilisateur et locale de Claude Code) et `~/.copilot/mcp-config.json` (ou `$COPILOT_HOME`) ; alerte pour un module incompatible avec ceux du projet (CodeGraph à côté de Serena) ou un Serena dont la mémoire est active, et, pour Copilot CLI, un serveur du même nom que dans `.mcp.json` alors que le dossier n'est pas dans `trustedFolders` de `~/.copilot/config.json` (Copilot CLI charge alors le sien), avec la commande de retrait (`claude mcp remove NOM -s user|local`, `copilot mcp remove NOM`). Contexte Serena de `.mcp.json` qui ne correspond pas aux assistants choisis.

## Reprise d'un projet préparé par flow-setup

`init` reprend le profil et les outils de `.workflow/environnement.json`, retire l'ancien bloc `flow-setup` de `CLAUDE.md` et propose d'importer `docs/architecture.md` (une connaissance d'architecture par section `##` remplie). `.workflow/` n'est pas touché.

## Limites connues (0.1)

- Réglages `.claude/` pour Claude Code seulement. Serveurs MCP de portée projet dans `.mcp.json`, lu par Claude Code et par Copilot CLI (après confiance accordée au dossier ; `"type": "stdio"` accepté par Copilot CLI 1.0.119) ; portée locale (secrets) : Claude Code seulement. Codex, Cursor et Gemini CLI reçoivent les instructions, la mémoire et la configuration des modules qui le prévoient (rtk).
- Pas de serveur MCP pour la mémoire : les assistants passent par la commande `ai-env` (choix du 2026-12-03, voir `docs/idees-ecartees.md`).
- Codex, Cursor et Gemini CLI : support actuel gardé, sans nouvelle fonction (gel du 2026-12-03) ; les nouveautés visent Claude Code et Copilot CLI.
- Testé sous Linux et sous Windows (lanceur `ai-env.cmd` : le `python` du PATH s'il est en 3.8 ou plus, sinon `py -3` ; ajout au PATH à faire soi-même). macOS probable.
- Copilot CLI lit aussi les hooks de `.claude/settings.json` et les exécute sous PowerShell sous Windows : les commandes d'ai-env finissent donc par `; exit 0`, valable dans les deux shells, et `.github/hooks/ai-env.json` a une variante `powershell`. Un hook `preToolUse` qui échoue refuserait l'outil.
- Les hooks apportés par les plugins ne sont pas comptés par `doctor`.
- Claude Code n'applique les permissions de `.claude/settings.json` qu'après avoir accepté une fois la confiance du dossier (session interactive) : avant, les commandes autorisées par ai-env sont redemandées.
- Gemini CLI a été remplacé par Antigravity CLI en juin 2026 (d'après sa documentation) : ai-env vise encore Gemini CLI.
