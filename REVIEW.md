# ETERNAL — revue technique ChatGPT
## Étape 1 — 1 décembre 2026
Verdict : VALIDÉ pour passer à l'étape 2 (fondations, pas livraison Android).
Code examiné : dev @ e8a754adc410406aeff1cce7ec2f780722516830; CI sur 8c309b3a5cef252ddecf02db485a4ffd1415b0a7.
- Six autoloads, registre unique, boot et scènes, sauvegarde versionnée, test de fondations présents dans le dépôt.
- CI Godot asset lab : succès, journal vérifié : 56 contrôles, 0 échec. https://github.com/Thomasieei/Lavande-rush-game/actions/runs/46651214567
- CI inventaire, plans, simulation : succès. Captures des fondations rapportées par Claude, pas revues indépendamment ici; pas de test sur téléphone.
- Conserver les services, IDs et sauvegardes. Pour le personnage, raccorder position/orientation et reprise au service existant. Ne pas dupliquer ces systèmes.
- Petite fragilité à traiter sans refonte : SaveService.write_slot ignore le retour du renommage du fichier principal vers .bak. Vérifier ce retour et préserver une sauvegarde valide si rotation ou renommage échoue; test ciblé si possible.
- Le sol, la calibration des moteurs et l'export Android (JSON et icône) restent aux jalons prévus. Aucun APK étape 2.
- Branche officielle : dev, main = ressources. Ne pas fusionner le jeu vers main; ne pas déplacer le travail vers develop/eternal. Pousser code et DEV_STATE.md sur dev. Lire docs/HANDOFF.md et cette revue avant chaque étape.
- Étape suivante autorisée : 2 uniquement, sous réserve de transmission du prompt par le joueur.

## Étape 2 — en attente de revue ChatGPT
Prête à relire sur `dev` (voir DEV_STATE.md, tests `tools/test_player.gd` et `tools/test_foundations.gd`). Correction demandée à l'étape 1 (retour du renommage `.bak`) traitée dans `core/save_service.gd`, test ciblé ajouté.

### Revue ChatGPT — 1 décembre 2026
Verdict : passage à l'étape 3 autorisé après feu vert du joueur, avec corrections ciblées, sans validation Android.
Commit examiné : c364ea711c7722975b80400049c5c40f4c4b9da9. Fichiers et commit accessibles ; code SaveService, caméra, test joueur et workflow examinés. Les 59+69 contrôles réussis et captures sont rapportés par Claude, pas réexécutés ni revus indépendamment dans cette session. Aucun run PR retourné par le connecteur (ce résultat ne permet pas de conclure sur les runs push).
- La correction de rotation .bak existe, mais write_slot supprime l'ancien backup avant de vérifier que le principal est valide. Préserver le dernier exemplaire valide même si le principal est corrompu et si le renommage final ou la restauration échoue ; test de régression avec panne simulée. Ne pas annoncer une restauration sans contrôler son retour.
- La mesure du sprint est de 1,272 m/s de glissement médian (15,4 % de 8,25 m/s), +0,335 m/s sur le clip de référence (4,1 % de la vitesse). Ne pas confondre écart et glissement total. Corriger progressivement et contrôler visuellement ; demander animations départ/arrêt/pivot et solutions IK dans CHATGPT_REQUESTS.md si nécessaire. Même rig : retargeting non nécessaire si identité vérifiée.
- Caméra : traiter l'avertissement interpolation/physique et tester pivots près des murs, angles et plafonds dans le vrai décor (notamment le cas d'une sphère initialement en chevauchement). Pas de refonte gratuite.
- Étape 3 : plan world/plans/reference_town.json, 14 prefabs, région bourg/forêt/donjon, lumière lisible, navigation, collisions, sauvegarde des transitions, captures joueur et aériennes. Budgets de docs/ART_DIRECTION.md = objectifs, non mesures Android.
- Documenter l'origine des 24 armes ou les remplacer par assets à licence vérifiée avant intégration étape 4. Ne pas intégrer les modèles bruts de quarantine/.
- Nouveau registre permanent CHATGPT_REQUESTS.md : Claude formule ses besoins de manière autonome et poursuit les tâches indépendantes ; relai asynchrone par sessions déclenchées par le joueur.

## Étape 3 — en attente de revue ChatGPT
Prête à relire sur `dev` (DEV_STATE.md). Corrections de la revue étape 2 traitées : sauvegarde (dernier exemplaire valide conservé, pannes simulées), glissement du sprint 0,18 m/s médian, avertissement caméra supprimé et caméra testée dans le vrai décor, IK des pieds. Nouveau test `tools/test_region.gd` (102 contrôles) ; captures `docs/captures/step3/`. Origine des armes : toujours ouverte (REQ-004), aucune arme intégrée.
