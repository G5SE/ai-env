# Principes de conception et vérifications de la documentation

Extrait du document de conception (mis à jour le 2026-11-03).

## Principes

Quatre règles cadrent toutes les décisions techniques du plugin.

- Les fichiers d'abord. L'état, les lots et les résumés vivent dans des fichiers lisibles et versionnables. Le plugin ne dépend d'aucune mémoire cachée.
- L'utilisateur décide, le système suggère. Le changement de phase, la clôture d'un lot, /compact, /clear et le choix du modèle restent des actions manuelles. Le plugin les recommande avec des données.
- Jamais bloquant. Les checklists et les budgets avertissent, ils n'empêchent rien. Le saut libre entre phases est toujours possible.
- Mesurer avant d'optimiser. Chaque lot et chaque événement portent leur phase ; les coûts sont relevés à la main en V1. Les budgets sont fixés d'après les moyennes réelles, pas devinés.
Règle d'interface : chaque commande se termine par la ou les commandes suivantes recommandées, pour que l'utilisateur n'ait rien à mémoriser.

## Questions vérifiées dans la documentation de Claude Code

Vérifié le 30 octobre 2026 dans la documentation officielle de Claude Code (hooks, skills, manifeste de plugin). À revérifier à chaque mise à jour majeure : c'est la première entrée de research.md.

| Question | Réponse | Conséquence pour le plugin |
|---|---|---|
| Hook de démarrage | SessionStart se déclenche au démarrage, à la reprise, après /clear et après un compactage. Sa sortie texte, ou son champ additionalContext, est ajoutée au contexte de Claude. Au-delà de 10 000 caractères, seul un aperçu de 2 000 caractères est injecté. | La Reprise se recharge seule après /clear. Le résumé injecté reste bien sous 10 000 caractères et s'écrit sous forme de faits, pas d'ordres |
| Arguments des commandes | $ARGUMENTS contient toute la ligne ; $0, $1… sont les arguments par position, numérotés à partir de 0 ; le champ arguments de l'en-tête permet des noms | /lot open lot-12 donne $0 = open et $1 = lot-12 |
| Commandes et skills | Fusionnés : commands/x.md et skills/x/SKILL.md créent la même commande, les skills sont recommandés. disable-model-invocation: true réserve le déclenchement à l'utilisateur et retire la description du contexte. Une ligne !`commande` lance un script et injecte sa sortie avant que Claude ne lise. model et context: fork sont disponibles | Écrire les commandes en skills avec disable-model-invocation: true. /state peut être un script pur. Le résumé passe par context: fork avec l'agent explorateur Haiku |
| Structure du plugin | .claude-plugin/plugin.json est facultatif, seul name est requis. Les composants sont à la racine : skills/, agents/, hooks/hooks.json, bin/. Les commandes sont préfixées par le nom du plugin, le nom court marche s'il n'est pas déjà pris. ${CLAUDE_PLUGIN_ROOT} pour les scripts, ${CLAUDE_PLUGIN_DATA} pour les données persistantes. claude plugin validate contrôle le plugin. Un CLAUDE.md à la racine du plugin n'est pas chargé | Remplacer commands/ par skills/. Garder les lignes CLAUDE.md dans templates/, copiées dans le projet. Choisir un nom de plugin court |
| Status line installée par un plugin | Impossible : le settings.json d'un plugin n'accepte que agent et subagentStatusLine | La status line reste un réglage de l'utilisateur ; le plugin fournit le script et indique la ligne à ajouter |

> Mise à jour : le résumé de `/lot-pause` n'utilise finalement pas `context: fork` avec l'agent explorateur (un sous-agent ne voit pas la conversation). Le skill déclare `model: haiku` et rédige dans le même tour.
