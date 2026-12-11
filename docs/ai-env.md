# ai-env – spécification

Version 0.1 du 2026-11-23, validée par l'utilisateur ; implémentée dans `ai-env/` (v0.1.0). Les écarts décidés pendant le développement sont notés « (choix 0.1) ».

## 1. But

Préparer un projet pour plusieurs assistants IA (Claude Code, Codex, Cursor, Copilot, Gemini…) et leur donner une **mémoire commune, courte et versionnée dans Git**, pour ne plus réexpliquer le projet à chaque session ni à chaque assistant.

ai-env remplace `flow-setup` dans ce dépôt : même script (Python 3, sans dépendance, aucun token), même catalogue d'outils, même tests. Il y ajoute la mémoire et le multi-agent.

Principes :

- **Économiser les tokens** : seul `.ai/memory/index.md` est lu à chaque session ; le reste est lu à la demande, un petit fichier à la fois.
- **Git est la source de vérité** : pas de serveur, pas de base vectorielle, pas de compte.
- **Aucun appel au modèle dans le script** : contrôles mécaniques seulement ; la vérification de fond est humaine.
- **Une supposition ne devient pas une vérité** : toute connaissance a une source.
- **Indépendant du fournisseur** : tout est en Markdown lisible par n'importe quel assistant ; MCP viendra en option.
- **Intégrer plutôt que recoder** : rtk, CodeGraph, Serena… restent des modules du catalogue.

## 2. Arborescence dans un projet

```text
mon-projet/
├── AGENTS.md                 instructions communes (bloc ai-env balisé)
├── CLAUDE.md                 contient @AGENTS.md (Claude Code ne lit pas AGENTS.md seul)
├── .ai/
│   ├── config.yaml           réglages du projet (versionné)
│   ├── memory/
│   │   ├── index.md          généré par ai-env, seul fichier lu à chaque session
│   │   ├── architecture/     organisation technique, composants, dépendances
│   │   ├── decisions/        choix techniques et leur raison
│   │   ├── operations/       procédures, commandes, configurations
│   │   └── experiences/      découvertes, bugs, solutions, erreurs à éviter
│   ├── inbox/
│   │   ├── proposed/         propositions en attente de relecture
│   │   └── rejected/         propositions refusées, avec la raison
│   ├── agents/               consignes propres à chaque assistant, <assistant>.md (versionné)
│   ├── integrations/         modules installés et leurs réglages sans secret (versionné)
│   └── local/                propre à la machine, ignoré par git (état, caches)
└── src/
```

Index et caches des outils (`.codegraph/`, index de recherche) restent locaux et se reconstruisent.

## 3. Format d'une connaissance

Un fait par fichier, court (une dizaine de lignes de corps). Nom : `<id>-<titre-court>.md`, par exemple `dec-003-zones-signees-dnssec.md`.

```markdown
---
id: dec-003
titre: Zones DNS signées avec DNSSEC
categorie: decisions
statut: actif
date: 2026-11-23
agent: claude-code
source: discussion du 2026-11-23 ; RFC 9364
fichiers: [named.conf, zones/]
remplace: dec-001
---
Toutes les zones publiques sont signées (KSK + ZSK, algorithme 13).
Raison : exigence de l'hébergeur ; dec-001 (pas de signature) est périmée.
```

| Champ | Obligatoire | Règle |
|---|---|---|
| `id` | oui | préfixe `arc`, `dec`, `ope`, `exp` + numéro ; attribué par ai-env |
| `titre` | oui | une ligne, c'est lui qui apparaît dans l'index |
| `categorie` | oui | `architecture`, `decisions`, `operations` ou `experiences` |
| `statut` | oui | `actif`, `perime` ou `archive` |
| `date`, `agent` | oui | remplis par ai-env |
| `source` | oui | d'où vient l'information : fichier, commande, document, discussion. Vide → refusé |
| `fichiers` | non | fichiers concernés ; s'ils changent beaucoup, `doctor` signale la connaissance à revoir |
| `remplace` | non | id d'une connaissance que celle-ci rend périmée |
| `raison_refus` | — | ajouté par `review` dans `rejected/` |

## 4. L'index

`.ai/memory/index.md` est **généré par le script** (jamais écrit par une IA) après chaque changement de la mémoire.

