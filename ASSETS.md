# ETERNAL — inventaire des assets

Mis à jour à chaque étape. Niveaux d'intégration : **importé** (Godot l'importe sans erreur) · **testé** (vérifié visuellement par capture) · **intégré** (utilisé en jeu, couvert par un test). Rien de `quarantine/` n'est utilisé par le jeu ; Godot l'ignore (`.gdignore`).

## Utilisés en jeu (branche `dev`)

| Dossier | Contenu | Source / licence | État |
|---|---|---|---|
| `assets/characters/eternal/` | 14 GLB : tenues paysan et rôdeur (H/F), corps visible par tenue, 6 coiffures/barbe ; textures 2K/1K | Dérivés par `tools/build_characters.py` de Quaternius Universal Base Characters + Modular Character Outfits Fantasy (CC0) ; rapport `build_report.json` | **intégré** : joueur (tests 72/72) et PNJ villageois homme/femme (`data/actors.json`, test région, captures) |
| `assets/animations/ual1`, `ual2` | 2 × 43 clips (sur place + root-motion), importés en bibliothèques d'animation | Quaternius Universal Animation Library 1 et 2 (CC0, `License.txt`) | **intégré** : 13 clips utilisés (`data/animations.json`), courbe root-motion de la roulade |
| `assets/fonts/` | Cinzel, Noto Sans (sous-ensemble latin) | Google Fonts, OFL 1.1 (`SOURCE.json`) | **intégré** |
| `ui/icons/` | 4 icônes de contrôle (saut, sprint, esquive, interaction) | Originales ETERNAL | **intégré** |
| `assets/shaders/` | `terrain_region`, `water_mobile`, `foliage_wind`, `megakit_array`, `torch_flame`, `prototype_grid`, `fx_additive`, `telegraph`, `rune_circle` ; `portal_mobile` | Code original | **intégrés** sauf `portal_mobile` |
| `assets/architecture/array/` | 3 bandes (albédo 1024, normales 1024, ORM 512) × 13 couches + `layers.json` + matériau | Dérivées des textures MegaKit (CC0) par `tools/build_material_array.gd` ; sources intactes | **intégré** (bâtiments et décors fusionnés) |
| `assets/audio/music`, `assets/audio/impacts` | 5 musiques, pas Kenney | voir plus bas | **intégrés** : musique du bourg et de la crypte, pas herbe/pierre/bois |
| `world/prefabs/` | 14 bâtiments `.scn` (coque, intérieur, HLOD, collisions, points) | `tools/build_prefabs.gd` depuis `specs_source.py` (MegaKit + props) | **intégré** (bourg) |
| `world/regions/bourg_reference/` | `overworld.scn`, `dungeon.scn`, plans sources, points d'activité, rapports | `tools/build_region.gd`, `tools/build_dungeon.gd` | **intégré**, test `test_region.gd` |
| `assets/props/` | 94 modèles d'objets | Quaternius, licence `License_Standard.txt` (CC0) | **intégrés** : mobilier des intérieurs, étals, accessoires du bourg et de la crypte (~45 modèles) |
| `data/items.json` + `assets/ui/eternal_items/` | 66 objets (56 IDs d'origine + 10), 66 vignettes rendues depuis les modèles 3D | Rendus originaux (`tools/render_item_icons.gd`, `tools/items_source.py`) | **intégré** : inventaire, boutiques, butin, HUD (tests RPG 86/86) |
| `assets/equipment/weapons/` | 24 armes GLB | Quaternius Modular Weapons Pack, CC0 — empreintes SHA-256 identiques au miroir `trebeljahr/quaternius-showcase` (`SOURCE.json`) | **intégré** : épées, haches, lances, boucliers en main (joueur et gardes) |
| `assets/creatures/` | loup, cerf, cerf mâle, araignée ; casques et épaulières (gardien) | Quaternius Ultimate Animated Animals, Easy Enemy, Knight (CC0, `SOURCE.json` par dossier ; sources publiques, rien de `quarantine/`) | **intégré** : créatures de la forêt, gardien |
| `assets/props/rpg/` | 8 objets (os, crâne, cristal, lingots…) | Quaternius Ultimate RPG Pack (CC0, `SOURCE.json`) | **intégré** : butin, salle du gardien |
| `assets/audio/sfx/`, `assets/audio/ambience/` | 14 sons d'action, 8 ambiances bouclées | Synthèse originale ETERNAL (`tools/synth_audio.py`, `SOURCE.json`) — en attendant des enregistrements CC0 (REQ-008) | **intégré** : combat, interface, ambiances spatialisées |
| `assets/ui/maps/` | vues de dessus bourg et crypte | Rendus originaux (`tools/bake_minimap.gd`) | **intégré** : mini-carte, carte |
| `ui/icons/` (ajouts) | attaque, lourde, garde, verrouillage, menu, sac, journal, carte, potion | Originales ETERNAL | **intégré** |
| `assets/ui/skills_draft/` | 18 icônes de compétences | Originales | **intégré** : 6 compétences jouables ; 12 pouvoirs exceptionnels prévus (étape 8) |

## Importés, pas encore utilisés en jeu

| Dossier | Contenu | Source / licence | Prévu |
|---|---|---|---|
| `assets/audio/` | 282 sons OGG (RPG, impacts, interface) + 5 musiques MP3 | Kenney (CC0) ; musiques OpenGameArt (CC0, `docs/MUSIC_IMPORT.json`, écoute à valider) | Étapes 3–4 |
| `assets/vfx/` | 195 textures de particules + 6 effets Godot | Kenney Particle Pack (CC0) ; scènes générées | Étape 4 |

## Quarantaine (`quarantine/`, exclue du jeu)

| Dossier | Contenu | Raison |
|---|---|---|
| `characters/universal_base`, `equipment/outfits` | Sources brutes des personnages | Lues en lecture seule par `build_characters.py`, jamais modifiées |
| `animations/kinemiq` | 36 animations sur un autre squelette | Retargeting et test requis |
| `animals`, `creatures` | 19 animaux, dragons, monstres | Proportions et rigs non validés |
| `environment` | Château, donjons Quaternius A/B, mini-donjon | Non utilisés : la crypte est faite en MegaKit (une seule famille d'architecture, rien de la quarantaine) |
| `props` | Cultures, nourriture, objets RPG (408 modèles) | Doublons possibles avec `assets/props` |
| `ui_reference` | Anciens packs d'interface | Référence uniquement (pas de KayKit, pas de pixel art) |

## Règles
- Une seule famille de personnages (Quaternius, squelette 65 os commun aux animations UAL). Aucun KayKit.
- Nouveau pack seulement pour combler un manque documenté ; licence et source notées ici et dans un `SOURCE.json`.
- Les sources brutes ne sont jamais modifiées : toute optimisation passe par un outil reproductible dans `tools/`.
