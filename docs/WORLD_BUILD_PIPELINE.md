# Construire le monde une fois, le réutiliser partout
Le plan de référence est un blocage logique 160 × 132 m, 16 parcelles, 6 axes connectés et une place centrale. Il ne prétend pas être une ville finale. Le script Godot n'a pas encore été exécuté dans un vrai projet.
## Contrat des prefabs
Chaque bâtiment est une scène .tscn autonome, racine Node3D au centre du sol, façade vers +Z, unités mètres. Créer d'abord les maisons types, forge, taverne, guilde, écurie, boutiques et entrepôt à partir du pack unique Medieval Village MegaKit. Mesurer les modules importés, les assembler une fois, vérifier le gabarit maximum 16 × 14 m pour ce plan, puis enregistrer les scènes sous world/prefabs/<prefab>.tscn. Les parcelles ne sont pas une mesure de la taille réelle des modèles.
Chaque prefab fournit collision, entrée, points d'interaction, sièges/lits/postes de travail, emplacements de PNJ, sockets mobilier, LOD si utile et variante matériaux contrôlée. Pas de placement de murs à la main à chaque nouvelle ville.
## Routine Claude
1. Ouvrir world/plans/reference_town.json et world/plans/reference_town.svg; ne pas générer une carte improvisée.
2. Exécuter python3 tools/validate_town.py; corriger les erreurs avant Godot.
3. Copier world/ dans le futur projet Godot; exécuter world/build_reference_town.gd comme EditorScript. Il crée une nouvelle scène, refuse l'écrasement et matérialise les prefabs manquants par des volumes de blocage. Ne jamais livrer ces volumes comme bâtiments finaux.
4. Construire et calibrer les prefabs manquants; régénérer uniquement après sauvegarde de la scène précédente. Conserver les ID stables.
5. Contrôler la ville avec caméra joueur, vue aérienne et captures de chaque rue; vérifier collisions, seuils, échelle, intersections, navigation et éclairage, puis bake navmesh et tests de parcours. Le validateur 2D ne vérifie pas ces points.
6. Geler une version validée de la ville de référence; pour chaque village futur, réutiliser les prefabs et modifier un plan JSON. Ne pas modifier le pack brut ni les scènes validées pour une correction locale.
## Monde performant
Assembler des quartiers à la main à partir de plans, streaming par zones, LOD, MultiMesh pour végétation, occlusion/visibilité, collisions simples. PNJ éloignés simulés par états; points d'activité stables. Un seul terrain de référence avant extension.