```markdown
# Mémoire du projet (généré par ai-env, ne pas modifier)
Lire une connaissance seulement si la tâche en a besoin : .ai/memory/<categorie>/<fichier>.
Chercher : ai-env memory search "<mots>". Proposer : ai-env memory propose.

## Décisions (3)
- dec-003 Zones DNS signées avec DNSSEC — decisions/dec-003-zones-signees-dnssec.md
## Expériences (12)
- exp-012 rndc reload échoue en silence si la zone a une erreur — experiences/exp-012-…
```

- Seules les connaissances `actif` y figurent.
- Budget : `index.max_lignes` dans `config.yaml` (150 par défaut, soit environ 3 000 tokens). Au-delà, chaque catégorie ne montre que ses entrées les plus récentes et le nombre total ; le reste se trouve par `memory search`.

## 5. Cycle d'une connaissance

```text
agent ── ai-env memory propose ──► contrôles (0 token) ──► inbox/proposed/ ──► ai-env memory review
                                        │                                         ├─ accepter → memory/ + index + commit
                                        │                                         └─ refuser  → inbox/rejected/ + raison
                                        └─ catégorie en validation « auto » → memory/ directement
```

1. **Proposer** : l'agent lance `ai-env memory propose`. Avant, il vérifie par `memory search` qu'elle n'existe ni dans la mémoire ni dans les refus. (choix 0.1) Déposer un fichier à la main n'est pas prévu : les contrôles ne seraient pas faits.
2. **Contrôles mécaniques**, sans token : champs obligatoires, source non vide, texte de 40 lignes au plus, titre en doublon, ressemblance avec un refus, secrets (motifs de jetons, mots de passe, clés). Un échec est expliqué et rien n'est écrit. (choix 0.1) Une forte ressemblance avec un refus bloque ; une ressemblance partielle laisse passer mais impose la relecture humaine, même en validation `auto`.
3. **Relecture** par l'humain avec `ai-env memory review` : chaque proposition est affichée, une touche pour accepter, accepter comme nouvelle version d'une connaissance publiée (quand l'assistant n'a pas indiqué `replaces`), refuser (raison demandée) ou passer.
4. **Validation automatique** par catégorie si `config.yaml` le permet : après les contrôles, la connaissance va directement dans `memory/`. Elle reste visible dans le diff Git.
5. **Maintenance** : `remplace` passe l'ancienne en `perime` (ou, si elle est encore en attente, la classe refusée « remplacée par … » quand la nouvelle est acceptée) ; `ai-env memory archive <id>` passe en `archive`. Rien n'est supprimé : Git garde l'historique.

Il n'y a pas d'étape `verified/` : elle aurait demandé un appel au modèle ou une deuxième relecture.

## 6. `.ai/config.yaml`

```yaml
# ai-env 0.1
projet: bind9
agents: [claude-code, codex]        # assistants à configurer
validation:
  architecture: humain
  decisions: humain
  operations: auto
  experiences: auto
index:
  max_lignes: 150
modules: [permissions-base, rtk, codegraph]
```

Pour rester sans dépendance, ai-env lit un **sous-ensemble de YAML** : clés simples, un niveau d'imbrication, listes entre crochets, commentaires `#`. Toute autre syntaxe est refusée avec un message clair.

## 7. Instructions des agents

