# Feuille de route

## Décision du 2026-11-25 : retrait du plugin flow

Les tâches de l'utilisateur sont courtes (2 h au plus) : le système de lots et de phases ajoute de la cérémonie sans gain prouvé (jamais utilisé en vrai). Ce qu'il apportait est couvert par ai-env (mémoire des décisions et des problèmes, consignes de compactage), Claude Code (`/resume`, mode plan, `/cost`), Git (branches) et rtk (sorties de tests). Plugin et marketplace retirés. Une passation entre assistants (`ai-env handoff`) ne sera ajoutée que si le besoin apparaît sur BIND9.

## Décision du 2026-11-23 : ai-env

- Le gestionnaire devient **ai-env** (`ai-env/`, spécification `docs/ai-env.md`) : multi-agent (AGENTS.md commun), mémoire commune dans `.ai/` versionnée par Git, quatre catégories (architecture, décisions, opérations, expériences), cycle simplifié (proposition, relecture humaine ou validation automatique par catégorie, refus gardés avec leur raison), aucun appel au modèle.
- La mémoire est écrite par nous plutôt que reprise d'agent-memory (licence Apache 2.0, mais arborescence imposée) ou d'agentmem (licence non commerciale) : audit du 2026-11-23.
- `docs/architecture.md` est remplacé par `.ai/memory/architecture/`.
- Suite : essai sur un vrai projet (BIND9) avec deux assistants ; puis hook de début de session (celui de fin de session est fait). Le serveur MCP de la mémoire est écarté (2026-12-03, voir `docs/idees-ecartees.md`).
- 2026-12-03 : assistants utilisés, Claude Code et Copilot CLI. Codex, Cursor et Gemini CLI sont gelés : support existant gardé, rien de nouveau. Prochaine étape : essai réel de Copilot CLI (hooks, protection de la mémoire sous PowerShell, serveurs MCP).
- 2026-12-09 : `ai-env run` remplace le Makefile. À faire quand les projets existants (BIND9 compris) seront passés par `ai-env update` : retirer la reprise de l'ancien Makefile (`makefile_ai_env`, `preparer_commandes`), le remplacement de `Bash(make *)` (`migrer_permission_make`) et leurs tests.

## Décision du 2026-11-22 : deux projets, un dépôt

- **Gestionnaire d'environnement** (`gestionnaire/`, devenu `ai-env/` le 2026-11-23) : phase 1, prioritaire. Installe et règle les outils (rtk, CodeGraph, Context7, Jira, plugins, skills, permissions), crée l'arborescence, vérifie la compatibilité. Catalogue extensible : un outil = un fichier.
- **Outils** (`outils/`) : plugins publiés dans la marketplace du dépôt. Le plugin flow actuel en est le premier ; il sera allégé (mémoire des lots et coûts par défaut, le reste facultatif) après usage réel.
- Une seule documentation de projet (`docs/architecture.md`), lue par l'humain et par Claude à la demande.
- Hooks de prévention (avant le message, après la réponse) : règles simples, une astuce à la fois ; Haiku en option.

Ce qui suit est l'historique de la V1 et de la V2 du plugin flow, retiré le 2026-11-25 (gardé pour mémoire).


Extrait du document de conception, complété le 2026-11-04.

## Découpage en versions

Le noyau V1 teste l'essentiel : reprendre un lot sans réexpliquer le contexte. La V1 complète ajoute l'outillage ; le reste s'ajoute après avoir observé la consommation réelle. Dans le tableau des commandes, « V1 » couvre ces deux étapes.

