# ETERNAL — inventaire des assets

Mis à jour à chaque étape. Niveaux d'intégration : **importé** (Godot l'importe sans erreur) · **testé** (vérifié visuellement par capture) · **intégré** (utilisé en jeu, couvert par un test). Rien de `quarantine/` n'est utilisé par le jeu ; Godot l'ignore (`.gdignore`).

## Utilisés en jeu (branche `dev`)

| Dossier | Contenu | Source / licence | État |
|---|---|---|---|
| `assets/characters/eternal/` | 14 GLB : tenues paysan et rôdeur (H/F), corps visible par tenue, 6 coiffures/barbe ; textures 2K/1K | Dérivés par `tools/build_characters.py` de Quaternius Universal Base Characters + Modular Character Outfits Fantasy (CC0) ; rapport `build_report.json` | **intégré** (joueur homme paysan/rôdeur, tests 69/69) ; modèles femme importés sans erreur, non vérifiés visuellement, pas encore en jeu |
| `assets/animations/ual1`, `ual2` | 2 × 43 clips (sur place + root-motion), importés en bibliothèques d'animation | Quaternius Universal Animation Library 1 et 2 (CC0, `License.txt`) | **intégré** : 13 clips utilisés (`data/animations.json`), courbe root-motion de la roulade |
| `assets/fonts/` | Cinzel, Noto Sans (sous-ensemble latin) | Google Fonts, OFL 1.1 (`SOURCE.json`) | **intégré** |
| `ui/icons/` | 4 icônes de contrôle (saut, sprint, esquive, interaction) | Originales ETERNAL | **intégré** |
| `assets/shaders/` | `terrain_mobile` (sol provisoire), `prototype_grid` (terrain d'essai) ; `water_mobile`, `foliage_wind`, `portal_mobile` | Code original | 2 **intégrés**, 3 compilés seulement |
| `assets/props/` | 94 modèles d'objets (coffre et tonneau utilisés) | Quaternius, licence `License_Standard.txt` (CC0) | 2 **intégrés** (terrain d'essai), reste importé |
| `data/items.json` + `assets/ui/eternal_items/` | 56 objets, 56 vignettes 512 px rendues depuis les modèles | Rendus originaux (`tools/render_item_icons.gd`) | importé, aperçu d'inventaire testé ; pas encore en jeu |

## Importés, pas encore utilisés en jeu

| Dossier | Contenu | Source / licence | Prévu |
|---|---|---|---|
| `assets/architecture/` | 176 modèles Medieval Village MegaKit | Quaternius (CC0) | Étape 3 (14 prefabs brouillons dans `world/prefabs_draft/`) |
| `assets/nature/` | 68 modèles de nature | Quaternius (CC0) | Étape 3 |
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
| `environment` | Château, donjons Quaternius A/B, mini-donjon | À inspecter pour l'étape 3 (donjon) |
| `props` | Cultures, nourriture, objets RPG (408 modèles) | Doublons possibles avec `assets/props` |
| `ui_reference` | Anciens packs d'interface | Référence uniquement (pas de KayKit, pas de pixel art) |

## Règles
- Une seule famille de personnages (Quaternius, squelette 65 os commun aux animations UAL). Aucun KayKit.
- Nouveau pack seulement pour combler un manque documenté ; licence et source notées ici et dans un `SOURCE.json`.
- Les sources brutes ne sont jamais modifiées : toute optimisation passe par un outil reproductible dans `tools/`.
