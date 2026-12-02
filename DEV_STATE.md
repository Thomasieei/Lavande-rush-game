# ETERNAL — état réel du développement

Dépôt : https://github.com/Thomasieei/Lavande-rush-game · branche de jeu : `dev` (`main` = ressources et directives, jamais écrasé).
Moteur : Godot 4.7.2 · rendu Mobile (Vulkan) + repli Compatibilité (OpenGL) · Android paysage.

## Étape 4 — Boucle RPG jouable de bout en bout · état : prête à relire (2026-12-02)

**Parcours complet validé en jeu** (`tools/test_journey.gd`, 27/27) : un pilote qui n'utilise que les commandes du joueur (déplacement, attaque, esquive, garde, verrouillage, potion, compétences, interaction) et les boutons des écrans — aucune téléportation, aucun objet ni XP donné par le test. Écran titre → Nouvelle partie → bourg → Aldra (inscription, épée et bouclier) → inventaire (équiper) → Mireille → cueillette en forêt → loups → remise des quêtes → chasse jusqu'au niveau 4 et achat de potions → crypte (gardes, morts-vivants) → gardien (2 phases) → butin (clé, couronne) → coffre → retour au jour → récompense d'Aldra → sauvegarde → « Continuer » → état identique. Durée de jeu mesurée : 2 678 et 3 025 s sur deux passes ; le pilote a eu besoin de 12 à 13 tentatives contre le gardien (sa stratégie reste simple : un joueur humain esquive mieux).

**Blocage du chargement (titre → monde) : résolu.** Diagnostic séparé par processus (`tools/diag_load.gd`) : synchrone, fil, sous-fils chargent tous la scène en ≈250 ms en temps réel. L'échec à 0 % n'apparaissait qu'avec `--fixed-fps` (les images défilent sans temps réel, le fil de chargement n'avait pas le temps de progresser avant l'abandon du test). Durcissement selon les recommandations : requête active réutilisée (jamais doublée), scène nulle/`change_scene_to_packed` contrôlés, échec visible sur l'écran titre avec nouvel essai, doubles appuis ignorés. Nouveau `tools/test_title_flow.gd` (10/10, temps réel, sans préchargement) : boot → titre → slot → monde, retour → Continuer, doubles appuis, échec simulé puis nouvel essai.

**Combat** : combos légers (3 coups) et attaque lourde, esquive avec invulnérabilité 0,05–0,42 s, parade 0,2 s et riposte, garde au bouclier, verrouillage, compétences (ruée, protection, soin, flamme) avec mana/endurance et recharges, réactions et interruptions, temps d'arrêt, VFX/SFX. Impacts calés sur les clips (fenêtres mesurées), aucun dégât hors portée ni dans le dos (tests). Ajouts de cette session : protection anti-enchaînement d'étourdissements (1,1 s), sortie de réaction par roulade après 0,28 s, **télégraphes réels** (la préparation ralentit pour que l'impact tombe à la fin du cercle au sol : auparavant le coup frappait avant la fin de l'annonce), mort → réapparition au point sûr en pleine santé, 10 % des pièces perdues (max 200), aucun objet perdu.

**Créatures** : loup (territorial, meute), araignée (agressive), cerf (passif), cerf mâle (défensif), mort-vivant, garde corrompu (bloque), chacun avec stats, détection, navigation, réactions, récompenses. Équilibrage mesuré par le pilote : meute de la lisière ramenée à 3 loups (dégâts 5) — à 4 loups de 7 un niveau 1 mourait 11 fois.

