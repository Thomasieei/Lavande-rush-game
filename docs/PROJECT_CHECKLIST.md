# ETERNAL — Audit et feuille de route
Audit du 2026-12-01, commit 658c4d3e799ee18c0baaa9a64e342a943748d70a.
## État vérifié
- 805 fichiers Git avant cet audit. 176 modèles architecture, 68 nature, 94 objets = 338 modèles de décor.
- Sword_Bronze, Shield_Wooden, Axe_Bronze, Pickaxe_Bronze; mobilier, établi, enclume, potions, étals.
- Aucun personnage jouable, armure, monstre ou boss confirmé dans assets actifs. 12 animaux non validés en quarantaine.
- UAL1/2: 43 entrées chacune, dont A_TPose commune. 84 entrées animées hors pose, variantes root motion non comptées deux fois; certaines hors thème. KinemIQ: 35 mouvements candidats isolés, sans déduplication inter-packs.
- Aucun projet Godot, carte assemblée, code gameplay, serveur ou APK dans ce dépôt. Pas de test Android.
## Checklist
- [ ] P0 Personnages: famille unique Fantasy Races, rig, variations, vêtements, visages.
- [ ] P0 Equipement: armes, armures cohérentes, sockets, skinning, échelle et clipping.
- [ ] P0 Ennemis: humanoïdes, monstres et boss animés; validation visuelle obligatoire.
- [ ] P0 Cartographie: kit modulaire préassemblé, règles de placement, ville/forêt/donjon de référence; voir WORLD_BUILD_PIPELINE.md.
- [ ] P0 Terrain, matériaux, ciel, eau, routes, grottes, ruines et fortifications.
- [ ] P0 Animations: retargeting, latéral/arrière, transitions, arc, métiers, sommeil, montures, créatures; contrôler doublons.
- [ ] P0 Gameplay: caméra, commandes tactiles, déplacement, navigation, combat RPG fictif, inventaire, équipement, interactions, sauvegardes.
- [ ] P0 IA: simulation persistante, besoins, objectifs, mémoire, relations; comportement local via machines à états, utility AI, navigation et budgets CPU; créatures et boss distincts.
- [ ] P0 Serveur: authentification, autorité, stockage, transactions, synchronisation, reprise hors ligne, tests de charge; limites offre gratuite à vérifier.
- [ ] P0 VFX: magie, impacts, portails, eau, feu, météo, jour/nuit, shaders adaptés Android; voir VFX_PIPELINE.md.
- [ ] P1 Audio/UI: interface Android, icônes, sons, musique.
- [ ] P1 Faune: proportions crédibles, locomotion et rendu validés avant intégration.
- [ ] P1 Monde étendu: régions, villages, factions, économie et donjons variés.
- [ ] P2 Expansion: 100 armes, 20 ensembles d'armures, 30 espèces de monstres, 10 boss (cibles proposées, non acquis).
- [ ] P0 Validation: import Godot, dépendances, rigs, collisions, animations, navmesh, LOD, mémoire, tests Android, FPS et APK reproductible.
## IA
Simuler les PNJ éloignés par événements et horaires, pas par animation ni appel LLM permanent. Réserver les calculs fins aux acteurs proches. Persister des états reproductibles, tester l'évolution économique et la continuité du monde. Aucun moteur IA n'est actuellement implémenté.
