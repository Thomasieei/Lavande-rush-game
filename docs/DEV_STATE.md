# ETERNAL — état de développement

Journal court, mis à jour à chaque étape. Branche de travail : `dev` (main reste la bibliothèque d'assets alimentée en parallèle).

## Étape 1 — Fondations · terminée le 2026-12-01

**Fait**
- Moteur passé de 4.5.1 à **Godot 4.7.2** (projet + 3 workflows CI, somme SHA-256 vérifiée). Rendu **Mobile** (Vulkan) avec repli OpenGL automatique, ETC2/ASTC, Jolt 30 Hz interpolé, paysage capteur, occlusion culling.
- `core/` : 6 autoloads découplés : `EventBus` (signaux), `Settings` (3 paliers de qualité, user://settings.cfg), `GameData` (registre d'IDs), `SaveService`, `SceneRouter` (chargement en tâche de fond + fondu, bouton retour Android), `PerfMonitor` (mesures réelles, affichage et journal CSV optionnels).
- Données : `data/registry.json` déclare 6 tables **sans copie** des catalogues existants (objets, compétences, prefabs brouillons, rôles PNJ, régions, parcelles du plan). Contrôles : IDs uniques et formatés, champs requis, fichiers présents, références croisées (parcelles → prefabs). `ui/item_sources.json` déplacé vers `data/items.json` (références mises à jour). `simulation/world_sim.py` lit désormais `data/npc_roles.json` (source unique avec Godot).
- Sauvegarde v1 : 3 emplacements, enveloppe versionnée + SHA-256, écriture atomique vérifiée, `.bak`, repli automatique, fichiers corrompus isolés, migrations par version, assainissement (ID inconnus retirés), sauvegarde auto (arrière-plan Android, fermeture, toutes les 2 min).
- Scènes : `scenes/boot` → `scenes/menu/title_screen` (continuer, 3 emplacements avec confirmation d'écrasement, options qualité/mesures) → `scenes/world/world_root` (région chargée par ID, ciel, lumière, terrain de base, HUD sauvegarder/menu). Thème unique `ui/theme/eternal_theme.gd` (l'aperçu d'inventaire l'utilise). Polices Cinzel + Noto Sans (OFL, sous-ensemble latin, `assets/fonts/SOURCE.json`).
- Fiche courte : `docs/ART_DIRECTION.md`.

**Tests réellement exécutés (Godot 4.7.2, Linux)**
- Import complet du projet : 0 erreur. `.import`/`.uid` désormais versionnés.
- `tools/test_foundations.gd` : 56 contrôles, 0 échec (réglages, données en ~4–6 ms, sauvegarde 0,3 ms, corruption → .bak, double corruption, version future refusée, migration v0→v1, flottants et graine 32 bits, parcours boot → titre → nouvelle partie → monde → titre → continuer → retour Android). Exécuté 3 fois de suite.
- Existants toujours verts : `smoke_prefabs.gd` (14 scènes), `test_inventory_ui.gd`, `validate_town.py` (16 parcelles), tests simulation Python.
- Captures réelles (Xvfb) en rendu Mobile Vulkan et en Compatibilité : titre, emplacements, options, monde, sauvegarde, continuer. Vérifiées une à une.

**Limites / problèmes connus**
- Aucune mesure Android : les FPS relevés (13 FPS) viennent d'un rendu logiciel CPU (llvmpipe) et ne signifient rien pour un téléphone.
- En Compatibilité, l'image est plus claire qu'en Mobile : calibrer exposition/brouillard par moteur à l'étape 3.
- Le terrain du monde est le shader brouillon `terrain_mobile` sur un plan : provisoire, remplacé à l'étape 3 (Terrain3D ou maillage dédié).
- Export Android (étape 5) : inclure `*.json` dans le filtre d'export (données lues en fichier brut) et définir une icône.
- Autoload + `--script` : les tests accèdent aux services via `root.get_node()`.

**Prochain objectif — étape 2** : personnage et commandes (rig + tenue, animations UAL, caméra 3e personne, joystick natif Godot 4.7 `VirtualJoystick`, course, saut, esquive, interactions, collisions, aucun glissement).