**Gardien de la crypte** : 500 PV, super-armure, combo 4 coups (réactions légères), coup au sol télégraphié, charge, phase 2 à 50 % (rugissement, aura et cercle runique rouges, invocation de 2 morts-vivants, onde de choc), ouvertures lisibles de 2,3 s (3,3 s après le coup au sol). Apparition déplacée au centre de l'arène (elle était sur le bord de l'estrade). Butin unique (clé d'or, couronne) puis coffre : épée dorée, anneau du gardien, lingots, écu, 180 pièces.

**Progression, inventaire, économie** : 66 objets (56 IDs d'origine conservés + 10), 18 compétences (6 utilisables, 12 pouvoirs exceptionnels prévus pour l'étape 8, jamais distribués), niveaux 1–10, 40 emplacements, équipement visible, rareté, comparaison, tri, consommables, 4 marchands, rachat à 40 %, objets de quête invendables, 5 quêtes, journal.

**Graphismes (sans reconstruire la région : outils `build_region` / `build_dungeon` relancés)** : marché garni (marchandises empilées, sacs, enseignes, tonneaux entre les étals), fontaine sans arbre (vasque, colonne, jet d'eau), sol varié (herbe sèche, mousse, terre usée, litière), relief lointain adouci et lisières sud/ouest, sous-bois 2–4 éléments par arbre, végétation des cours jamais dans les murs, troncs et feuillages tramés près de la caméra, lumière d'appoint des personnages, salle du gardien (cercle runique, braseros allumés, ossements, chaînes), guérisseuse accessible (son point de travail était dans une maison fermée : déplacé devant son étal de potions ; test d'accessibilité de tous les PNJ ajouté).

**Interface Android** : portrait réel, barres nommées, niveau et XP, pièces, mini-carte ronde réelle (sans shader), carte plein écran de toute la zone, suivi de quêtes, cadre de cible, barre du boss, nombres de dégâts, bannières en file, grappe de combat, compétences illustrées avec recharge, potion avec compteur, bouton contextuel. Joystick, caméra et boutons simultanés (multi-doigts, testés à l'étape 2).

**Performance (mesurée, gl_compatibility, captures 1280×720)** : l'interface passait de 127 à 26 appels de dessin (atlas d'icônes commun, boutons dessinés en un lot, bloc d'identité et mini-carte sans shader, redessin seulement si changement) ; personnages : cheveux/barbe masqués au-delà de 26 m, noms au-delà de 16 m. Totaux : marché 270 (379 avant), guilde 155, forêt 162, salle du gardien 168, entrée de crypte 36. Aucun FPS Android annoncé.

**Tests** : fondations 66/66, personnage 72/72, région 102/102 (240 d'origine), règles RPG et sécurité 86/86 (`tools/test_rpg.gd` : récompenses uniques, pas de duplication, commerce, sauvegarde en quête, reprise après interruption, mort, coffre rouvert, fenêtres d'impact, esquive, garde, parade, compétences, PNJ atteignables), titre 10/10, parcours 27/27, inventaire UI, prefabs 14/14, `validate_town.py`, simulation 7/7. Ajoutés à la CI.

**Captures inspectées** : `docs/captures/step4/` (18 vues : HUD, dialogue, combats, compétences, inventaire, boutique, journal, carte, crypte, gardien phases 1–2, trésor, marché, forêt, auberge, vue aérienne).

**Limites connues** : sons synthétisés (originaux) en attendant des enregistrements CC0 (REQ-008) ; textures de sol procédurales (REQ-003) ; morts-vivants = villageois teintés aux yeux lumineux (REQ-010) ; pas de clips de transition de locomotion (REQ-001). Pas d'APK (étape 5).

## Étape 3 — Première région vivante · revue ChatGPT faite (2026-12-01), corrections intégrées à l'étape 4

**Corrections de la revue étape 2**
- Sauvegarde : le dernier exemplaire valide est conservé même si le principal est corrompu ; chaque renommage est vérifié ; pannes simulées A–D dans `test_foundations.gd`.
- Glissement du sprint : 1,27 → 0,18 m/s médian (vitesses natives recalibrées sur l'appui réel du pied) ; inclinaison du corps en virage et à l'accélération.
- IK des pieds (`actors/components/foot_ik.gd`, TwoBoneIK3D) : pieds posés sur pentes et marches à l'arrêt et en marche lente, bassin abaissé.
- Caméra : interpolation physique désactivée sur le rig (avertissement supprimé), sphère déjà en chevauchement traitée, pivot protégé près des murs ; testée en intérieurs et couloirs réels.
- Personnages féminins vérifiés en capture (paysanne, rôdeuse) et utilisés comme PNJ ; intérieurs et crypte éclairés.

**Région de référence (`world/regions/bourg_reference/`)**
- Construite par outils reproductibles depuis le plan validé `world/plans/reference_town.json` (16 lots, IDs conservés) et `layout_source.py` (relief, chemins, ruisseau, étang, champs, forêts, repères, points) : `tools/build_prefabs.gd` → `tools/build_region.gd` → `overworld.scn` ; `tools/build_dungeon.gd` → `dungeon.scn`.
- Bourg : 16 bâtiments à fonction (auberge, guilde, forge, entrepôt, maisons, boulangerie, dispensaire, boutique, scribe, écurie, ferme, corps de garde) ; auberge, guilde, forge et boutique visitables (portes automatiques, intérieurs meublés et éclairés) ; place pavée avec fontaine, bancs et 4 étals ; parcelles aplanies, parvis de terre devant les façades, clôtures, potagers, arbres ; 4 portes de palissade.
- Environs : relief, ruisseau et pont, étang, champs, forêts (890 arbres, sous-bois, 8 100 touffes d'herbe et de fleurs qui bougent au vent), clairière aux pierres levées, porte de la crypte encastrée dans la falaise (torches allumées).
- Crypte (zone « dungeon ») : plan posé à la main `dungeon_layout.json` (cases de 2 m) en modules MegaKit — entrée et escalier de sortie vers le jour, couloirs, salle des piliers (embranchements), corps de garde et ossuaire (zones d'ennemis), escalier descendant, salle du gardien (estrade, bannières), salle du trésor (coffre de récompense), galerie de retour qui remonte à l'ossuaire (boucle). 548 cases, 56 lumières de torches sans ombre, flammes par shader.
- Points d'activité à IDs stables : 90 dans le bourg (`activity_points.json` : maison, travail, boutique, repos, discussion, entraînement, ressources, apparitions de créatures, apparitions du joueur, entrées) + 11 dans la crypte (`activity_points_crypte.json`) ; rondes et itinéraires en marqueurs.
- Navigation : maillages cuits (bourg 20 018 polygones, crypte 565) ; `actors/npc/npc_walker.gd` (même moteur, animations et IK que le joueur, passage par le milieu des portes, correction de blocage). Pas d'IA (étape 6).
- Exploration : changement de zone en fondu sans recharger le joueur (`zone_portal.gd`), zone et position enregistrées, reprise dans la bonne zone, limites infranchissables, retour au sol en cas de chute, vue raccourcie en intérieur (`interior_volume.gd`).
- Audio : musique par zone (bourg / crypte), pas selon le sol (herbe, pierre, bois).

**Optimisation (structure)**
- Bâtiments : coque et détails dans une seule surface grâce à un `Texture2DArray` des 13 textures MegaKit (`tools/build_material_array.gd`, shader `megakit_array`) : 2–3 surfaces par bâtiment au lieu de 11–20 ; version lointaine (HLOD) au-delà de 38 m en une surface de 2,5–7,6 k triangles ; LOD automatiques ; occulteurs.
- Décor fusionné par cellules (bourg 96 m, crypte 12 m pour ≤ 4 torches par maillage) ; végétation en MultiMesh par tuiles de 128 m avec portées de visibilité ; terrain en tuiles de 96 m avec LOD, sans ombre portée ; ombre du soleil orthogonale limitée à 50 m ; collisions simplifiées (boîtes, cylindres, enveloppes convexes des rochers).
- Compteurs Godot relevés pendant les captures (rendu Compatibilité logiciel du serveur, ombres comprises, **pas une mesure Android**) : crypte 38–84 appels de dessin / 16–150 k triangles ; forêt, champs, berge 71–164 / 120–230 k ; bourg 131–223 / 320–520 k. Au début de l'étape : 335–772 / 390–780 k.

**Tests exécutés (Godot 4.7.2 Linux, sans téléphone)**
- Nouveau `tools/test_region.gd` : **102/102** — lots et IDs du plan, IDs de points uniques et identiques à la scène, tous les points sur zone navigable, sol continu (1 044 rayons), bord infranchissable, chute → retour au sol, portes qui s'ouvrent, entrée dans l'auberge et la guilde, caméra 360° sans traverser les murs en intérieur et dans 4 couloirs de la crypte, 6 PNJ dans le bourg et 4 dans la crypte arrivés sans blocage durable (escaliers compris), porte → crypte → sortie, sauvegarde et reprise dans la crypte. Lancer avec `--fixed-fps 30`.
- `test_foundations.gd` 66/66 · `test_player.gd` 72/72 · `smoke_prefabs.gd` 14 scènes · `test_inventory_ui.gd` · `validate_town.py` · simulation Python 7 tests : tous verts.
- Captures réelles (23, regardées une par une) : `docs/captures/step3/` (+ `mesures_rendu.txt`). Défauts vus et corrigés : forêt absente (tampons MultiMesh vides), sol traversant les planchers, herbe devant les portes, joints de pavés, buisson rouge, arbre au milieu de la route, rochers à collision de 14 m bloquant la porte de la crypte, escaliers inversés, battants de porte dupliqués, intérieurs trop sombres.

**Limites connues**
- Budgets de `docs/ART_DIRECTION.md` (150 appels, 300 k triangles) dépassés dans les vues du bourg en rendu Compatibilité ; à mesurer sur téléphone avec le rendu Mobile (culling d'occlusion actif) au jalon 5, puis réglage par palier de qualité (densité d'herbe, portée des arbres, nombre de PNJ).
- Captures en rendu Compatibilité : le rendu Vulkan logiciel du serveur se fige sur ces scènes.
- Vue aérienne voilée par le brouillard de distance (réglé pour la hauteur du joueur).
- Pas encore de boucles d'ambiance (REQ-002) ni de créatures (REQ-006) ; le coffre de récompense est un point marqué, sans ouverture (étape 4).
- Kits de donjon Quaternius de `quarantine/` abandonnés : la crypte n'utilise que MegaKit et les accessoires déjà validés.

**Prochaine étape (4, après validation)** : boucle RPG (combat, ennemis aux points d'apparition, gardien, récompense, quêtes) dans cette région.


## Étape 2 — Personnage et commandes · revue ChatGPT faite, corrections intégrées à l'étape 3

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
