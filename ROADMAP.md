# ETERNAL — progression des 9 étapes

Cahier détaillé : `docs/DEVELOPMENT_ROADMAP.md`. Une étape par demande, validation du joueur après revue ChatGPT (REVIEW.md) avant la suivante. APK uniquement aux étapes 5 et 9.

| # | Étape | État | Repère |
|---|-------|------|--------|
| 1 | Fondations : socle Godot, données à IDs, sauvegarde versionnée, amorçage | ✅ validée (REVIEW 2026-12-01) | commit `8c309b3` |
| 2 | Personnage et commandes : rig + tenue, animations, caméra, tactile, collisions | ✅ revue (corrections faites à l'étape 3) | REVIEW.md |
| 3 | Région de référence : bourg, forêt, donjon depuis le plan, éclairage, navigation | ✅ revue (corrections faites à l'étape 4) | REVIEW.md |
| 4 | Boucle RPG : combat, ennemis, boss, compétences, loot, quêtes, commerce, HUD | 🟡 prête à relire | DEV_STATE.md, `docs/captures/step4/`, parcours `tools/test_journey.gd` |
| 5 | Premier jalon Android : parcours complet, profilage, **APK de test** | ⏳ à faire | |
| 6 | Monde vivant : simulation PNJ, horaires, besoins, métiers, relations | ⏳ à faire | |
| 7 | Persistance et multijoueur : backend gratuit, autorité serveur, synchronisation | ⏳ à faire | |
| 8 | Enrichissement : factions, donjons, pouvoirs, réputation, bestiaire, audio, UI | ⏳ à faire | |
| 9 | Livraison : tests intégrés et réseau, profilage Android, **APK stable** | ⏳ à faire | |

Légende : ✅ validée · 🟡 prête à relire · 🔵 en cours · ⛔ bloquée · ⏳ à faire.