- `AGENTS.md` reçoit un bloc balisé `<!-- ai-env:debut -->` … `<!-- ai-env:fin -->` ; le reste du fichier appartient à l'utilisateur. Contenu du bloc (une quinzaine de lignes) :
  - lire `.ai/memory/index.md` en début de tâche, puis seulement les fichiers utiles ;
  - ne pas présenter une supposition comme un fait ; proposer une connaissance avec sa source ;
  - commandes du projet : `ai-env run <nom>` pour chaque commande de la section `commands` de `config.yaml`, avec la consigne d'enregistrer (`ai-env run --add`) une commande utile qui manque ; cibles configurées d'un `Makefile` propre au projet s'il en a un ; recalculée par `--add`, `--remove` et `context generate` (2026-12-09, remplace la ligne du Makefile du 2026-12-03) ; secrets interdits, et pas de choix technique deviné ;
  - en fin de tâche, signaler en une ou deux lignes ce qui a ralenti ou mériterait d'être amélioré hors de la tâche, sans le faire : l'utilisateur décide. Pas dans la mémoire, qui garde des faits établis, et rien d'automatique : les causes récurrentes se liront plus tard dans les `experiences` étiquetées (2026-12-11) ;
  - si un fait ou une décision change : proposer la nouvelle version avec `--replaces <id>` (2026-12-03) ;
  - erreur signalée par l'utilisateur : cause cherchée avec preuves (information absente, ambiguë ou périmée ; consigne non appliquée ; résultat non vérifié), correction durable (connaissance ou `--replaces` ; sinon test ou contrôle plutôt qu'une consigne de plus), piège proposé en `experiences` avec l'étiquette `contexte`, `ambiguite`, `consigne` ou `execution`. `memory search --tag <cause>` montre ensuite quelle cause revient le plus (2026-12-03). L'IA ne détecte pas seule ses erreurs : le signal vient de l'utilisateur ou des contrôles (tests, hooks) ;
  - « Outils installés par ai-env » : une ligne d'usage par module installé qui en a une (champ `instructions` du catalogue : CodeGraph, Serena, Context7 ; rien pour rtk, dont le hook suffit). Pour un serveur MCP, la ligne n'apparaît que si un assistant choisi le reçoit (Claude Code ; Copilot CLI, qui lit aussi `.mcp.json`, pour la portée projet), et nomme ces assistants quand d'autres assistants choisis ne l'ont pas (2026-12-03).
