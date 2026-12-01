# ETERNAL — fiche de direction

**Promesse** : un monde médiéval-fantastique qui vit même en l'absence du joueur. On commence habitant ordinaire ; on devient ce que l'on choisit.

**Ton visuel** : fantasy médiévale stylisée et mature. Formes lisibles et généreuses (Quaternius : Medieval Village MegaKit pour l'architecture, une seule famille de personnages), couleurs naturelles légèrement désaturées, lumière chaude du soleil contre ombres bleutées. Pas de pixel art, pas de KayKit, pas de néon.

**Interface** (`ui/theme/eternal_theme.gd`, source unique) : charbon `#111820`, panneaux `#202a35`, filets `#465260`, bronze `#d5be8c`. Titres en Cinzel, texte en Noto Sans. Zones tactiles ≥ 56 px à 720 p, paysage uniquement, contraste élevé, informations riches plutôt que pictogrammes vides.

**Caméra et lumière** : troisième personne, environ 60° de champ, ciel procédural, brouillard d'horizon qui fond le lointain, tonemap AgX, glow discret. Une seule lumière directionnelle à ombres (2 cascades) ; lumières locales rares et sans ombre.

**Rendu Android** : moteur Mobile (Vulkan), repli Compatibilité (OpenGL) automatique. Textures ETC2/ASTC, LOD automatique, culling d'occlusion, MultiMesh pour la végétation, physique Jolt à 30 Hz interpolée.

**Budgets de départ** (à mesurer sur appareil, pas des résultats) : 30 FPS stables minimum en palier Moyen, 60 visés en Haut ; moins de 150 draw calls et 300 000 triangles visibles ; moins de 40 PNJ animés complets à l'écran, les autres simulés par états ; RAM du jeu sous 1,2 Go.

**Règle d'or** : chaque élément visible est posé à la main, vérifié par capture à hauteur de joueur, puis mesuré sur Android.
