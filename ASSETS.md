# ETERNAL — inventaire des assets

Mis à jour à chaque étape. Niveaux d'intégration : **importé** (Godot l'importe sans erreur) · **testé** (vérifié visuellement par capture) · **intégré** (utilisé en jeu, couvert par un test). Rien de `quarantine/` n'est utilisé par le jeu ; Godot l'ignore (`.gdignore`).

## Utilisés en jeu (branche `dev`)

| Dossier | Contenu | Source / licence | État |
|---|---|---|---|
| `assets/characters/eternal/` | 14 GLB : tenues paysan et rôdeur (H/F), corps visible par tenue, 6 coiffures/barbe ; textures 2K/1K | Dérivés par `tools/build_characters.py` de Quaternius Universal Base Characters + Modular Character Outfits Fantasy (CC0) ; rapport `build_report.json` | **intégré** : joueur (tests 72/72) et PNJ villageois homme/femme (`data/actors.json`, test région, captures) |
| `assets/animations/ual1`, `ual2` | 2 × 43 clips (sur place + root-motion), importés en bibliothèques d'animation | Quaternius Universal Animation Library 1 et 2 (CC0, `License.txt`) | **intégré** : 13 clips utilisés (`data/animations.json`), courbe root-motion de la roulade |
| `assets/fonts/` | Cinzel, Noto Sans (sous-ensemble latin) | Google Fonts, OFL 1.1 (`SOURCE.json`) | **intégré** |
| `ui/icons/` | 4 icônes de contrôle (saut, sprint, esquive, interaction) | Originales ETERNAL | **intégré** |
| `assets/shaders/` | `terrain_region`, `water_mobile`, `foliage_wind` (texture d'origine + vent), `megakit_array`, `torch_flame`, `prototype_grid` ; `portal_mobile` | Code original | **intégrés** sauf `portal_mobile` |
| `assets/architecture/array/` | 3 bandes (albédo 1024, normales 1024, ORM 512) × 13 couches + `layers.json` + matériau | Dérivées des textures MegaKit (CC0) par `tools/build_material_array.gd` ; sources intactes | **intégré** (bâtiments et décors fusionnés) |
| `assets/audio/music`, `assets/audio/impacts` | 5 musiques, pas Kenney | voir plus bas | **intégrés** : musique du bourg et de la crypte, pas herbe/pierre/bois |
| `world/prefabs/` | 14 bâtiments `.scn` (coque, intérieur, HLOD, collisions, points) | `tools/build_prefabs.gd` depuis `specs_source.py` (MegaKit + props) | **intégré** (bourg) |
| `world/regions/bourg_reference/` | `overworld.scn`, `dungeon.scn`, plans sources, points d'activité, rapports | `tools/build_region.gd`, `tools/build_dungeon.gd` | **intégré**, test `test_region.gd` |
| `assets/props/` | 94 modèles d'objets | Quaternius, licence `License_Standard.txt` (CC0) | **intégrés** : mobilier des intérieurs, étals, accessoires du bourg et de la crypte (~45 modèles) |
| `data/items.json` + `assets/ui/eternal_items/` | 56 objets, 56 vignettes 512 px rendues depuis les modèles | Rendus originaux (`tools/render_item_icons.gd`) | importé, aperçu d'inventaire testé ; pas encore en jeu |

## Importés, pas encore utilisés en jeu

| Dossier | Contenu | Source / licence | Prévu |
|---|---|---|---|
| `assets/equipment/weapons/` | 24 armes GLB | Source non documentée dans le dépôt : **à préciser avant intégration** | Étape 4 (sockets de main déjà prêts) |
| `assets/audio/` | 282 sons OGG (RPG, impacts, interface) + 5 musiques MP3 | Kenney (CC0) ; musiques OpenGameArt (CC0, `docs/MUSIC_IMPORT.json`, écoute à valider) | Étapes 3–4 |
| `assets/vfx/` | 195 textures de particules + 6 effets Godot | Kenney Particle Pack (CC0) ; scènes générées | Étape 4 |
| `assets/ui/skills_draft/` | 18 icônes de compétences SVG | Originales, brouillons | Étape 4 |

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
