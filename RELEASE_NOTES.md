# 🌿 Sève - Notes de version

Ce fichier trace l'historique des évolutions de l'application Sève.

---

## 🔮 À Venir (Roadmap)

### "Nettoyage code"


---

## 🚧 En Développement


---

## ✅ Versions publiées

### v3.4.1 - "Fiche du canna revue"

Canna vérifié avec Rustica (gélif, démarrage à l'abri, plantation en mai). Détails : `docs/releases/v3.4.1.md`.

### v3.4.0 - "Mode vacances"

Arrosages calculés d'après chaque plante avec les jours exacts de passage, rappels en pause,
« Tout remettre au vert » au retour ; canna ajouté. Détails : `docs/releases/v3.4.0.md`.

### v3.3.0 - "Docteur Plante revu"

101 diagnostics, retour arrière, diagnostic depuis une plante et noté dans son journal ; date
d'arrivée modifiable, floraison près de la photo. Détails : `docs/releases/v3.3.0.md`.

### v3.2.0 - "Fiches qui défilent"

Glisser d'une fiche à l'autre, photos à leur format (et à gauche sur tablette), terre en une
ligne, guide d'achat corrigé. Détails : `docs/releases/v3.2.0.md`.

### v3.1.3 - "Photos carrées, type de terre et difficulté"

Photos carrées partout, type de terre par plante, difficulté sur la fiche de tes plantes.
Détails : `docs/releases/v3.1.3.md`.

### v3.1.2 - "Fiches comparées avec Rustica"

37 corrections de calendriers après comparaison avec les fiches Rustica.
Détails : `docs/releases/v3.1.2.md`.

### v3.1.1 - "Photos de l'encyclopédie"

Grande photo en haut de la fiche, vignettes photo partout dans la liste.
Détails : `docs/releases/v3.1.1.md`.

### v3.1.0 - "Encyclopédie illustrée"

Correctif : la version publiée n'avait pas l'accès Internet (synchro impossible en 3.0.0).
Photos des fiches, noms latins, 8 nouvelles fiches pour des plantes proches.
Détails : `docs/releases/v3.1.0.md`.

### v3.0.0 - "Synchronisation Google Drive"

Plantes, journal et photos synchronisés entre appareils via un dossier « Sève » de Google Drive :
seuls les changements circulent, bandeau d'avancement, tirer vers le bas, arrière-plan.
Détails : `docs/releases/v3.0.0.md`.

### v2.9.0 - "Fiches revues"

Prochaine période (et plus jamais une date passée) dans la fiche, pastille Taille, relecture
complète de l'encyclopédie, 54 nouvelles plantes. Détails : `docs/releases/v2.9.0.md`.

### v2.8.0 - "Reporter ou arrêter une tâche"

« Pas cette fois » et « Ne plus proposer » sur les tâches, rappel de récolte dans la fiche,
fiches Cactus et Plante grasse. Détails : `docs/releases/v2.8.0.md`.

### v2.7.0 - "Mode sombre"

Thème sombre sur tous les écrans, réglage Auto / Clair / Sombre, couleurs écrites en dur
remplacées par celles du thème. Détails : `docs/releases/v2.7.0.md`.

### v2.6.1 - "Saisons et fiches corrigées"

Une action ratée attend sa période suivante (engrais hors repos, rempotage dans sa période),
écran Aujourd'hui complet, périodes de taille de l'encyclopédie revues, barre Android.
Détails : `docs/releases/v2.6.1.md`.

### v2.6.0 - "Calendrier"

Bouton « Fait » sur les tâches, taille tous les N ans, vue Année corrigée, toutes les tâches
dans la vue Semaine. Détails : `docs/releases/v2.6.0.md`.

### v2.5.0 - "Résumé du jour"

Une seule notification par jour regroupe arrosages, engrais, rempotages et tâches du mois ;
nouvel écran « Aujourd'hui ». Détails : `docs/releases/v2.5.0.md`.

### v2.4.0 - "Souvenirs"

Fin de vie d'une plante (morte, donnée, culture terminée) avec date et note ; écran « Souvenirs » ;
étape « Terminée » au potager et « Replanter l'an prochain ». Détails : `docs/releases/v2.4.0.md`.

### v2.3.2 - "Partager vers Sève"

Depuis la galerie : Partager → Sève → choisir la plante, la photo rejoint son album.
Détails : `docs/releases/v2.3.2.md`.

### v2.3.1 - "Accueil, retouches"

Filtres rangés dans un menu discret ; le clavier ne s'ouvre plus tout seul en revenant sur
l'accueil. Détails : `docs/releases/v2.3.1.md`.

### v2.3.0 - "Accueil"

Tri et filtres sur la page d'accueil : recherche, tri mémorisé, filtres « À arroser », pièce et
étape du potager, cartes plus parlantes. Détails : `docs/releases/v2.3.0.md`.

### v2.2.0 - "Photos"

Date de prise de vue lue sur la photo, date modifiable depuis l'album, choix de la couverture,
import de plusieurs photos, notes sur les photos, meilleure qualité. Détails : `docs/releases/v2.2.0.md`.

### v2.1.0 - "Fondations"

Nouvel identifiant d'application et nouvelle signature (migration par sauvegarde/restauration),
journal complet, plantes d'extérieur sans fausses demandes d'arrosage, apprentissage de l'arrosage
réparé, sauvegarde complète avec bilan de restauration. Détails : `docs/releases/v2.1.0.md`.

### v2.0.0 - "La Nouvelle Encyclopédie"

**Une refonte complète du cœur de l'application pour des conseils plus fiables et précis.**

**Architecture & Données :**
Sève sépare désormais vos données (vos plantes, vos photos) des données botaniques. Résultat : une application plus légère et des conseils mis à jour instantanément.
Migration vers une source de données unique et optimisée.
Intégration de 215 plantes courantes (Intérieur, Jardin, Potager) avec des données croisées et vérifiées.
Ajout des périodes de floraison, des conseils de soins détaillés et d'informations générales pour chaque espèce.

**Améliorations :**
Suppression de la catégorie "Aromatique" (fusionnée avec le Potager pour plus de clarté).
Le nom de la plante s'affiche désormais correctement dans les notifications de rappel.

**⚠️ Note importante pour la mise à jour :**
En raison du changement de base de données, certaines de vos plantes peuvent perdre leurs "conseils automatiques". Si c'est le cas, ouvrez simplement la fiche de la plante, cliquez sur **Modifier**, et resélectionnez l'espèce dans la liste. Vos photos et historiques sont conservés en sécurité.

### v1.9.0 - "L'Esprit Tranquille" (Mode Vacances)
Sélecteur de dates de départ et de retour.
Création automatique d'une liste "Avant de partir" et d'une "Fiche Nounou" pour la personne qui vient arroser.

### v1.8.0 - "Docteur Plante" (Aide & Diagnostic)
Assistant de diagnostic interactif simple (Chatbot à choix multiples).
Identifier les problèmes courants (Feuilles jaunes, taches, nuisibles) et proposer des solutions rassurantes.
Pouvoir choisir l'heure des notifications dans les paramètres
Repousser si terre humide en prenant le potentiel retard d'arrosage en compte
Le Bouton "ajouter à mon jardin" se trouvait par dessus la section entretien dans l'encyclopédie

### v1.7.0 - "Sauvegarde et restauration"
Export de toutes vos plantes, historiques, calendriers et albums photos dans un fichier unique sécurisé (`.zip`).
Enregistrez votre sauvegarde sur votre téléphone ou envoyez-la sur votre Drive/Mail.
Changez de téléphone sans perdre une seule feuille ! La restauration remet tout en place à l'identique.

### v1.6.3 - "Correctif"
Correction regression, le pruning_months avait disparu aussi pour les fruitiers

### v1.6.2 - "Interface UI + correctif"
Correction regression, le pruning_months avait disparu
On n'affiche pas de section Calendirer vide

### v1.6.1 - "Interface UI"
Amélioration des CircleAvatar avec des icônes plutôt que des lettres

### v1.6.0 - "Encyclopédie"
**Ajout de l'écran de l'encyclopédie**
Accessible via le Drawer.
Une liste simple de toutes les plantes triée alphabétiquement.
Une barre de recherche en haut pour trouver rapidement.
Des filtres rapides : Intérieur / Extérieur / Potager.

**L'Écran de Détail**
Affichage propre de TOUTES les données du JSON
Sections : Identité, Besoins (Eau/Lumière), Sol & Culture, Calendrier théorique, Bonus (Toxicité, Rusticité...).
Bouton flottant : "Ajouter cette plante".

**Connexions**
Depuis le Drawer -> Ouvre la Liste.
Depuis le Guide d'Achat (résultat) -> Ouvre le Détail Encyclopédie.
Depuis "Ma Plante" (Menu Gestion) -> Ouvre le Détail Encyclopédie correspondant.

### v1.5.0 - "Guide d'achat + Refonte base de données"
**Le Guide d'Achat :**
Un assistant interactif pour trouver la plante idéale selon vos critères (Intérieur/Extérieur, Lumière, Animaux, Facilité...).
Recherche par esthétique (Fleur/Feuillage), forme (Suspendue/Arbre) et type de potager (Légume racine, fruitier...).
Affichage coloré et ajout direct des plantes trouvées.

**Refonte majeure de l'architecture de Données :**
Migration vers une structure à 3 fichiers (`core`, `care`, `tags`) générés depuis des CSV maîtres. Plus robuste et facile à maintenir.
Toutes les données (Lumière, Rusticité, Cycle...) sont maintenant typées pour permettre des filtres précis.
Capacité d'accueil de milliers de plantes avec gestion des synonymes.
Grosse phase de Clean Code pour supprimer tous les warnings

### v1.4.5 - "Refonte du menu principal"
Restructuration de la navigation principale pour accueillir les futures fonctionnalités.

### v1.4.4 - "Corrections de bugs et améliorations"
On peut supprimer une entrée dans l'historique via un appui long
Gestion des fuseaux horaires pour que les dates calculées soient correctes
Amélioration de la visibilité du bouton menu (3 points) sur les photos de couverture (ajout d'un fond contrasté).

### v1.4.3 - "Corrections de bug"
Les widgets calendriers sont en français.
Les plantes qui n'ont pas besoin d'arrosage en hiver (comme les cactus) ne réclament pas d'eau (si l'encyclopédie dit water_winter: 0) et sont marquées en "repos"
Le calendrier n'affiche le rempotage que la bonne année

### v1.4.2 - "Amélioration base de données" 
**Architecture & Données :**
L'encyclopédie n'est plus codée "en dur" mais chargée depuis un fichier `plants.json`. Cela permet d'ajouter des centaines de plantes facilement sans toucher au code.
Les données (Lumière, Humidité, Difficulté) sont maintenant standardisées pour permettre les filtres futurs.
Les fiches détail affichent désormais les critères (Rusticité, Toxicité...) avec des libellés clairs et des emojis, au lieu de codes techniques.

**Améliorations UX :**
L'ajout de plante trouve désormais l'espèce même si on tape son nom commun (ex: "Langue de belle-mère" propose "Sansevieria").
Lors de l'ajout d'une plante, possibilité de saisir la date réelle du dernier arrosage/engrais/rempotage pour caler les cycles immédiatement.
Suppression du bouton "Poubelle" dans l'écran de modification pour éviter les accidents (la suppression reste accessible via le menu de gestion).
Majuscule automatique sur les noms d'espèces et gestion intelligente du surnom vide.

**Correctifs :**
Correction de l'erreur qui fermait l'application après la suppression d'une plante.
Correction du crash au démarrage sur les versions optimisées (ProGuard/R8).
La liste des plantes se met désormais à jour instantanément après une action dans le détail.

### v1.4.1 - "Peaufinage & UX"
L'arrosage rapide (goutte) est validé immédiatement si le suivi est désactivé.
Vue "Semaine" par défaut. Masquage des jours/mois passés.
Changement de "Retard" (Rouge) à "En attente" (Violet) pour réduire l'anxiété.
Majuscule automatique sur les espèces. Gestion du surnom vide.
Possibilité de saisir la date du dernier arrosage/engrais/rempotage à la création pour caler les cycles immédiatement.
Rafraichissement automatique des listes au retour des écrans de détail.

### v1.4.0 - "Potager"
Gestion des stades (Graine -> Semis -> En terre -> Récolte).
Affichage des périodes de Semis, Mise en terre (Repiquage) et Récolte.
Possibilité d'activer/désactiver le suivi (Arrosage, Engrais, Rempotage) par plante.
Désactivation automatique du suivi arrosage pour les plantes d'extérieur.

### v1.3.0 - "Album Photo"
Nouvel onglet/écran pour voir toutes les photos d'une plante.
Ajout de photos illimitées pour suivre la croissance.
Remplacement des boutons épars par un menu clair (Album, Historique, Modifier).

### v1.2.0 - "Prendre Soin"
Remplacement du bouton simple par un grand menu "Prendre soin" (Arroser, Fertiliser, Tailler...).
Option "J'ai tout fait sans noter" pour remettre les compteurs à zéro.
La fiche détail devient une fiche de consultation propre (plus de clics accidentels sur les dates).

### v1.1.0 - "Le Calendrier"
Ajout des vues Semaine (Arrosages) / Mois (Travaux) / Année (Planification).
Calcul intelligent des dates (pas d'engrais en hiver, rempotage au printemps).
Affichage par "Atelier" (Toutes les tailles, tous les arrosages...).

### v1.0.0 - "Naissance"
Base de données SQLite, Notifications locales.
Ajouter, Modifier, Supprimer une plante (Intérieur/Extérieur).
Données de base pour 100 plantes.
Algorithme simple d'ajustement de fréquence (Trop sec / Trop humide).