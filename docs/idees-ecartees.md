# Idées écartées ou reportées

Extrait du document de conception (mis à jour le 2026-11-03).
Ce registre évite de rediscuter des idées déjà tranchées. Chaque ligne dit ce qui a été décidé et pourquoi ; on la modifie seulement si le contexte change. Décisions possibles : Écartée (abandonnée, sans version), Remplacée (une autre solution est retenue, indiquée dans la raison avec sa version), Reportée (prévue dans la version indiquée), Impossible (limite de Claude Code).

| Idée | Décision | Raison | Version |
|---|---|---|---|
| Plugin flow : lots, phases, reprise après /clear, coûts par lot | Écartée (2026-11-25) | Tâches courtes (2 h au plus) : la cérémonie coûte plus qu'elle n'apporte ; mémoire couverte par ai-env, reprise par /resume, branches par Git, tests par rtk. | 0.3.0 |
| Haiku comme chef d'orchestre des agents | Écartée | Un chef faible découpe mal et les erreurs coûtent plus cher en retravail ; Opus ou Sonnet planifie, Haiku fait le mécanique | n/a |
| Logiciel d'orchestration autonome | Écartée | Le choix du modèle relève du jugement ; un plugin qui conseille et laisse décider est plus simple | n/a |
| Lancer /compact ou /clear depuis une commande ou un hook | Impossible | Ce sont des commandes natives ; le plugin affiche la commande à taper | n/a |
| Activer ou masquer les MCP en cours de session | Impossible | Seule une recommandation est possible ; démarrage léger puis /mcp à la main | n/a |
| Écrire « n'utilise pas ce MCP » dans le prompt | Retenue comme garde-fou | Oriente le comportement mais ne réduit pas le coût, les outils restent chargés | V1 |
| Rattacher des MCP à des sous-agents | Reportée | Priorité baissée : la documentation indique que les définitions d'outils MCP sont chargées à la demande, seuls les noms entrent en contexte. Gain plus faible que prévu | V2 |
| Profils MCP choisis avant de lancer la session | Écartée comme défaut | On ne sait pas encore ce qu'il faudra : on démarre léger, puis on active selon l'état du lot | n/a |
| Skill ou base de données de commandes de test | Remplacée | Dépend trop de l'environnement ; une section `commands` dans `.ai/config.yaml`, lancée par `ai-env run` et citée dans AGENTS.md, suffit (le Makefile d'origine ne marchait pas sous Windows) | V1 |
| Skill pour des réponses succinctes | Écartée | Une ligne dans CLAUDE.md fait le même travail pour moins de contexte | n/a |
| Intégrer Caveman | Reportée | Plus de maîtrise en refaisant les fonctionnalités utiles ; à revoir après mesures | V3 |
| Détection automatique de la phase | Écartée | Elle se trompera souvent ; l'utilisateur déclare, le système suggère | n/a |
| Machine à états fixe | Remplacée | Phases par défaut mais configurables, avec saut libre | V1 |
| Budget de tokens comme limite stricte | Remplacée | Brider une phase coûte souvent plus en retravail ; budget en alerte, fixé sur les moyennes mesurées | V2 |
| Détection automatique d'un nouveau sujet | Reportée | Fragile ; se limite à suggérer un nouveau lot, l'utilisateur confirme | V3 |
| Compatibilité Codex et autres agents | Reportée | La phase 1 vise Claude Code ; seuls les fichiers sont portables | V3 |
| Journal d'apprentissage | Reportée | Utile mais non injecté au démarrage ; consulté à la demande | V2 |
| Conserver le contexte des sessions | Écartée | Transcripts trop lourds et bruyants ; la section Reprise du résumé suffit | n/a |
| Tenir à la main la liste des fichiers modifiés | Remplacée | Git la donne exactement ; script à la clôture avec une branche par lot | V1 |
| Préfixe [lot-12] dans chaque message de commit | Remplacée | Peut être oublié ; une branche par lot est plus robuste | V1 |
| Couverture de tests comme agent dédié | Remplacée | Une commande du projet suffit (`ai-env run coverage`) | V1 |
| Agent relecteur de sécurité | Reportée | Utile en phase Review, mais le nombre d'agents reste limité | V2 |
| Cartographie automatique du projet | Reportée | Utile à la reprise ; générée une fois, régénérée à la demande | V2 |
| Analyse d'impact d'un lot | Reportée | Idée à valider après usage, surtout utile sur un projet existant ; s'appuie sur la cartographie | V2 |
| Une branche par sous-lot | Reportée | Multiplie les fusions pour un travail seul et séquentiel ; utile seulement en parallèle avec des worktrees | V2 |
| Sonnet pour rédiger les résumés | Écartée | Haiku est retenu pour son faible coût ; le résumé est de toute façon relu par l'utilisateur | n/a |
| Claude cherche des informations dans la doc utilisateur | Écartée | Trop verbeuse ; décisions et pourquoi sont déjà dans .workflow/. Claude ne fait qu'y insérer et modifier | n/a |
| Commande /doc pour README et architecture | Reportée | Le CHANGELOG automatique et la checklist suffisent pour démarrer | V2 |
| Promotion des décisions importantes en ADR | Reportée | Utile seulement pour les décisions qui engagent le projet ; les autres restent dans leur lot | V2 |
| Fusionner mémoire de recherche et journal d'apprentissage | Écartée | Contenus différents (connaissances externes contre problèmes du projet) ; deux index plus courts | n/a |
| Conserver le résultat brut des recherches | Écartée | Trop lourd ; une réponse courte, la source et une date de revérification suffisent | n/a |
| Une seule phase au niveau du projet | Remplacée | Perd la phase d'un lot mis en pause ; chaque lot garde sa phase dans son résumé | V1 |
| Livrer toute la V1 d'un coup | Remplacée | Trop d'éléments pour tester vite ; un noyau V1 d'abord, puis la V1 complète | V1 |
| Résumé rédigé par un sous-agent séparé | Remplacée | Un sous-agent ne voit pas la conversation ; /lot pause déclare model: haiku et rédige dans le même tour | V1 |
| Proposer le Makefile à chaque démarrage de session | Remplacée | Consomme du contexte à chaque session pour une installation unique ; fait une seule fois dans /flow:init | V1 |
| Six phases par défaut (analyse, conception, développement, test, review, livraison) | Remplacée | Analyse et conception se ressemblent, test et review aussi ; moins de phases, moins de coupures de session. Trois phases : cadrage, développement, vérification | V1 |
| Phase Livraison distincte | Remplacée | Elle se limitait à une checklist ; fusion de la branche, déploiement et CHANGELOG reviennent à la clôture du lot | V1 |
| Sous-agent Haiku qui pose les questions de la phase | Écartée | Un sous-agent ne peut pas dialoguer avec l'utilisateur ni attendre sa réponse ; les questions viennent de la conversation principale | n/a |
| Haiku pour toutes les prises de notes | Remplacée | Le coût vient de la relecture de la conversation, pas de l'écriture ; un changement de modèle relit tout sans cache. Haiku seulement pour pause, clôture, affichage ; le modèle en cours pour cadrage et développement. À mesurer | V1 |
| Garder toute la conversation d'une phase à l'autre | Remplacée | Coûteux : chaque requête renvoie tout. Fin de phase = Acquis + /clear, le lot se recharge seul | V1 |
| Commande /flow:brief générique | Remplacée | Une commande par phase (/flow:cadrage, /flow:dev, /flow:verif) est plus claire pour l'utilisateur | V1 |
| Environnement et choix techniques vérifiés lot par lot | Remplacée | Un fichier projet.md, rempli une fois, évite les allers-retours ; chaque lot ne pose que ses propres questions | V1 |
| Collecte automatique des coûts par hook | Remplacée | La status line reçoit déjà le coût : elle le note sans token et sans hook, et il est ajouté à costs.csv à chaque fin de phase | V1 |
| Changement automatique de modèle ou de phase | Écartée | Le cache est perdu à chaque changement de modèle, et le choix doit rester à l'utilisateur ; le plugin conseille seulement | n/a |
| Plus de documents par phase (spec, plan, tâches) | Écartée | Principal reproche fait à Spec Kit et BMAD : trop de markdown, lenteur. On garde résumé, Acquis, décisions, projet.md | n/a |
| Orchestrateur externe à la place du plugin (réexaminé le 2026-11-04) | Écartée | Le plugin couvre presque tout ; les données exactes de coût se lisent dans le transcript de session. Un orchestrateur obligerait à refaire l'interface de Claude Code. À revoir seulement si une capacité indispensable manque | n/a |
| Une commande par fonction (23 commandes) | Remplacée | Trop de commandes à retenir : 5 commandes avec paramètres, le reste automatique ou proposé au bon moment | V2 (0.3.0) |
| Pause et clôture sur Haiku via un skill séparé | Remplacée | Fusion dans /flow:lot ; sur le modèle principal, l'écart de coût est d'environ un demi-centime par pause (lecture en cache de Sonnet = entrée de Haiku) | V2 (0.3.0) |
| Texte obligatoire après /flow:note | Remplacée | Peu naturel : sans texte, Claude demande le type de note et propose un brouillon | V2 (0.3.0) |
| Commandes /flow:lire, /flow:carte, /flow:adr, /flow:doc | Remplacée | Automatiques ou proposées au bon moment (lecteur délégué par Claude, carte à l'initialisation et au cadrage, ADR et doc à la clôture) | V2 (0.3.0) |
| Un seul plugin qui fait tout (préparation et outils) | Remplacée | Deux projets dans un dépôt : un gestionnaire d'environnement et des outils indépendants, chacun ajoutable ou retirable | 2026-11-22 |
| Trois projets séparés (gestionnaire, préparation, outils) | Écartée | Plus d'entretien sans bénéfice ; installation et préparation forment un seul gestionnaire | n/a |
| Refaire la réduction des sorties de commandes (filtre de tests) | Remplacée | rtk le fait mieux, sur plus de 100 commandes ; il devient une entrée du catalogue | 2026-11-22 |
| Serena par défaut pour naviguer dans le code | Remplacée | CodeGraph : index local sans appel au modèle, tenu à jour par hooks ; jamais les deux ensemble | 2026-11-22 |
| Documentation séparée pour l'IA et pour l'humain | Remplacée | Une seule documentation, pour éviter les problèmes de mise à jour | 2026-11-22 |
| Carte du projet écrite à la main (map.md) | Remplacée | CodeGraph calcule la structure, le rôle des modules va dans docs/architecture.md | 2026-11-22 |
| Serveur MCP pour la mémoire (lecture et proposition sans ligne de commande) | Écartée (2026-12-03) | L'assistant n'écrit déjà pas les fichiers : une commande `ai-env memory propose` suffit, le script fait le reste sans token. Un MCP ferait le même appel, ajouterait des définitions d'outils au contexte et ne changerait rien à la relecture humaine. À revoir seulement si un assistant utilisé ne peut pas lancer de commande | n/a |
| Nouvelles fonctions pour Codex, Cursor et Gemini CLI | Reportée (gel du 2026-12-03) | ai-env est utilisé avec Claude Code et Copilot CLI. Le support existant (instructions, hooks, rtk) est gardé et testé, mais rien de nouveau n'est ajouté pour eux ; Gemini CLI a été remplacé par Antigravity CLI (juin 2026) | si le besoin apparaît |
