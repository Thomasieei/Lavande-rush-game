# ETERNAL — règles de production

Lire docs/PROJECT_CHECKLIST.md, docs/WORLD_BUILD_PIPELINE.md, docs/ANIMATION_SYSTEM.md et docs/VFX_PIPELINE.md avant tout développement.

- Android, Godot 4, une seule famille de personnages, architecture Medieval Village MegaKit, aucun KayKit. Ne jamais intégrer quarantine/.
- Toute ville part d'un plan JSON validé et de prefabs calibrés. Ne pas recréer une carte existante pour une correction locale. Préserver les IDs et les scènes validées. Ne pas confondre volumes de blocage et bâtiments finis.
- Exécuter python3 tools/validate_town.py world/plans/reference_town.json puis vérifier la géométrie, les collisions, les chemins PNJ, les captures caméra joueur et les mesures Android dans Godot. Ne jamais déclarer une carte validée sur un seul contrôle 2D.
- Vérifier les dépendances des assets; distinguer import, test visuel et intégration jouable. Pas de nouveaux packs en doublon sans raison documentée.
- Simulation persistante et comportement local des PNJ; pas d'appel LLM obligatoire pour chaque personnage. Aucun FPS non mesuré.

## Relais de développement obligatoire
Lire aussi docs/DEVELOPMENT_ROADMAP.md et docs/HANDOFF.md. Le code du jeu et les résumés d'étape sont poussés sur develop/eternal; main conserve les ressources et directives. Lire DEV_STATE.md et REVIEW.md sur la branche de développement avant chaque reprise. Ne pas commencer une nouvelle étape sans feu vert du joueur. Aucun APK hors jalons 5 et 9.
