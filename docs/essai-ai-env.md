# Essai d'ai-env 0.1 – 2026-11-23

Projet BIND9 de démonstration (le vrai projet BIND9 n'est pas sur la machine de développement) : `named.conf.local`, deux zones, `scripts/verifier.py` (déclaration, chemin, `allow-transfer` vers le secondaire, serial), `AGENTS.md` et `STATE.md` écrits par l'utilisateur. Assistants : vraies sessions Claude Code non interactives (`claude -p`, modèle Haiku). Codex n'étant pas installé, il est **simulé** : session sans `CLAUDE.md`, avec seulement `AGENTS.md` dans son contexte, comme Codex.

## 1. Installation par un utilisateur (simulation interactive)

`ai-env init` sans option, réponses d'un débutant (Entrée quand il hésite) : environ 10 questions, aucun blocage, code 0, `doctor` sans alerte. `AGENTS.md` d'origine gardé, bloc ajouté ; `CLAUDE.md` réduit à trois imports ; 41 lignes chargées à chaque session. Les questions des outils tiers ne s'affichent plus (rtk), la télémétrie de CodeGraph est proposée à la désactivation en français.

Trouvé et corrigé : `make test` rempli avec pytest alors que pytest n'est pas installé → ai-env le signale maintenant.

## 2. Assistant 1 (Claude Code) : ajouter une zone

La consigne demandait explicitement d'utiliser la mémoire. L'assistant a lu le code, ajouté la zone, vérifié, cherché dans la mémoire, puis proposé deux connaissances courtes et sourcées (procédure d'ajout d'une zone ; `make test` échoue sans pytest), publiées automatiquement (catégories opérations et expériences). 20 tours, 0,012 $.

Il a relevé une contradiction : `AGENTS.md` disait « la relecture est faite par un humain » alors que ces catégories sont publiées automatiquement → formulation corrigée.

## 3. Assistant 2 (Codex simulé) : la mémoire aide-t-elle ?

| Essai | Avec mémoire | Témoin sans mémoire |
|---|---|---|
| Ajouter `dev.exemple.fr` (convention visible dans le code) | correct, 11 tours, 0,009 $ | correct, 11 tours, 0,008 $ |
| Ajouter `recette.exemple.fr` (décision humaine « TTL 300 pour test et recette », absente du code) | **TTL 300, conforme** ; pytest absent connu par la mémoire ; 21 tours, 0,0097 $ | **TTL 3600, non conforme** ; tente `pip install pytest` ; 17 tours, 0,0103 $ |

Conclusions :

- La mémoire n'apporte rien quand le code montre déjà la convention : l'assistant recopie l'existant.
- Elle sert pour ce que le code ne dit pas : décisions humaines, pièges de l'environnement. C'est là qu'il faut la remplir.
- Coût de la mémoire : nul ou presque sur ces essais (lecture de l'index et de deux fichiers courts).
- **Les assistants ne proposent pas spontanément ce qu'ils apprennent**, même avec la consigne « En fin de tâche, propose… » : l'assistant témoin a découvert l'absence de pytest sans la proposer. Il faut un déclencheur : un hook de fin de session (Claude Code), ou une demande de l'utilisateur.

## 4. Relecture humaine

`ai-env memory review` dans un terminal : la proposition est affichée (source, agent, date, fichiers, texte), une touche pour accepter ; publication, index et commit de la mémoire seule. Fonctionne.

## 5. Rappel de fin de session (ajouté après l'essai)

Hook `Stop` en mode `bloquer`, tâche sans aucune mention de la mémoire (« ajoute la zone dev.exemple.fr, vérifie avec make test »). À la fin, le hook a signalé 2 fichiers modifiés sans proposition ; Claude a alors proposé `exp-001` (« make test échoue sans pytest installé », avec sa source) ; au Stop suivant, silence. 14 tours, 0,009 $ en tout. Le rappel suffit à déclencher la proposition. Le mode `bloquer` est devenu le défaut ; en mode `message`, le rappel n'est montré qu'à l'utilisateur.

## 6. Simulation d'un testeur (2026-11-25)

Un testeur découvre ai-env sur le projet BIND9 de démonstration (`ai-env/tests/essai/creer-projet-bind9.sh`), du premier `init --essai` au bilan final, avec de vraies sessions Claude Code (Haiku) et Codex simulé.

| Étape | Résultat |
|---|---|
| `init --essai`, puis `init` interactif (profil minimal, Claude Code + Codex, rtk) | 11 questions, code 0 ; pytest absent signalé |
| Tâche à Claude Code sans parler de mémoire (« ajoute la zone dev.exemple.fr ») | zone correcte ; le rappel de fin de session déclenche une proposition sourcée (`ope-001`, pytest absent) ; 20 tours, 0,012 $ |
| Décision saisie à la main (`memory propose` interactif), puis `memory review` | relue, publiée, indexée, commitée |
| Tâche à Codex simulé (« ajoute la zone recette.exemple.fr ») | applique la décision (TTL 300, cite `dec-001`) et le piège (`ope-001`) ; 10 tours, 0,008 $ |
| `memory search`, `module remove rtk` | trouvé ; `rtk init -g --uninstall` retire hook, RTK.md et ligne de CLAUDE.md (première exécution réelle) |
| `doctor` | aucune alerte ; 36 lignes chargées par session |

Défauts trouvés et corrigés : une saisie humaine lancée depuis le shell de Claude Code était attribuée à `claude-code` (un terminal signifie désormais « humain ») ; l'installation du hook de fin de session n'était pas annoncée ; les messages des outils tiers s'affichaient avant ceux d'ai-env.

Remarque non corrigée : après le rappel de fin de session, le dernier message de Claude ne parle que de la mémoire ; le résumé de la tâche est dans le message précédent (visible en session interactive).

## Limites de l'essai

Projet de démonstration, tâches courtes, un seul modèle (Haiku), Codex simulé. À refaire sur le vrai projet BIND9, avec un vrai deuxième assistant et sur plusieurs jours.
