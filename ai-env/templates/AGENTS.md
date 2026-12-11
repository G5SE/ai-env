## Environnement IA (ai-env)
- Mémoire du projet : lire `.ai/memory/index.md` en début de tâche, puis seulement les fichiers utiles à la tâche. Les décisions qui y figurent s'appliquent, même si le code existant fait autrement.
- Chercher avant de supposer : `ai-env memory search "<mots>"`, ou par étiquette `ai-env memory search --tag <étiquette>` (mémoire, propositions en attente et refus).
- **En fin de tâche**, si tu as appris un fait durable absent de la mémoire (procédure, piège rencontré et sa solution, contrainte de l'environnement), propose-le :
  `ai-env memory propose --category <architecture|decisions|operations|experiences> --title "…" --source "…" --text "…" [--tags a,b]`
  Un fait court par proposition, toujours avec sa source (fichier, commande, document, discussion). Reprendre les étiquettes existantes plutôt qu'en inventer. Ne pas reproposer ce qui existe ou a été refusé.
- **En fin de tâche**, signaler aussi en une ou deux lignes ce qui t'a ralenti ou ce qui mériterait d'être amélioré hors de la tâche (test absent, commande manquante, consigne floue), sans le faire : l'utilisateur décide.
- **Si un fait ou une décision change**, chercher l'ancienne version (`ai-env memory search`) et proposer la nouvelle avec `--replaces <id>` (connaissance publiée ou proposition en attente) : l'ancienne sera périmée ou écartée à l'acceptation. Ne jamais laisser deux versions contradictoires.
- **Quand l'utilisateur signale une erreur**, en chercher la cause avec preuves : information absente, ambiguë ou périmée, consigne non appliquée, ou résultat non vérifié. Proposer la correction qui l'empêche de revenir (connaissance ou `--replaces` pour l'information ; test ou contrôle pour le reste), et si le piège peut se reproduire, le proposer en `experiences` avec l'étiquette de sa cause (`contexte`, `ambiguite`, `consigne` ou `execution`).
- Ne jamais présenter une supposition comme un fait. Ne pas deviner un choix technique absent de la mémoire : poser la question.
- Ne pas modifier `.ai/memory/` ni `.ai/inbox/` à la main : passer par `ai-env`. Selon la catégorie, une proposition est publiée après des contrôles automatiques ou relue par un humain (`ai-env memory review`).
{commandes}- Ne jamais lire `.env` ni les fichiers de secrets ; ne pas recopier de secret dans le code, la mémoire ou un message.
