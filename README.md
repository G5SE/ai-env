# AI-ENV

**ai-env** ([`ai-env/`](ai-env/)) prépare un projet pour plusieurs assistants IA (Claude Code, Codex, Cursor, Copilot, Gemini), leur donne une mémoire commune versionnée dans Git (`.ai/`), et installe les outils éprouvés (rtk, CodeGraph, Context7, Jira…) sans les recoder. Script Python 3 sans dépendance : il ne consomme aucun token.

```bash
git clone https://github.com/G5SE/ai-env.git   # une seule fois
cd mon-projet
python3 /chemin/vers/ai-env/ai-env/ai-env init --dry-run   # voir ce qui serait fait
python3 /chemin/vers/ai-env/ai-env/ai-env init
```

## Documentation

- `ai-env/README.md` : commandes, fichiers créés, mémoire, modules
- `docs/ai-env.md` : spécification
- `docs/essai-ai-env.md` : essai avec de vraies sessions Claude Code
- `docs/roadmap.md` : feuille de route et décisions
- `docs/idees-ecartees.md` : idées écartées ou reportées, et pourquoi
- `docs/principes-et-verifications.md` : principes et réponses de la documentation officielle

Le plugin Claude Code « flow » (lots, phases, reprise) a été retiré le 2026-11-25.

## Licence

[MIT](LICENSE)