| Version | Contenu | Critère pour passer à la suivante |
|---|---|---|
| V1 noyau | state.json et phase par lot · /lot open, /lot pause, /lot close · /state · /decision · résumé avec Reprise · journal des décisions · hook de démarrage · lignes CLAUDE.md · relevé manuel des coûts | 2 lots repris après une pause sans réexpliquer le contexte |
| V1 complète | **Fait** (0.1.x) : 3 phases (cadrage, développement, vérification) et /flow:phase · checklists · sous-lots · status line colorée · branche Git par lot · CHANGELOG à la clôture · vérification (tests + liste Git) · projet.md · Acquis · relevé du coût par phase. **Reste** : mémoire de recherche outillée | 2 ou 3 lots menés avec le plugin, coûts relevés |
| V2 | **Fait** (0.2.0, à tester) : voir le détail ci-dessous | Budgets fixés d'après les moyennes mesurées |
| V3 | Détection de sujet qui suggère un nouveau lot (l'utilisateur confirme) · reprise d'idées de Caveman à la demande · compatibilité avec d'autres agents | À décider selon les résultats de la V2 |

## Contenu de la V2, par priorité

**Développée le 2026-11-04 (version 0.2.0), regroupée en 5 commandes le 2026-11-05 (0.3.0), à tester en usage réel.** Tout est retenu, sauf le changement automatique de modèle ou de phase (le choix reste à l'utilisateur). Écart : les serveurs MCP ne peuvent pas être déclarés dans un agent de plugin ; `/flow:agent-mcp` écrit l'agent dans `.claude/agents/` du projet.

| # | Élément | Ce que ça économise ou apporte |
|---|---|---|
| 1 | Lecture des coûts exacts dans le transcript de session (tokens par requête, cache) | Des chiffres exacts au lieu du seul total de la status line ; base de /flow:state couts |
| 2 | /flow:state couts (rapport) : coût par lot et par phase, surcoût du plugin lui-même (taille injectée au démarrage) | Savoir si le plugin rapporte plus qu'il ne coûte |
| 3 | Budget de tokens par phase, en simple alerte, fixé sur les moyennes mesurées | Repérer la phase qui dérape |
| 4 | Filtrage des sorties de tests par un hook (seulement les échecs) | Des milliers de lignes de sortie réduites à quelques dizaines |
| 5 | État du cache dans la status line (chaud ou froid) et conseil après une longue pause | Éviter de retraiter tout le contexte au premier message après la pause |
| 6 | Conseil de niveau d'effort par phase (/effort), affiché, jamais imposé | Moins de réflexion facturée là où elle n'apporte rien |
| 7 | Alerte de taille de contexte pour Haiku (au-delà de 100 000 tokens, son prix est multiplié par 5) | Conseiller une pause et un /clear quand le contexte devient gros |
| 8 | Lecture des gros documents par un sous-agent Haiku qui ne renvoie que l'essentiel | Le document n'est payé qu'une fois, et pas à chaque requête suivante |
| 9 | Cartographie du projet (map.md) | Évite de relire le dépôt à chaque reprise |
| 10 | Journal d'apprentissage (problèmes déjà rencontrés), consulté à la demande | Ne pas refaire la même erreur |
| 11 | Mémoire de recherche outillée (rappel avant une recherche web) | Ne pas refaire la même recherche |
| 12 | Alerte de boucle d'édition (même fichier modifié en boucle) | Couper un va-et-vient coûteux |
| 13 | Analyse d'impact d'un lot (idée à valider après usage) | Utile surtout sur un projet existant |
| 14 | /doc et ADR pour les décisions qui engagent le projet | Documentation humaine, sans la lire comme contexte |
| 15 | Agent relecteur de sécurité en vérification | Qualité |
| 16 | Une branche par sous-lot, avec worktrees, pour travailler en parallèle | Débit, pas tokens |
| 17 | MCP rattachés aux sous-agents (priorité baissée : les définitions MCP sont déjà chargées à la demande) | Faible gain attendu |

Petites améliorations, à faire dès le lot d'essais : consignes de compactage dans le modèle CLAUDE.md · taille injectée par le plugin notée dans events.csv · alerte quand CLAUDE.md dépasse 200 lignes · suggestion de /rename avant /clear en fin de phase.

## Pistes V2 détaillées

### Cartographie du projet

Un fichier .workflow/map.md court décrit les modules, les points d'entrée et les commandes du projet. Un agent Haiku le génère une première fois, puis le met à jour à la demande. L'en-tête note la date et le commit : si le commit a changé, la commande le signale et propose de régénérer. La carte se charge à la demande, jamais au démarrage, pour ne pas alourdir le contexte.

### Analyse d'impact d'un lot

Idée à valider après usage : elle sert surtout sur un projet existant, moins sur un projet neuf. En phase Cadrage, l'agent explorateur s'appuie sur la carte pour lister les fichiers et modules probablement touchés ainsi que les risques. Le résultat va dans une section « Impacts prévus » du résumé. À la clôture, le script compare cette liste au git diff réel : l'écart entre prévu et réel mesure la qualité de l'analyse et alimente /stats. Cette fonction dépend de la cartographie.

### Agents spécialisés

L'agent relecteur Opus est complété par un agent relecteur de sécurité, lancé en phase Vérification. La couverture de tests n'est pas un agent : c'est une commande du projet (`ai-env run coverage`). On garde peu d'agents, car chaque description est chargée en contexte.

## Risques et mesure du gain

Le principal risque est de construire un outil plus lourd que le problème qu'il résout, ce qui irait contre l'objectif d'économie.

| Risque | Effet | Parade |
|---|---|---|
| Résumé de mauvaise qualité | Contexte perdu à la reprise | Format strict de 10 à 15 lignes, relu par l'utilisateur à chaque pause et à la clôture |
| Périmètre trop large | Outil lourd, coût d'entretien | Livrer la V1 seule et mesurer avant la V2 |
| Fichiers injectés trop gros | Contexte rempli dès le démarrage | Charger seulement Reprise et décisions du lot actif ; learnings.md consulté à la demande |
| Budgets mal calibrés | Frein au travail utile, retravail | Budgets fixés d'après les moyennes mesurées, en simple alerte |
| Dépendance à la version de Claude Code | Hooks ou champs qui changent | Points à vérifier listés plus haut, scripts isolés dans un seul dossier |

Mesure du gain : comparer le coût et le nombre de tokens de 2 ou 3 lots menés sans le plugin avec 2 ou 3 lots menés avec lui, grâce à costs.csv. Le gain organisationnel (temps de reprise, décisions retrouvées) se note à la main, en une phrase, dans la colonne note de costs.csv.
