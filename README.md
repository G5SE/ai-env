# AI-ENV

**ai-env** prépare un projet pour plusieurs assistants IA (Claude Code, Codex, Cursor, Copilot CLI, Gemini CLI) et leur donne une **mémoire commune, courte et versionnée dans Git** (`.ai/`). Il installe aussi des outils éprouvés (rtk, CodeGraph, Context7, Jira…) sans les recoder.

Script Python 3 sans dépendance : ai-env lui-même **ne consomme aucun token**.

État : **version 0.1.0, en test**. Essayée sur un projet de démonstration avec Claude Code, pas encore sur un vrai projet (voir [Limites](#limites)).

## À quoi ça sert

| Problème | Ce que fait ai-env |
|---|---|
| Chaque assistant a son fichier d'instructions | Un seul `AGENTS.md`, vers lequel les autres fichiers renvoient |
| L'assistant oublie d'une session à l'autre | Une mémoire dans le dépôt : un fait court par fichier, avec sa source |
| Une décision prise à l'oral n'est pas dans le code | Elle est écrite dans la mémoire, que les assistants lisent en début de tâche |
| La mémoire se remplit de n'importe quoi | Contrôles automatiques (source, secrets, doublons) et relecture humaine |
| Installer et régler les mêmes outils à chaque projet | Un catalogue de modules, installés à la demande |

## Démarrage

Il faut Python 3 et Git. Testé sous Linux et sous Windows (voir plus bas).

```bash
git clone https://github.com/G5SE/ai-env.git ~/ai-env     # une seule fois

cd mon-projet                                             # votre projet, un dépôt Git
python3 ~/ai-env/ai-env/ai-env init --dry-run             # voir ce qui serait fait, sans rien modifier
python3 ~/ai-env/ai-env/ai-env init                       # répondre aux questions : profil, assistants, modules
ai-env doctor                                             # vérifier l'installation
```

`init` propose de créer la commande `ai-env` (un lien dans `~/.local/bin`, qui doit être dans le PATH). Les assistants en ont besoin pour chercher et proposer des connaissances.

**Sous Windows** (PowerShell, Git for Windows) : lancer `python …\ai-env\ai-env\ai-env init`, puis ajouter le dossier `ai-env\ai-env` au PATH de l'utilisateur ; `init` affiche la commande à copier. Le lanceur `ai-env.cmd` de ce dossier rend la commande `ai-env` disponible dans PowerShell, `cmd` et les hooks des assistants. Rouvrir ensuite le terminal et l'assistant.

> **Avant d'installer :** certains modules installent un programme sur la machine. rtk, proposé dans tous les profils, ajoute un hook **global**, qui concerne tous vos projets. Lisez la sortie de `--dry-run`.

`init` peut être relancé. Vos fichiers existants sont gardés : ai-env ajoute seulement ses blocs, entre `<!-- ai-env:debut -->` et `<!-- ai-env:fin -->`, et ses propres entrées dans les fichiers de réglages.

## Arborescence après l'installation

Exemple avec les cinq assistants (vous n'avez que les fichiers de ceux que vous choisissez).

```text
mon-projet/
├── AGENTS.md                       instructions communes à tous les assistants
├── CLAUDE.md                       Claude Code : importe AGENTS.md, l'index et ses consignes
├── GEMINI.md                       Gemini CLI : renvoie à AGENTS.md
├── .gitignore                      complété : .ai/local/, réglages propres à la machine
│
├── .ai/                            le cœur d'ai-env
│   ├── config.yaml                 réglages du projet et commandes (ai-env run)
│   ├── memory/                     les connaissances validées
│   │   ├── index.md                généré : une ligne par connaissance
│   │   ├── architecture/           comment le projet est construit
│   │   ├── decisions/              les choix à respecter
│   │   ├── operations/             comment faire : lancer, tester, déployer
│   │   └── experiences/            pièges rencontrés et solutions
│   ├── inbox/
│   │   ├── proposed/               propositions en attente de relecture
│   │   └── rejected/               refus, avec leur raison
│   ├── agents/                     consignes propres à chaque assistant (<assistant>.md)
│   ├── integrations/               modules installés, sans secret
│   └── local/                      propre à la machine, ignoré par Git
│
├── .claude/settings.json           Claude Code : permissions et hooks
├── .codex/hooks.json               Codex : hooks
├── .cursor/hooks.json              Cursor : hooks
├── .cursor/rules/ai-env.mdc        Cursor : renvoie à AGENTS.md
├── .gemini/settings.json           Gemini CLI : hooks
├── .github/copilot-instructions.md Copilot : renvoie à AGENTS.md
└── .github/hooks/ai-env.json       Copilot CLI : hooks
```

ai-env installe aussi un hook Git `pre-commit` dans `.git/hooks/` et, selon les modules, un fichier `.mcp.json`.

**À committer :** tout sauf ce que `.gitignore` écarte. Les autres personnes du projet récupèrent ainsi la même mémoire. Le hook Git et les programmes sont propres à chaque machine : chacun lance `ai-env init`.

## La mémoire au quotidien

1. En début de tâche, l'assistant lit `.ai/memory/index.md`, puis seulement les fichiers utiles.
2. Quand il apprend un fait durable, il le propose avec `ai-env memory propose`. Un hook de fin de session le lui rappelle s'il a modifié des fichiers sans rien proposer.
3. Après les contrôles, la proposition est :
   - **publiée directement** pour `operations` et `experiences` ;
   - **mise en attente** pour `architecture` et `decisions`, jusqu'à votre relecture.
4. Vous relisez avec `ai-env memory review`, puis vous partagez avec `ai-env sync`.

**Quand une décision change**, l'assistant propose la nouvelle version avec `--replaces <id>` : à l'acceptation, l'ancienne devient « périmée » (si elle était publiée) ou est écartée (si elle attendait encore votre relecture ; `review` ne vous montre alors que la plus récente). Une version plus récente peut reprendre le titre d'une version plus ancienne de la même chaîne. S'il a oublié `--replaces`, choisissez dans `review` « Accepter comme nouvelle version d'une connaissance publiée » : ai-env propose les connaissances les plus proches.

**Quand vous lui signalez une erreur**, l'assistant en cherche la cause (information absente, ambiguë ou périmée ; consigne non appliquée ; résultat non vérifié), propose une correction durable et garde le piège dans `experiences` avec l'étiquette de la cause : `ai-env memory search --tag consigne` montre par exemple les consignes qu'il n'a pas suivies. Il ne détecte pas seul ses erreurs : le signal vient de vous ou des contrôles (tests, hooks).

Vous pouvez aussi ajouter une connaissance vous-même :

```bash
ai-env memory propose --category decisions \
  --title "TTL des zones de test" \
  --source "réunion du 2026-11-23" \
  --text "Les zones de test et de recette ont un TTL de 300 secondes."

ai-env memory review          # accepter, accepter comme nouvelle version, refuser (avec la raison) ou passer
ai-env memory search "TTL"    # retrouver
```

Le résultat est un petit fichier lisible, par exemple `.ai/memory/decisions/dec-001-ttl-des-zones-de-test.md`. Ne modifiez pas ces dossiers à la main : passez par `ai-env`.

## Commandes principales

| Commande | Effet |
|---|---|
| `ai-env init` | prépare le projet |
| `ai-env doctor` | bilan complet ; code 1 s'il y a une alerte |
| `ai-env status` | résumé : assistants, modules, mémoire, propositions en attente |
| `ai-env run <nom>` | lance une commande du projet (`test`, `lint`…), sous Linux comme sous Windows ; sans nom, la liste ; `--add <nom> "<commande>"` pour en enregistrer une |
| `ai-env memory propose` | propose une connaissance |
| `ai-env memory review` | relecture humaine ; `--accept ID --replaces ANCIEN` sans terminal ; `--stale` pour celles dont un fichier cité a changé |
| `ai-env memory search "<mots>"` | cherche dans la mémoire, les propositions et les refus |
| `ai-env memory archive <id>` | archive une connaissance |
| `ai-env sync` | committe la mémoire, récupère ; envoie avec `--push` |
| `ai-env module list` / `install` / `remove` | gère les modules |
| `ai-env update` | met à jour ai-env, puis les fichiers générés |

## Modules et profils

| Profil | Modules proposés par défaut |
|---|---|
| `minimal` | permissions de base, rtk |
| `solo` | minimal + CodeGraph |
| `team` | solo + GitHub (gh) |

Au choix : Context7, Serena (incompatible avec CodeGraph), Jira Cloud, Jira d'entreprise. Les secrets (jeton Jira) ne sont pas écrits dans le projet.

**Serena** est installé comme le recommande sa documentation (`uv tool install -p 3.13 serena-agent`, avec `uv` installé au besoin, Windows compris ; sous Windows, uv utilise le magasin de certificats du système, ce qui fonctionne derrière un proxy d'entreprise) et lancé avec sa propre mémoire désactivée (`--add-mode no-memories`) : la mémoire du projet reste celle d'ai-env. Ses langages se déclarent dans `.serena/project.yml` : s'il n'existe pas, l'installation le crée avec `serena project create --language …` d'après les fichiers du projet (Python, C#, Angular sans `typescript` ni `html`). Angular n'est pas détecté par Serena lui-même : `ai-env doctor` signale un projet Angular ou .NET absent de `language_servers:` (l'ancienne clé `languages:` est encore lue), `typescript`/`html` à retirer à côté d'`angular`, `@angular/core` absent de `node_modules` à la racine du projet (là où Serena le cherche), et PowerShell 7 manquant pour C# sous Windows. Une configuration plus ancienne (lancement par `uvx`) est signalée par `doctor` et mise à jour par `ai-env module install serena`. Avec Copilot CLI comme seul assistant, Serena est lancé dans le contexte `copilot-cli` ; avec Claude Code, dans `claude-code`.

`ai-env doctor` regarde aussi les serveurs MCP déclarés hors du projet (`~/.claude.json`, `~/.copilot/mcp-config.json`), sans les modifier : il signale un module incompatible encore déclaré (CodeGraph à côté de Serena) ou un Serena dont la mémoire est active, avec la commande qui le retire. Copilot CLI ne lit `.mcp.json` qu'une fois le dossier accepté : tant qu'il ne l'est pas durablement (« Yes, and remember this folder » au lancement), un serveur utilisateur du même nom est chargé à la place, et `doctor` le signale.

## Limites

- Claude Code a été essayé en vrai. Les hooks de Codex, Cursor, Copilot CLI et Gemini CLI suivent leur documentation (novembre 2026) mais **n'ont pas été essayés**.
- Les nouvelles fonctions visent **Claude Code et Copilot CLI**. Codex, Cursor et Gemini CLI gardent leur support actuel (instructions, mémoire, hooks, rtk), sans ajout.
- Les serveurs MCP des modules (CodeGraph, Serena, Context7) sont écrits dans `.mcp.json`, que lisent **Claude Code et Copilot CLI** (Copilot CLI après avoir accepté le dossier au premier lancement ; il demande ensuite l'accord pour chaque outil). Codex, Cursor et Gemini CLI ne les reçoivent pas : la ligne d'usage du module dans `AGENTS.md` nomme alors les assistants qui l'ont. Un serveur avec des secrets (Jira d'entreprise) reste pour Claude Code seulement. Les réglages `.claude/` ne concernent que Claude Code.
- La protection de la mémoire analyse le texte des commandes shell : elle ne voit pas tout (par exemple `bash -c "ls .ai/memory | xargs rm"`). Le hook Git `pre-commit` vérifie encore la mémoire avant chaque commit, et le diff Git montre toute modification.
- Les tests tournent sous Linux et sous Windows à chaque push (GitHub Actions). macOS probable. Windows : init, hooks Copilot CLI (PowerShell 5.1 et 7) et hook Git `pre-commit` (Git for Windows) vérifiés ; Copilot CLI n'a pas été lancé en vrai.
- D'après sa documentation, Gemini CLI a été remplacé par Antigravity CLI en juin 2026 : ai-env vise encore Gemini CLI.

Un problème, un retour ? Ouvrez un ticket (*Issues*) sur GitHub, avec la sortie de `ai-env doctor` après avoir vérifié qu'elle ne contient rien de privé.

## Pour aller plus loin

- [`ai-env/README.md`](ai-env/README.md) : référence complète (options, contrôles, garde-fous, catalogue)
- [`docs/ai-env.md`](docs/ai-env.md) : spécification
- [`docs/essai-ai-env.md`](docs/essai-ai-env.md) : essai avec de vraies sessions Claude Code
- [`docs/roadmap.md`](docs/roadmap.md) : feuille de route et décisions
- [`docs/idees-ecartees.md`](docs/idees-ecartees.md) : idées écartées ou reportées
- [`docs/principes-et-verifications.md`](docs/principes-et-verifications.md) : principes et vérifications

## Licence

[MIT](LICENSE)