- `CLAUDE.md` contient `@AGENTS.md` (ajouté s'il manque).
- `CLAUDE.md` importe aussi `.ai/memory/index.md` (chargé à chaque session) et `.ai/agents/claude-code.md`, qui contient les consignes de résumé (« Compact instructions »).
- (choix 0.1) `.ai/agents/<assistant>.md` : consignes propres à un assistant, en Markdown, cité seulement s'il a du contenu. Où chaque assistant lit ses instructions est connu d'ai-env : Codex lit `AGENTS.md` ; `ai-env context generate` écrit `.cursor/rules/ai-env.mdc`, `.github/copilot-instructions.md` et `GEMINI.md`, courts et renvoyant à `AGENTS.md`.

## 8. Commandes

| Commande | Effet | Reprend |
|---|---|---|
| `ai-env init` | questions puis création de `.ai/`, instructions, modules du profil | `flow-setup` |
| `ai-env doctor` | bilan : modules présents, conflits, hooks, taille des instructions, secrets, connaissances à revoir ; code 1 si alerte | `flow-setup check` |
| `ai-env status` | résumé court : modules, nombre de connaissances, propositions en attente | nouveau |
| `ai-env update` | régénère les blocs d'instructions et l'index après une mise à jour d'ai-env | nouveau |
| `ai-env module list` / `install <nom>` | catalogue et ajout d'un module | `flow-setup list` / `add` |
| `ai-env context generate` | régénère `AGENTS.md` (bloc), `index.md` et les fichiers propres aux agents | nouveau |
| `ai-env memory search "<mots>"` | cherche dans titres et contenus, refus compris (marqués) | nouveau |
| `ai-env memory propose` | propose une connaissance (options ou questions ; corps sur l'entrée standard) | nouveau |
| `ai-env memory import <fichier>` | une proposition par section d'un document existant (source `fichier#section`, date du titre, `--tags`), toujours en relecture humaine ; sections vides, trop longues ou déjà importées écartées | nouveau |
| `ai-env memory review` | relecture des propositions | nouveau |
| `ai-env memory archive <id>` | archive une connaissance | nouveau |
| `ai-env sync` | commit des changements de `.ai/memory` et `.ai/inbox`, puis `git pull --rebase --autostash` ; index en conflit recalculé, identifiant créé en double sur deux machines renuméroté ; pousse seulement après confirmation ou avec `--pousser` | nouveau |

Options communes conservées : `--essai`, `--oui`, `--dossier`, `--catalogue` ; pour `init` : `--profil`, `--agents` (liste, numéros du menu ou `tous`). Sans `--agents`, menu numéroté avec « tous » ; défaut : assistants déjà configurés, sinon installés, sinon Claude Code. Un assistant retiré de la liste perd les fichiers et entrées posés par ai-env, jamais le contenu de l'utilisateur.

## 9. Passage depuis flow-setup

| flow-setup | ai-env |
|---|---|
| `gestionnaire/flow-setup` | `ai-env/ai-env` (le dossier `gestionnaire/` est renommé) |
| `.workflow/environnement.json` | liste des modules dans `config.yaml`, réglages sans secret dans `.ai/integrations/` (versionné), « configuré sur cette machine » dans `.ai/local/etat.json` ; `.workflow/` n'est pas touché |
| `docs/architecture.md` | `.ai/memory/architecture/` ; si `docs/architecture.md` existe, `init` propose de l'importer (une connaissance par section `##` remplie) et le garde |
| bloc dans `CLAUDE.md` | bloc dans `AGENTS.md` ; l'ancien bloc `flow-setup` est retiré de `CLAUDE.md`, qui importe `@AGENTS.md` |

Corrections de la simulation reprises : détection des programmes dans `~/.local/bin` avec un avertissement sur le PATH, `make test` rempli quand pytest, `npm test`, `go test` ou `cargo test` est reconnu, télémétrie des modules signalée (et sa désactivation proposée), commandes des modules lancées sans entrée clavier pour que les questions des outils tiers prennent leur réponse par défaut.

## 9 bis. Renforcements (2026-11-25)

- Doublon probable : même texte sous un autre titre, ou mêmes fichiers cités et titre proche → relecture humaine obligatoire.
- `memory review --categorie` et « tout accepter » pour une catégorie.
- `memory review --a-revoir` : connaissances dont un fichier cité a changé ; confirmer (champ `verifie`), mettre à jour, archiver.
- Rappel pour tous les assistants : `status`, `sync` et `doctor` signalent 5 commits hors `.ai/` sans nouvelle connaissance.
- Clé `secrets` de `config.yaml` : motifs propres au projet.
- `module remove` : retire réglages, serveur MCP, plugin et configuration de la machine (champ `retirer` du catalogue).

## 9 ter. Garde-fous (2026-11-25)

- `proteger_memoire` (défaut true) : hook `PreToolUse` de Claude Code qui refuse les écritures directes dans `.ai/memory` et `.ai/inbox`.
- `verifier_commit` (défaut true) : hook Git `pre-commit` qui vérifie la mémoire pour tous les assistants ; index recalculé, commit refusé en cas de fichier illisible, champ vide, secret ou identifiant en double.
- Écartés après examen : skill « mémoire » (doublon d'AGENTS.md), commande `/memoire` (inutile en mode bloquer), hook SessionStart (index déjà importé), PostToolUse « fichier cité » et UserPromptSubmit de prévention (tokens sans gain prouvé).

## 9 quater. Hooks des autres assistants (2026-11-26)

Protection et rappel pour Copilot CLI (`.github/hooks/ai-env.json` : `preToolUse`, `agentStop`), Gemini CLI (`.gemini/settings.json` : `BeforeTool`, `AfterAgent`), Cursor (`.cursor/hooks.json` : `preToolUse`, `stop`) et Codex (`.codex/hooks.json` : `PreToolUse`, `Stop`), d'après leur documentation officielle. `ai-env hook pretool|stop --format <assistant>` lit l'entrée et répond dans le format de chacun. Pour les assistants dont on ne lit pas le transcript, l'activité de la session vient de `git status`. Une commande de repli garantit qu'un ai-env absent ne bloque jamais l'assistant, sous sh comme sous PowerShell (Copilot CLI sous Windows ; il lit aussi `.claude/settings.json`). Non essayés en vrai dans les assistants ; commandes vérifiées sous PowerShell 5.1 et 7.

## 9 quinquies. Noms anglais et étiquettes (2026-11-26)

Par cohérence, tous les noms techniques passent en anglais : options (`--dir`, `--yes`, `--dry-run`, `--category`, `--title`, `--text`, `--files`, `--replaces`, `--accept`, `--reject`, `--reason`, `--stale`, `--push`…), clés de `config.yaml` (`project`, `profile`, `stop_reminder: block|message|off`, `protect_memory`, `check_commit`, `index.max_lines`, `validation: human|auto`), champs des connaissances (`title`, `category`, `status: active|superseded|archived`, `verified`, `files`, `tags`, `replaces`, `rejection_reason`), champs du catalogue (`name`, `order`, `profiles`, `detect`, `install`, `configure`, `uninstall`, `settings`, `ask`…), profil `team`, dossiers `catalog/` et `templates/`. Les sections ci-dessus gardent les anciens noms : elles décrivent l'historique. Les anciens noms sont encore lus ; `context generate` convertit un projet. Les messages et la documentation restent en français.

Étiquettes : champ `tags:` facultatif, `memory propose --tags a,b`, `memory search --tag a` ; minuscules, sans espace ; affichées dans l'index.

## 9 sexies. Décisions qui changent, consignes des modules, protection (2026-12-03)

- **Remplacer une décision** : `memory propose --replaces` vise une connaissance publiée ou une proposition en attente. Dans le second cas, `review` ne montre que la plus récente ; l'accepter écarte les précédentes (`inbox/rejected/`, raison « remplacée par … », en suivant la chaîne) ; la refuser fait revenir la précédente. Une telle proposition est toujours relue, même en validation `auto`. La nouvelle version peut garder le titre de l'ancienne ; une version écartée ne bloque pas un titre proche (avertissement seulement).
- **Remplacement non déclaré** : dans `review`, « Accepter comme nouvelle version d'une connaissance publiée » liste les 5 plus proches de la même catégorie (titre, texte, fichiers cités) ; numéro ou identifiant. Sans terminal : `review --accept ID --replaces ANCIEN`.
- **Consignes des modules** dans `AGENTS.md` (section 7).
- **Serena** (d'après sa documentation de décembre 2026) : installation `uv tool install -p 3.13 serena-agent` (l'ancien lancement `uvx --from git+…` se resynchronisait à chaque commit de Serena), `uv` installé par son installeur officiel s'il manque, sous Linux, macOS et Windows. Lancement `serena start-mcp-server --context claude-code --project-from-cwd --add-mode no-memories` : le mode `no-memories` retire les outils de mémoire et d'onboarding de Serena, pour qu'une seule mémoire existe (celle d'ai-env), sans toucher à la configuration globale de Serena. Le contexte `claude-code` sert aussi à Copilot CLI quand les deux assistants sont choisis, car ils lisent le même `.mcp.json` qui ne porte qu'un contexte ; Copilot CLI seul reçoit `copilot-cli` (voir 9 septies). `doctor` compare `language_servers:` (anciennement `languages:`) de `.serena/project.yml` aux projets trouvés (`angular.json`, `.sln`/`.csproj`, jusqu'à deux dossiers de profondeur) : Angular n'est pas détecté par Serena et ne doit pas être accompagné de `typescript` ni `html` ; le serveur Angular a besoin de `npm install` ; C# sous Windows a besoin de PowerShell 7.
- **Copilot CLI et les serveurs MCP** : d'après sa documentation, Copilot CLI lit `.mcp.json` et `.github/mcp.json` du dépôt (le premier l'emporte), après confiance accordée au dossier au premier lancement. Le schéma de Copilot CLI 1.0.119 accepte `"type": "stdio"` (« local » en est l'ancien alias) : le `.mcp.json` d'ai-env sert donc tel quel à Claude Code et à Copilot CLI. Un serveur de portée locale (secrets) reste pour Claude Code ; pour Copilot CLI, `copilot mcp add` l'ajoute à la configuration utilisateur. Serena : `--context claude-code --project-from-cwd`, d'après sa documentation de décembre 2026 (`ide-assistant` et `--project .` n'y figurent plus).
- **Protection de la mémoire** : commandes PowerShell et cmd (Copilot CLI sous Windows), chemins avec antislash, outils de lecture (`grep copy .ai/memory/…` n'est plus pris pour une écriture), guillemets, tubes (`gci .ai\memory | ri`, `… | xargs rm`), alias en `.exe`.

## 9 septies. Retours du premier essai réel (2026-12-03)

- **Contexte Serena** : quand Copilot CLI est le seul assistant choisi qui lit `.mcp.json`, Serena est lancé avec `--context copilot-cli` (recommandé par sa documentation) ; sinon `claude-code`. Champ `copilot_config` du serveur MCP dans le catalogue. `init` et `module install` réécrivent `.mcp.json` quand la liste des assistants change ; `doctor` signale un contexte qui ne correspond plus.
- **Serveurs MCP hors du projet** : `doctor` lit, sans rien modifier, `~/.claude.json` (clé `mcpServers` : portée utilisateur ; `projects` → chemin du projet → `mcpServers` : portée locale) si Claude Code est choisi, et `~/.copilot/mcp-config.json` (ou `$COPILOT_HOME`) si Copilot CLI est choisi. Un serveur est rattaché à un module par son nom, ou par le nom du module dans sa commande ou ses arguments. Alertes : module incompatible avec ceux du projet (CodeGraph déclaré pour l'utilisateur à côté du Serena du projet ; le module choisi par le projet n'est pas lui-même signalé) ; Serena sans `--add-mode no-memories`, sauf quand `.mcp.json` déclare le même nom et l'emporte. D'après la documentation de Claude Code, l'ordre est local, puis projet, puis utilisateur (ai-env approuve les serveurs de `.mcp.json`). Copilot CLI fait passer le projet avant l'utilisateur, mais ne charge `.mcp.json` qu'une fois le dossier accepté ; seul « Yes, and remember this folder » est enregistré (`trustedFolders` de `~/.copilot/config.json`, le dossier ou un parent ; Copilot CLI ouvre ce fichier par des lignes de commentaire `//`, ignorées à la lecture ; chemins comparés après `realpath`, qui ramène les noms courts Windows et les jonctions à leur forme longue). Hors de cette liste, `doctor` considère que le serveur utilisateur de Copilot CLI est chargé : mémoire de Serena active signalée, et serveur du même nom que dans `.mcp.json` signalé comme risque (constaté dans l'essai bind9 : Serena utilisateur chargée, « No active project »). Seuls les noms sont affichés, jamais la configuration (secrets possibles). Non vérifié : l'emplacement de `~/.claude.json` sous Windows et avec `CLAUDE_CONFIG_DIR` (ai-env essaie `$CLAUDE_CONFIG_DIR/.claude.json`, puis `~/.claude.json`).
- **Remplacements en chaîne** : avec `--replaces`, toutes les versions de la chaîne (C remplace B, qui remplace A, publiée ou en attente) peuvent porter le même titre ; hors de la chaîne, le titre reste un doublon.
- **Commandes du projet** dans `AGENTS.md` : seulement les cibles configurées du `Makefile` (section 7). Remplacé le 2026-12-09 par `ai-env run` (section 9 decies).
- **Serena, deuxième essai** (documentation de Serena et de uv, décembre 2026) : la clé de `.serena/project.yml` est `language_servers:` depuis Serena 1.7 (`languages:`, migrée automatiquement par Serena, est encore lue si elle est seule). Serena cherche `@angular/core` dans `node_modules` à la racine du projet, ou dans un dossier au-dessus (monorepo) : un `frontend/node_modules` ne suffit pas, `doctor` le dit et propose un `package.json` racine avec les workspaces npm quand il n'y en a pas. Sous Windows, l'installation lance `uv tool install` avec `UV_SYSTEM_CERTS=true` (nom actuel, uv 0.11 et après) et `UV_NATIVE_TLS=true` (nom ancien, déprécié) : uv utilise le magasin de certificats de Windows, nécessaire derrière un proxy qui inspecte le TLS. Les variables plutôt que l'option `--native-tls`, dépréciée (avertissement dans uv 0.13), ou `--system-certs`, inconnue d'un uv antérieur à 0.11.

## 9 octies. CI et projet Serena (2026-12-03)

- **CI** : `.github/workflows/tests.yml` lance les trois suites sous Linux et sous Windows (Git Bash, `python3.exe` copié de `python.exe`) à chaque push et pull request. Les vérifications marquées « Unix » (pseudo-terminal) restent ignorées sous Windows.
- **`.serena/project.yml`** : à l'installation de Serena, s'il n'existe pas, `serena project create --language …` le crée avec les langages trouvés (`python` : `pyproject.toml`, `setup.py`, `requirements.txt` ou `*.py` ; `csharp` : `.sln`, `.slnx`, `.csproj` ; `angular` : `angular.json`, jusqu'à deux dossiers de profondeur). Jamais écrit à la main : la documentation de Serena ne dit pas qu'un fichier partiel est complété, et la commande refuse d'écraser un fichier existant. Rien n'est fait si aucun langage n'est reconnu (Serena les détecte alors lui-même) ou si la commande `serena` est introuvable (la commande est affichée).
- **Trouvé par la CI sous Windows** : les fichiers écrits par ai-env passaient en CRLF sous Windows (et en LF sous Linux), donc des fichiers différents selon la machine qui les écrit. Ils sont maintenant en LF partout ; un fichier existant en CRLF (édité sous Windows) le reste, pour ne pas changer toutes ses lignes. Un fichier qui n'est pas en UTF-8 donne une erreur claire au lieu d'une trace Python (et il est ignoré là où un fichier illisible l'était déjà : hooks, transcript, `package.json`) ; le BOM ajouté par le Bloc-notes est ignoré. Les clés de projet de `~/.claude.json` sont comparées après normalisation (`realpath`, casse), comme `trustedFolders` de Copilot CLI. Côté tests : `PYTHONUTF8=1` pour leurs extraits Python, lanceurs `ai-env` (sh et cmd) au lieu de `ln -s`, qui copie le fichier sous Git Bash, et relectures sans pseudo-terminal sous Windows.

## 9 nonies. Hooks comptés par assistant (2026-12-04)

`doctor` additionnait les hooks shell de tous les assistants : avec rtk pour Claude Code (`~/.claude/settings.json`) et pour Copilot CLI (`~/.copilot/hooks`), il signalait à tort deux hooks sur Bash. Chaque fichier de hooks est maintenant rattaché aux assistants qui le lisent (`.claude/settings.json` du projet : Claude Code et Copilot CLI ; `settings.local.json` et `~/.claude/settings.json` : Claude Code ; `~/.copilot/hooks` et `.github/hooks` : Copilot CLI), et l'alerte nomme l'assistant qui en lit plusieurs. Événements reconnus : `PreToolUse`/`preToolUse`, `BeforeTool` (Gemini CLI) ; outil : `Bash`, `*` ou un nom contenant « shell ». Seuls les fichiers lus par les assistants choisis sont listés : avec Copilot CLI seul, `~/.claude/settings.json` (rtk de Claude Code) n'apparaît plus ; le `.claude/settings.json` du projet reste, car Copilot CLI le lit.

## 9 decies. `ai-env run` remplace le Makefile (2026-12-09)

- **Problème** : `make` n'est pas installé sous Windows, et le Makefile généré supposait un shell Unix (`$(PYTHON)`, `@echo … && exit 1`).
- **Choix** : ai-env, déjà multiplateforme, lance lui-même les commandes. Elles sont dans `.ai/config.yaml` (section `commands`, une commande ou une liste) et, pour une machine, dans `.ai/local/commands.yaml`. Plus de fichier à la racine du projet.
- **Mise à jour** : par les assistants, sur consigne d'`AGENTS.md` (`ai-env run --add` pour ajouter, ou corriger sous le même nom ; `--remove` pour retirer une commande qui ne marche plus ; signalé à l'utilisateur), et par l'utilisateur. Pas d'enregistrement automatique des commandes les plus lancées : il ferait entrer des commandes ponctuelles ou propres à une machine.
- **Python** : `python` en tête de commande désigne le Python du `.venv` s'il existe, sinon celui d'ai-env (`python` n'existe pas toujours sous Windows, `python3` non plus).
- **Reprise** : le Makefile posé par ai-env (reconnu à `.PHONY: test lint build coverage` et à son contenu) est converti, une ligne de recette par commande, puis supprimé. Tout autre Makefile est gardé.
- **Permissions** : `ai-env run` seul (la liste) est autorisé par ai-env. Le module `permissions-base` autorise `ai-env run *` à la place de `make *`, et demande l'accord pour `ai-env run --add*` et `--remove*` (règles `ask`, prioritaires sur `allow` dans Claude Code) : sans elles, `--add` puis `run` lancerait n'importe quelle commande sans accord. Dans un projet qui a le module, `context generate` (donc `update`) remplace `Bash(make *)` par ces permissions `ai-env run` une fois le Makefile supprimé ; il le garde si le projet a son propre Makefile.

## 9 undecies. Commandes unix et shell de la machine (2026-12-10)

- **Problème** : sous Windows, certaines commandes doivent tourner dans une distribution WSL (Docker, scripts bash), d'autres sous Windows (`.venv`, `npm`). Écrire `wsl -d <distribution> --` dans `config.yaml` rend ces commandes fausses sous Linux, en CI et chez un collègue, et met le nom de la distribution dans le dépôt.
- **Choix** : une marque par commande partagée, `unix_commands: [rpm, images]` dans `config.yaml` (posée par `ai-env run --add … --unix`), et un réglage par machine, `shell` dans `.ai/local/config.yaml` (ignoré par Git), posé par `ai-env run --shell bash|wsl|wsl:<distribution>|none`. Une commande marquée part par bash hors Windows, et sous Windows par le shell réglé (refus clair sans réglage) ; une commande non marquée part toujours par le shell du système. Liste à part plutôt qu'un préfixe dans la valeur : le lecteur YAML n'a qu'un niveau d'imbrication, et la valeur reste la commande telle quelle. `unix` plutôt que `linux` : macOS aussi. `--add` sans `--unix` garde la marque (un assistant qui corrige la commande ne la perd pas) ; `--remove` l'enlève. Pas de `--unix` avec `--local` : une commande propre à la machine peut écrire `wsl -d …` elle-même.
- **Première version (même jour)** : `--shell` s'appliquait à toutes les commandes. Remplacé dès le premier projet réel, qui mélangeait des commandes Windows et WSL : tout lancer dans WSL revient à marquer toutes les commandes.
- **Écartés** : un bloc YAML multi-ligne ou `file:` (un script lancé par `bash script.sh` ou `python script.py` fait la même chose) et `--python` (une commande qui commence par `python` prend déjà le Python du projet).
- **Lancement** : sans `cmd.exe`. `bash` : `bash -c` (Git Bash trouvé à côté de `git.exe`, jamais le `bash.exe` de System32 qui lance WSL), chemin du Python en `/`. WSL : `wsl -d <distribution> --cd <projet> --exec bash -lc "<commande>"` ; `--exec` transmet les arguments à bash sans les faire relire par le shell par défaut de la distribution, `-l` charge le profil (PATH). `python` en tête y devient `.venv/bin/python` s'il existe (venv créé dans WSL), sinon `python3`, jamais le `python.exe` de Windows. Les arguments après `--` sont alors cités à la façon POSIX.
- **À vérifier sur un vrai Windows** : les tests simulent `wsl` ; le passage des guillemets par `wsl.exe`, `--cd` avec un chemin Windows et le refus sans réglage restent à confirmer sur `docker-infomil`.

## 9 duodecies. Shell WSL sans connexion et `--keep-going` (2026-12-10)

- **Problème 1** : `bash -lc` dans WSL charge le profil de connexion, qui peut afficher une bannière (une vingtaine de lignes sur `docker-infomil`) avant chaque commande. Or `docker`, `ssh` ou `sed` sont trouvés sans `-l`.
- **Choix 1** : réglage par machine `shell_login: false` dans `.ai/local/config.yaml`, posé par `ai-env run --shell --no-login` (ou `--shell wsl:<distribution> --no-login`) ; `--login` le retire. WSL part alors par `bash -c`. Le défaut reste `-lc` (PATH du profil). `--shell none` retire aussi ce réglage. Refusé avec un nom de commande, `--add`, `--remove` ou `--keep-going`.
- **Problème 2** : dans une liste, le premier échec arrête tout, et on ne voit pas les autres résultats (tests Python en échec, tests du frontend jamais lancés).
- **Choix 2** : `ai-env run <nom> --keep-going` (`-k`) lance toutes les étapes, affiche un bilan ✓/✗ par étape et rend le code de la première qui a échoué. Sans `-k`, le comportement ne change, mais les étapes non lancées sont signalées. Pas de bilan pour une commande à une seule étape ni avec `--dry-run`.

## 10. Plus tard (hors 0.1)

- Hook de début de session (Claude Code d'abord). Le hook de fin de session est fait (0.1, après l'essai) : `ai-env hook stop`, réglage `rappel_memoire` (bloquer par défaut, message, non).
- Recherche avancée ; contrôle des contradictions non déclarées (aujourd'hui : relecture humaine, avec les connaissances proches proposées).
- Codex, Cursor et Gemini CLI : gelés le 2026-12-03 (support existant gardé, rien de nouveau, dont les serveurs MCP) ; Copilot CLI lit déjà `.mcp.json`. Écartés : serveur MCP de la mémoire (voir `docs/idees-ecartees.md`). Pour Copilot CLI, pré-approuver les outils MCP (aujourd'hui : accord demandé à la première utilisation de chaque outil ; ses autorisations enregistrées sont dans la configuration utilisateur).
- Windows et macOS testés ; installation par paquet.

## 11. Étapes

1. Renommer `gestionnaire/` en `ai-env/`, commandes `init`, `doctor`, `module` ; tests adaptés.
2. Arborescence `.ai/`, `config.yaml`, bloc `AGENTS.md`.
3. `memory propose`, `review`, `search`, `archive` et l'index généré ; tests.
4. `status`, `context generate`, `sync`, `update`.
5. Simulation d'un utilisateur, puis essai sur BIND9 avec deux assistants.
