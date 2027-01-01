# Roadmap de Sève

Point de départ : **v2.0.0** (branche `develop`, décembre 2025).
Chaque version est une release GitHub (APK installable directement), petite et regroupée par
fonction. Pas de version de test : on publie, tu testes, tu fais ton retour, on corrige par un
numéro de correctif (`2.1.1`, `2.1.2`…).

| Version | Thème | Statut |
|---|---|---|
| [2.1](#21--fondations-et-bugs-critiques) | Fondations, migration, bugs critiques | Publiée |
| [2.2](#22--photos) | Photos | Publiée |
| [2.3](#23--accueil--tri-et-filtres) | Accueil : tri et filtres | Publiée |
| [2.4](#24--cimetière-et-fin-de-culture) | Cimetière et fin de culture | Publiée |
| [2.5](#25--notification-quotidienne-groupée) | Notification quotidienne groupée | Publiée |
| [2.6](#26--calendrier) | Calendrier | Publiée |
| [2.7](#27--mode-sombre) | Mode sombre | Publiée |
| [2.8](#28--reporter-ou-arrêter-une-tâche) | Reporter ou arrêter une tâche | Publiée |
| [2.9](#29--fiches-revues) | Fiches revues, prochaines dates | Publiée |
| [3.0](#30--synchronisation-google-drive) | Synchronisation Google Drive | Publiée |
| 3.1 | Encyclopédie : photos, noms latins, fiches séparées ; correctif synchro | Publiée |
| [3.x](#3x--contenus) | Encyclopédie, Docteur, Vacances, Guide d'achat | À faire |

---

## 2.1 — Fondations et bugs critiques

### Publication et signature
- Nouvel identifiant d'application : `io.github.aktawind.seve` (au lieu de `com.example.mon_jardin`).
- Vraie clé de signature, stockée dans les secrets GitHub (+ une copie de secours hors GitHub).
- Workflow GitHub « Release » : un tag `vX.Y.Z` compile l'APK (caches Flutter/Gradle), vérifie
  qu'il démarre, et publie la release avec ses notes (`docs/releases/vX.Y.Z.md`).
- `versionCode` calculé depuis le numéro de version (toujours croissant).
- `main` = versions publiées ; `develop` = intégration ; `claude/…` = travail en cours.

### Import de sauvegarde fiable (pour la migration)
- Les chemins des photos sont réécrits à l'import (ils dépendent de l'identifiant de l'app).
- Tous les formats de photo sont pris en charge (`.jpg`, `.jpeg`, `.png`, `.webp`, `.heic`).
- Rapport après import : nombre de plantes, photos, entrées de journal, photos introuvables.
- Les notifications sont reprogrammées après l'import, sans redémarrage.

### Bugs critiques
- **Le journal n'efface plus l'historique** (aujourd'hui : 10 arrosages, 5 engrais, 5 tailles,
  2 rempotages maximum par plante).
- Plantes d'extérieur : le réglage « suivre l'arrosage » est respecté partout (bandeau « en
  attente », notifications) ; correction des plantes d'extérieur créées avant la 1.4 ; changer
  l'emplacement met à jour le suivi.
- Apprentissage de l'arrosage réparé : la fréquence de la plante (curseur, « terre
  humide/sèche ») passe avant celle de l'encyclopédie ; la fiche affiche la vraie fréquence.
- Suppression d'une plante ou d'une photo : plus d'éléments orphelins en base ni de fichiers oubliés.

### Petits bugs
- Avancer le stade au potager ne réactive plus le suivi du rempotage ; « En terre » est journalisé
  comme « Mise en terre ».
- Feuillage semi-persistant reconnu (7 plantes).
- Lien cassé du Docteur (`growth_drop`).
- Polices du PDF intégrées à l'app (fonctionne hors connexion).
- Suppression du code de debug du Guide d'achat ; tests de base qui passent.

### Procédure de migration (une seule fois)
L'ancienne app (`com.example.mon_jardin`) et la nouvelle (`io.github.aktawind.seve`) ont des
identifiants différents : **elles s'installent côte à côte**. On ne désinstalle l'ancienne
qu'une fois la nouvelle vérifiée.
1. Ancienne app → Paramètres → Sauvegarder mes données → Enregistrer sur le téléphone.
2. Installer la 2.1 (nouvelle icône « Sève »).
3. Nouvelle app → Paramètres → Restaurer une sauvegarde → choisir le ZIP.
4. Vérifier : nombre de plantes, photos de couverture, albums, journaux, réglages des notifications.
5. Seulement ensuite : désinstaller l'ancienne app.

---

## 2.2 — Photos
- Date de prise de vue lue automatiquement (EXIF), sinon date du jour (modifiable).
- Changement de date visible directement dans l'album (aujourd'hui caché dans le plein écran).
- « Définir comme couverture » sur chaque photo de l'album ; la couverture fait partie de l'album.
- Qualité relevée (1600 px au lieu de 600 px), photos compressées en JPEG sans métadonnées GPS.
- Import de plusieurs photos d'un coup depuis la galerie.
- Note sur une photo (« Première feuille ! »).

## 2.3 — Accueil : tri et filtres
- Tri mémorisé : à arroser en premier, nom, pièce / zone (avec titres), date d'ajout.
- Recherche sur le nom, l'espèce et la pièce (sans tenir compte des accents).
- Filtres par onglet, dans un menu discret (2.3.1) : « À arroser », pièces / zones, étape du potager.
- Chaque carte affiche la pièce, l'espèce, l'étape (potager) et quand arroser.
- Tirer vers le bas pour rafraîchir la liste.
- 2.3.2 : « Partager → Sève » depuis la galerie, pour ajouter une ou plusieurs photos à une plante.

## 2.4 — Cimetière et fin de culture
- Statut de plante : vivante, morte, donnée, culture terminée ; avec date et note.
- Une plante archivée disparaît des listes, du calendrier et des notifications, mais garde ses
  photos et son journal.
- Écran « Souvenirs » (cimetière) consultable.
- Potager : étape « Arrachée / fin de culture » après « En terre » ; « Replanter l'an prochain »
  (duplique la fiche, repart au stade Graine).

## 2.5 — Notification quotidienne groupée
- Une seule notification par jour, à l'heure choisie : « 💧 Aujourd'hui : Monstera, Pothos… + 2 en attente ».
- Inclut arrosages, engrais, rempotages et tâches du calendrier ; les retards sont rappelés.
- Toucher la notification ouvre la liste du jour.
- Couper un type de rappel dans les paramètres prend effet immédiatement.

## 2.6 — Calendrier
- Case « Fait » sur chaque tâche : enregistrée dans le journal, la période disparaît.
- Fréquence par plante pour la taille (tous les 1, 2, 3… ans), idem pour les autres travaux saisonniers.
- Vue Année corrigée pour les périodes en plusieurs morceaux.
- Vue du jour : toutes les tâches, pas seulement l'arrosage, avec action directe.

## 2.7 — Mode sombre
- Thème clair et sombre complet (suppression des couleurs écrites en dur).
- Choix Auto / Clair / Sombre dans les paramètres.

## 2.8 — Reporter ou arrêter une tâche
- « Pas cette fois » : la tâche revient à la période suivante (engrais : au cycle suivant).
- « Ne plus proposer » : taille, récolte, engrais, rempotage, par plante, réversible.
- Fiches Cactus et Plante grasse ; repos d'hiver par défaut pour les plantes sans fiche.

## 2.9 — Fiches revues
- La fiche affiche « À faire » ou le mois de la prochaine période (engrais, rempotage, taille),
  jamais une date passée.
- Relecture complète de l'encyclopédie, 54 plantes courantes ajoutées, autres noms reconnus.

## 3.0 — Synchronisation Google Drive
Publiée. Pas de miniatures séparées : les photos sont déjà compressées à l'ajout, et elles
arrivent après les données (l'appli est utilisable pendant le téléchargement).

Même conception que l'application Recettes (`Aktawind/receipe-manager`, décision 0002).

### Préparation des données
- Identifiants UUID partout (journal compris), date de modification par élément, horloge logique
  hybride (date + compteur + appareil).
- Suppressions propagées par des marqueurs (une plante supprimée ne réapparaît pas).
- Photos stockées par nom de fichier (plus de chemin absolu).

### Organisation sur Drive (droit `drive.file`, dossier visible « Sève »)
```
Sève/
  format.json
  plants/<uuid>.json
  events/<uuid>.json
  photos/<uuid>.json          métadonnées (date, note, plante)
  media/<sha256>.jpg          photos, nommées par leur empreinte (envoyées une seule fois)
  media/thumbs/<sha256>.jpg   miniatures
```

### Rapidité
- Envoi : seuls les éléments modifiés partent, en parallèle ; identifiants Drive en cache.
- Réception : API *Changes* de Drive → seulement ce qui a changé ; synchro sans changement = 1 requête.
- Nouvel appareil : téléchargement en parallèle ; les miniatures d'abord (l'app est utilisable
  tout de suite), les photos en pleine taille ensuite.
- Photos compressées avant l'envoi, jamais renvoyées pour une modification de texte.
- Synchro à l'ouverture, quelques secondes après une modification, et en arrière-plan.

### Affichage
- Bandeau « Synchronisation en cours… » avec barre de progression (x / y éléments).
- Tirer l'écran vers le bas pour lancer une synchro (listes de plantes, calendrier).
- Écran Synchronisation : compte connecté, dernière synchro, conflits éventuels.

### Conflits
- La modification la plus récente l'emporte, élément par élément ; l'autre version est conservée
  dans `history/` et signalée.

### Côté Google Cloud (à faire par toi, je fournirai les étapes)
- Créer un identifiant OAuth Android pour `io.github.aktawind.seve` avec l'empreinte SHA-1 de la
  nouvelle clé (le projet Google Cloud des Recettes peut être réutilisé).

## 3.x — Contenus
- **Encyclopédie** — fait en 3.1 : photo par fiche (Wikipédia / Wikimedia Commons, téléchargée
  depuis le téléphone à la première ouverture, auteur et licence affichés), nom latin partout,
  fiches séparées pour les plantes proches. Passe Rustica faite en 3.1.2
  (37 corrections de calendriers).
- Rappel du plan initial :
  - une photo par plante (Wikimedia Commons, avec auteur et licence affichés) ;
  - nom latin pour chaque fiche ; identifiant stable entre tes plantes et l'encyclopédie ;
  - **passe complète comparée aux fiches Rustica** (périodes de semis, plantation, taille,
    récolte, entretien), reformulée avec nos mots, avec la liste des changements à valider ;
  - **fiches séparées pour les plantes proches dont l'entretien diffère** (calendrier, repos,
    taille) : chou-fleur, chou de Bruxelles, chou kale, potimarron/butternut (courges
    coureuses, récolte plus tôt), Monstera adansonii, Dracaena fragrans, griottier ≠ cerisier,
    clémentinier… Les vrais synonymes (même plante, autre nom) restent de simples autres noms.
- **Docteur Plante** : corrections (taches, oïdium/mildiou), ajout mouches du terreau et thrips,
  diagnostic lancé depuis une plante et noté dans son journal.
- **Mode vacances** : logique d'arrosage corrigée et basée sur tes fréquences, notifications en
  pause pendant l'absence, « tout remettre au vert » au retour.
- **Guide d'achat** : revu en 3.2 (arbres fruitiers, débutant et hiver au potager, critères cachés, lumière tamisée, toxicité stricte).
