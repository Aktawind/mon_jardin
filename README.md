# 🌿 Sève

Application Android pour prendre soin de toutes les plantes de la maison : intérieur, extérieur
et potager. Arrosage, engrais, rempotage, album photo, journal des actions, calendrier,
encyclopédie, Docteur Plante et mode vacances.

## Installer
Dernière [release](../../releases/latest) : fichier `seve-X.Y.Z.apk`.
Au premier téléchargement, Android demande d'autoriser l'installation depuis le navigateur : c'est normal.

## Documentation
- [Roadmap](docs/ROADMAP.md)
- [Notes de version](docs/releases/) · [Historique](RELEASE_NOTES.md)

## Publier une version
- `main` : versions publiées ; `develop` : intégration ; `claude/…` : travail en cours.
- Pour publier : mettre le numéro dans `pubspec.yaml` (`version: X.Y.Z+…`), écrire
  `docs/releases/vX.Y.Z.md`, puis envoyer sur `main`. Le workflow « Release » voit que la
  version n'est pas encore publiée : il vérifie (analyse + tests), compile l'APK signé,
  pose le tag `vX.Y.Z` et publie la release. Un envoi sur `main` sans nouveau numéro ne publie rien.
- `versionCode` = majeur × 1 000 000 + mineur × 1 000 + correctif.
- Signature : secrets GitHub `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
  `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Copie de secours de la clé hors GitHub :
  **perdre cette clé = ne plus pouvoir mettre l'application à jour.**

## Développement
Flutter 3.47.7 (version fixée dans `pubspec.yaml`).
```bash
flutter pub get && flutter test
```
Pour compiler en release localement : `android/key.properties` (jamais commité) avec
`storeFile`, `storePassword`, `keyAlias`, `keyPassword`.

## Encyclopédie
Les données des plantes sont dans `assets/plants_data.json`, générées depuis `csv/plants_data.csv`
avec `scripts/csv_to_json.dart`.

Formules utilisées dans le tableur pour compléter les données :
```
=SI(RECHERCHEV(B2;Feuil4!$A$1:$E$700;3;0)=0;"";RECHERCHEV(B2;Feuil4!$A$1:$E$700;3;0))
=SIERREUR(RECHERCHEV(B2;Feuil1!$A$1:$E$700;2;0);"")
```
