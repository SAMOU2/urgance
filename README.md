# DzRescue Mesh

Application Flutter pour localiser et secourir des personnes perdues sans réseau
cellulaire, par GPS et maillage Bluetooth Low Energy.

> **Prototype.** La radio est simulée : aucun SOS n'est réellement émis. Un
> bandeau le rappelle en permanence dans l'application.

| Balise SOS (victime) | Radar (secouriste) |
|---|---|
| ![Balise SOS active](docs/screenshots/balise.png) | ![Radar à 20 mètres](docs/screenshots/radar.png) |

## Lancer

Flutter 3.50 ou plus récent :

```sh
flutter pub get
flutter run
```

## Vérifier

```sh
flutter analyze
flutter test
```

Dossiers, permissions, protocole et points à trancher :
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
