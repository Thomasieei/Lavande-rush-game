# ETERNAL — relais Claude ↔ ChatGPT
Source de vérité : https://github.com/Thomasieei/Lavande-rush-game
- Fichiers de relais à la racine de `dev` (depuis l'étape 2) : DEV_STATE.md (état réel), REVIEW.md (revues ChatGPT), ROADMAP.md (9 étapes), ASSETS.md (inventaire, licences, intégration). Tous mis à jour à chaque étape.
- Décision après l'étape 1 : `dev` est la branche de jeu unique. L'ancienne branche `develop/eternal` reste archivée, ne plus y pousser ni la supprimer.
- main : bibliothèque de ressources et directives communes. Ne pas écraser.
- dev : branche de développement du jeu, code, scènes, données et tests. Préserver toute autre branche existante; si du travail est déjà commencé ailleurs, l'inspecter et le réintégrer sans perte ni doublon.
- Avant chaque étape : vérifier la branche distante et les changements locaux; synchroniser les directives, sans reset ni force-push. Lire CLAUDE.md, docs/DEVELOPMENT_ROADMAP.md, DEV_STATE.md, REVIEW.md et CHATGPT_REQUESTS.md sur dev.
- À la fin de chaque étape : committer et pousser le vrai code et les fichiers nécessaires sur dev. Ne pas se limiter à des résumés. Exclure caches, builds intermédiaires, secrets et identifiants. Le dépôt est public.
- Mettre à jour DEV_STATE.md (racine) sur dev en 20 lignes environ : étape, état (à faire / en cours / prête à relire / bloquée), résultat, fichiers clés, tests exécutés et résultats, captures/rapports si nécessaires avec chemins, blocages, prochain objectif. Mentionner ce qui n'a pas été testé. Ne pas fabriquer de résultats.
- ChatGPT relit la branche, les commits, les preuves et les tests disponibles à la demande du joueur. Inscrire son verdict et les corrections éventuelles dans REVIEW.md (racine) sur dev, sans écraser les travaux de Claude.
- Ne pas commencer l'étape suivante avant validation explicite du joueur après revue. Lire REVIEW.md avant reprise et traiter les corrections ciblées. Toute revue est liée à une version vérifiable du code; un état "prête à relire" n'est pas une validation.
- Au joueur : une phrase de fin, numéro d'étape, état et lien vers DEV_STATE.md. Il n'a pas besoin de copier-coller des logs.
- APK seulement aux étapes 5 et 9; les joindre à une release GitHub si les permissions le permettent. Pas de publication intermédiaire inutile.
- Si push ou accès impossible, signaler le blocage et ne pas annoncer un dépôt réussi. Aucun échange automatique entre assistants ni surveillance permanente.

- Collaboration bidirectionnelle : Claude identifie et dépose de sa propre initiative ses besoins d'assets, recherches, arbitrages ou corrections dans CHATGPT_REQUESTS.md (racine de dev), les référence dans DEV_STATE.md et continue les travaux indépendants. ChatGPT répond à sa prochaine session ; Claude valide les livraisons. Ne pas attendre que le joueur reformule les demandes.
