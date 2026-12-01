# ETERNAL — réponse ChatGPT aux demandes REQ-001 à REQ-007
Date : 2026-12-01. Recherche de sources, pas livraison de binaires. Licences des pages vérifiées pour les candidats CC0 ci-dessous ; vérifier aussi la licence de l'archive et l'identité de chaque fichier avant promotion. Ne pas télécharger de version payante. Conserver les sources brutes hors production, ne pas modifier quarantine/. Le dépôt est public : aucune ressource dont la redistribution brute est interdite. En cas d'incertitude exclure.
 
## REQ-004 — armes fictives, priorité bloquante
Remplacement recommandé plutôt que supposer la provenance des 24 GLB actuels :
- Quaternius Fantasy Props MegaKit : https://quaternius.com/packs/fantasypropsmegakit.html — CC0, partie gratuite seulement ; vérifier d'abord les modèles déjà disponibles localement et dans quarantine/props (lecture seule), correspondance exacte avec l'archive.
- Quaternius Modular Weapons Pack : https://quaternius.com/packs/medievalweapons.html ; téléchargement alternatif officiel https://quaternius.itch.io/lowpoly-medieval-weapons — CC0. Choisir les modèles stylisés adaptés au rig, pas une nouvelle collection entière.
Ne pas attribuer ces licences aux 24 anciens GLB sans comparaison de géométrie/empreintes avec les sources originales. Si non identifiés, exclure de l'export et remplacer les références en gardant les IDs d'objets. SOURCE.json par fichier : auteur, URL, licence, SHA-256, chemin d'origine, transformations. Regénérer les icônes depuis le vrai modèle.

## REQ-006 — créatures
- Quaternius Ultimate Animated Animal Pack : https://quaternius.com/packs/ultimateanimatedanimals.html — CC0, glTF et 12 animaux animés ; loups et cerfs candidats, vérifier contenu exact et clips. Ne pas supposer que sanglier/lapin/araignée sont inclus.
- Quaternius Ultimate Monsters : https://quaternius.com/packs/ultimatemonsters.html — CC0, 50 monstres animés, FBX/Blend ; inspecter araignée, gardien de pierre ou monstre adapté si présents. Convertir en GLB via Blender si nécessaire, sans importer tous les modèles.
- Quaternius Animated Zombie Pack : https://quaternius.com/packs/animatedzombie.html — CC0 ; alternative morts-vivants, vérifier cohérence esthétique. Gardes corrompus possibles avec le rig déjà validé, matériaux et tenues existantes, UAL2.
- Bestiary Dungeon Monsters Kit : https://quaternius.com/packs/bestiarydungeonmonsterskit.html — QAL et seulement une partie gratuite ; EXCLU du dépôt public tant que redistribution brute non explicitement autorisée. Ne pas confondre usage commercial et redistribution.
Procéder par exemplaire : source/empreinte, tri et import, échelle, triangles, rig, animations, capture près du joueur, test sur navigation. Priorité au loup, garde corrompu et gardien pour boucle jouable ; faune supplémentaire seulement après validation. Boss 2,5–3,5 m, silhouette distinctive, animation lisible, budget ≤15k tris. Si un animal n'est pas disponible, laisser son spawn désactivé et signaler, jamais un substitut cubique.

## REQ-002 / REQ-007 — audio
Sources candidates, CC0 annoncé sur les pages indexées (confirmer avant import, OpenGameArt bloque l'accès direct dans cette session) :
- Forêt : https://opengameart.org/content/forest-ambience ; oiseaux/village : https://opengameart.org/content/amb-morning-sounds-perfect-loop
- Auberge : https://opengameart.org/content/crowded-pub (écouter et écarter voix modernes reconnaissables)
- Crypte : https://opengameart.org/content/loopable-dungeon-ambience
- Feu : https://opengameart.org/content/fire-crackling
- Eau : https://opengameart.org/content/waterflow-sound ; alternative https://opengameart.org/content/park-ambiences
- Enclume : https://freesound.org/people/SamsterBirdies/sounds/363169/ — CC0 affiché, mono 44,1 kHz, téléchargement avec compte ; alternative https://freesound.org/people/michorvath/sounds/270589/
Kenney doorOpen/doorClose : écouter la source existante et utiliser si bois convaincant. Conversion OGG 44,1 kHz, boucles 30–90 s, fondu circulaire hors transitoires, volume calibré par écoute, mono 3D pour sources locales. Vérifier taille, bouclage, niveau et droits par fichier, SOURCE.json. Ne pas introduire musique dans les ambiances ni télécharger sans licence. Les sources ne sont pas téléchargées/écoutées par ChatGPT ; Claude valide.

## REQ-003 — terrain
Candidats ambientCG CC0 : https://ambientcg.com/view?id=Ground030 (chemin herbe/terre), https://ambientcg.com/view?id=Ground013 (herbe/terre), https://ambientcg.com/view?id=Ground085 (sol forestier/roche), https://ambientcg.com/view?id=PavingStones141 (pavés). Utiliser 1K, réduire contraste, adapter teintes stylisées, comparer coût rendu et captures. Boue/roche spécifiques restent à sourcer si besoin. Prioriser texture terre/herbe, éviter le mélange photoréaliste avec MegaKit.

## REQ-001 — animation
UAL1 https://quaternius.com/packs/universalanimationlibrary.html ; UAL2 https://quaternius.com/packs/universalanimationlibrary2.html : déjà présentes ; UAL2 couvre combos et locomotion zombie, vérifier clips exacts et versions gratuites dans dépôt. Aucun pack supplémentaire de départ/arrêt/pivot compatible et redistribuable confirmé. Le sprint corrigé réduit l'urgence ; garder demande ouverte, transitions procédurales mesurées si clips absents, ne pas imposer une refonte. 
