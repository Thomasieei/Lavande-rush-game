# ETERNAL — état réel du développement

Dépôt : https://github.com/Thomasieei/Lavande-rush-game · branche de jeu : `dev` (`main` = ressources et directives, jamais écrasé).
Moteur : Godot 4.7.2 · rendu Mobile (Vulkan) + repli Compatibilité (OpenGL) · Android paysage.

## Étape 2 — Personnage et commandes · état : prête à relire (2026-12-01)

**Fonctionnel et testé**
- Personnage 3D humanoïde : famille unique Quaternius (Universal Base Characters + Modular Outfits Fantasy, CC0), squelette 65 os identique aux animations UAL1/UAL2. Tenues paysan et rôdeur (homme/femme), 6 coiffures/barbe, couleur de cheveux.
- Modèles construits par `tools/build_characters.py` depuis `quarantine/` en lecture seule (quarantaine non modifiée, jamais référencée par le jeu) : corps masqué sous la tenue par lancer de rayons, cou conservé, attributs inutiles retirés, textures 4K → 2K/1K, surfaces fusionnées par matériau. Joueur paysan : 3 maillages, ~18 k triangles, 6 surfaces.
- Déplacement (`actors/character_motor.gd`) : marche/course analogiques au joystick, sprint à bascule avec endurance (épuisement → bloqué jusqu'à 30 %), saut (tolérance de bord 0,12 s, mémoire d'appui 0,15 s), gravité, pentes ≤ 46°, marches ≤ 35 cm (montée automatique + lissage visuel), esquive en roulade guidée par la courbe root-motion du clip, actions verrouillantes (interaction).
- Anti-glissement : clips sur place dont la cadence suit vitesse réelle / vitesse native mesurée (marche 0,975, course 5,357, sprint 8,25 m/s).
- Animations (`actors/character_animator.gd`, données `data/animations.json`) : repos + 2 variantes de repos, marche, course, sprint, impulsion, chute, réception, roulade, interaction, ramassage, ouverture de coffre ; fondus ; couche haut du corps (OneShot filtré) prête pour combat/sorts/outils.
- Caméra (`actors/camera/third_person_camera.gd`) : rotation libre, zoom 1,6–7,5 m, suivi lissé sur position interpolée, anti-traversée par lancer de sphère (rentre instantanément, ressort à 4 m/s), sensibilité `Settings.camera_sensitivity`.
- Tactile (`ui/hud/`) : joystick flottant natif Godot 4.7 (`VirtualJoystick`), rotation caméra au doigt, pincement-zoom, boutons saut/esquive/sprint (jauge)/interaction (contextuelle + texte), icônes vectorielles originales, multi-doigts par index, mise en page ancrée. Clavier/souris/manette en parallèle.
- Architecture RPG : `StatsComponent` (santé/endurance/mana, modificateurs par source), `EquipmentComponent` (emplacements par ID, tenue changée à chaud sans couper l'animation), `InteractionComponent` + `Interactable`, sockets main droite/gauche/dos/tête, intention de mouvement séparée de l'entrée (IA et réseau futurs), `get_state()/apply_state()`.
- Sauvegarde : position, orientation, endurance/santé, tenue, apparence via `EventBus.save_preparing` ; correction REVIEW étape 1 faite (rotation `.bak` vérifiée, sauvegarde précédente conservée/restaurée en cas d'échec).
- Terrain d'essai `scenes/test/movement_lab.tscn` (menu titre, versions de test uniquement) : pentes 15–55°, escaliers 15–45 cm, blocs 0,5–1,4 m, mur, piliers, tunnel bas, coffre et tonneau interactifs, grille 1 m.

**Tests exécutés (Godot 4.7.2 Linux, sans téléphone)**
- `tools/test_foundations.gd` : 59/59 (56 de l'étape 1 + 3 sur la rotation `.bak`).
- `tools/test_player.gd` : 69/69. Mesures : marche 0,90 m/s, course 5,36, sprint 8,25 ; pied d'appui médian 0,060 / 0,873 / 1,272 m/s contre 0,064 / 0,989 / 0,937 dans le clip root-motion d'origine (écart sprint +4,1 % de la vitesse) ; saut 1,16 m ; esquive 4,80 m ; pentes 15–45° gravies, 55° bloquée ; marches 15/25/35 cm gravies, 45 cm bloquée ; blocs 0,5/1,0 m atteints, 1,4 m non ; mur sans pénétration ; caméra 1,52 m sous plafond puis retour ; 3 doigts simultanés (joystick + caméra + saut) et pincement ; coffre ; tenue ; sauvegarde/reprise. CPU du joueur 110–230 µs par tick sur ce serveur.
- Existants : `smoke_prefabs.gd` 14 scènes, `test_inventory_ui.gd`, `validate_town.py`, simulation Python 7 tests : tous verts.
- Captures réelles (Xvfb, rendu Mobile Vulkan logiciel) : face/profil/dos, marche, course, sprint, saut, roulade, rôdeur, tunnel, HUD + coffre, escalier, écran de jeu. Regardées une par une ; défauts corrigés : pose en T au départ, peau bleue (bug de matériau), torse traversant la chemise, jour au col, cheveux gris, barres d'endurance mal remplies.

**Non testé / limites**
- Aucun appareil Android : FPS, tenue thermique et ergonomie au pouce non mesurés (le rendu logiciel du serveur donne ~10 i/s, sans valeur). Mesure prévue au jalon 5 avec `PerfMonitor` (journal CSV).
- Pas de retargeting BoneMap : inutile tant que corps et animations partagent le même squelette (écart documenté vis-à-vis de docs/ANIMATION_SYSTEM.md ; à faire pour tout rig alternatif).
- Pas de démarrage/arrêt ni de virage sur place animés (UAL n'en fournit pas) ; IK des pieds non activée sur pentes.
- Éclairage du terrain d'essai non calibré (personnage un peu sombre à contre-jour) : calibrage à l'étape 3.
- Teinte de peau unique (texture « Dark » des deux packs) ; le choix de carnation demandera des textures assorties.
- Le message « Interpolated Camera3D triggered from outside physics process » apparaît en test (avertissement Godot, sans effet visible).

**Prochaine étape (3, après validation)** : région de référence — bourg, forêt, donjon depuis le plan JSON et les prefabs inspectés ; personnage déjà prêt à y être placé.

## Étape 1 — Fondations · validée par ChatGPT (REVIEW.md)
Socle Godot 4.7.2, 6 autoloads (`core/`), registre de données par IDs (`data/registry.json`), sauvegarde versionnée (SHA-256, écriture atomique, `.bak`, migrations), scènes boot → titre → monde, thème UI unique, polices OFL, fiche `docs/ART_DIRECTION.md`.

## Architecture (fichiers clés)
- `core/` : `event_bus`, `settings_service`, `game_data`, `save_service`, `scene_router`, `perf_monitor`, `input_actions`.
- `data/` : `registry.json` (11 tables), `items`, `actors`, `outfits`, `hairstyles`, `animations`, `animation_libraries`, `npc_roles`, `regions`.
- `actors/` : `character_motor` (commun joueur/PNJ), `character_visual`, `character_animator`, `player/player`, `camera/`, `components/` (stats, équipement, interaction).
- `scenes/` : `boot`, `menu/title_screen`, `world/world_root`, `test/movement_lab`.
- `ui/` : `theme/eternal_theme`, `hud/touch_controls`, `hud/touch_button`, `icons/*.svg`.
- `tools/` : `build_characters.py`, `test_foundations.gd`, `test_player.gd`, `capture_foundations.gd`, `capture_player.gd` + outils existants.
