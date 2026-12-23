# Architecture de DzRescue Mesh

- [Dossiers du projet](#dossiers-du-projet)
- [Permissions](#permissions)
- [Paquet SOS](#paquet-sos)
- [Distance RSSI](#distance-rssi)
- [Points à trancher avant le code natif](#points-à-trancher-avant-le-code-natif)

## Dossiers du projet

✅ présent dans le dépôt, ⏳ à écrire.

```text
lib/
├── main.dart                              ✅ choix de la radio (simulée pour l'instant)
├── app.dart                               ✅ navigation, bandeau de démo
├── core/
│   ├── geo/gps_fix.dart                   ✅ position, distance et cap
│   ├── protocol/sos_packet.dart           ✅ codec binaire de 24 octets
│   ├── ranging/rssi_distance_estimator.dart ✅ filtrage RSSI, distance, zones
│   ├── mesh/
│   │   ├── mesh_gateway.dart              ✅ contrat entre l'interface et la radio
│   │   ├── demo_mesh_gateway.dart         ✅ radio simulée
│   │   └── native_mesh_gateway.dart       ⏳ MethodChannel + EventChannel
│   ├── storage/                           ⏳ Drift : messages vus (24 h), SOS captés
│   ├── sync/                              ⏳ passerelle 4G / Wi-Fi
│   ├── theme/app_theme.dart               ✅ palette OLED, tailles, textes
│   └── widgets/screen_header.dart         ✅
└── features/
    ├── home/                              ✅ choix du mode
    ├── beacon/                            ✅ écran Balise SOS (victime)
    ├── radar/                             ✅ écran Radar (secouriste)
    └── map/                               ⏳ tuiles hors-ligne, fil d'Ariane

android/app/src/main/kotlin/dz/dzrescue/dzrescue_mesh/
├── MainActivity.kt                        ✅
└── mesh/                                  ⏳
    ├── MeshForegroundService.kt           service déclaré dans le manifeste
    ├── SosAdvertiser.kt                   émission 2 s / pause 8 s
    ├── SosScanner.kt                      scan filtré sur le Magic ID
    ├── RelayQueue.kt                      déduplication, TTL, rediffusion
    ├── BootReceiver.kt                    reprise après redémarrage
    └── SyncWorker.kt                      WorkManager, contrainte réseau

ios/Runner/
├── Info.plist                             ✅
└── Mesh/                                  ⏳ CBCentralManager, CBPeripheralManager
```

Le relais, la déduplication et le cycle d'émission doivent vivre côté natif :
écran éteint, le moteur Flutter peut être arrêté alors que le service continue.

`MeshGateway` est la seule frontière à implémenter pour passer de la démo à la
vraie radio. Les écrans et contrôleurs n'ont pas à changer.

## Permissions

### Android (`AndroidManifest.xml`)

| Permission | Pourquoi |
|---|---|
| `BLUETOOTH`, `BLUETOOTH_ADMIN` (≤ API 30) | Émission et scan jusqu'à Android 11 |
| `BLUETOOTH_SCAN` | Capter les SOS. Sans `neverForLocation` : l'application localise bien des personnes |
| `BLUETOOTH_ADVERTISE` | Émettre et relayer |
| `BLUETOOTH_CONNECT` | État du Bluetooth, demande d'activation, repli GATT pour iOS |
| `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` | GPS ; condition du scan jusqu'à Android 11 |
| `ACCESS_BACKGROUND_LOCATION` | Reprise du relais sans rouvrir l'application |
| `FOREGROUND_SERVICE`, `…_CONNECTED_DEVICE`, `…_LOCATION` | Balise et relais écran éteint (types exigés depuis Android 14) |
| `POST_NOTIFICATIONS`, `WAKE_LOCK`, `RECEIVE_BOOT_COMPLETED` | Notification du service, cycle d'émission, redémarrage |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Éviter la mise en veille du relais. Google Play demande une justification |
| `INTERNET`, `ACCESS_NETWORK_STATE` | Passerelle |

Demander la position en arrière-plan **après** la position simple, dans un second
écran : Android refuse les deux demandes groupées.

### iOS (`Info.plist`)

| Clé | Valeur |
|---|---|
| `NSBluetoothAlwaysUsageDescription` | Texte affiché à la demande Bluetooth |
| `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription` | Textes affichés à la demande de position |
| `UIBackgroundModes` | `bluetooth-central`, `bluetooth-peripheral`, `location`, `processing` |
| `BGTaskSchedulerPermittedIdentifiers` | `dz.dzrescue.mesh.gateway-sync` |

## Paquet SOS

24 octets, **big-endian** :

| Offset | Taille | Type | Champ |
|---:|---:|---|---|
| 0 | 2 | uint16 | Magic ID `0xD201` |
| 2 | 4 | uint32 | Message ID |
| 6 | 1 | uint8 | TTL, 10 à l'émission |
| 7 | 1 | uint8 | État (bits 7–4), batterie 0–15 (bits 3–0) |
| 8 | 4 | int32 | Latitude × 10⁷ |
| 12 | 4 | int32 | Longitude × 10⁷ |
| 16 | 4 | uint32 | Horodatage Unix du relevé GPS |
| 20 | 4 | uint32 | User ID |

Précisions ajoutées au cahier des charges :

- **Sans GPS.** Latitude et longitude valent `0x80000000`, l'horodatage vaut 0.
  Un SOS sans position reste utile : le radar fonctionne au RSSI.
- **Nouveau Message ID à chaque changement** d'état, de position ou de batterie.
  Sinon les relais écarteraient la mise à jour comme un doublon.
- **TTL supérieur à 10 rejeté**, pour qu'un émetteur hostile ne puisse pas
  prolonger la propagation.
- **`TTL == 10` signifie « reçu directement ».** Seules ces trames servent au
  calcul de distance : le RSSI d'une trame relayée mesure la distance au relais.

### Place dans une annonce BLE

Une annonce classique contient 31 octets : 3 (drapeaux) + 2 (longueur, type)
+ 2 (Company ID) + 24 (paquet) = **31**. Il ne reste aucun octet libre : ni nom
d'appareil, ni UUID de service, ni signature.

## Distance RSSI

`d = 10^((TxPower − RSSI) / (10 × n))`, avec TxPower = −59 dBm et n = 3,0 par
défaut (réglable de 2,7 à 3,5), sur la moyenne des 5 dernières mesures sans le
minimum ni le maximum.

RSSI attendu à chaque limite de zone :

| Distance | n = 2,7 | n = 3,0 | n = 3,5 |
|---:|---:|---:|---:|
| 10 m | −86 dBm | −89 dBm | −94 dBm |
| 40 m | −102 dBm | −107 dBm | −115 dBm |

## Points à trancher avant le code natif

### 1. iOS ne peut pas émettre ce paquet

`CBPeripheralManager.startAdvertising` n'accepte que le nom local et des UUID de
service. Une application iOS ne peut pas placer de Manufacturer Specific Data
dans ses annonces. Un iPhone ne peut donc être **ni balise ni relais** avec le
format prévu. En arrière-plan, un iPhone ne capte pas non plus ces trames : le
scan y exige un UUID de service.

Proposition : un iPhone annonce un UUID de service DzRescue et expose les mêmes
24 octets dans une caractéristique GATT, que les téléphones voisins viennent
lire. Le codec Dart reste identique.

### 2. Les zones de distance sont trop optimistes

- **La zone « > 40 m » n'apparaîtra presque jamais.** Elle demande un RSSI sous
  −102 à −115 dBm, or la plupart des téléphones décrochent vers −100 dBm.
- **En terrain dégagé (désert), la distance est sous-estimée.** L'atténuation y
  est proche de n = 2 : une victime à 100 m (≈ −99 dBm) s'afficherait à 20 m.

Il faut des mesures sur le terrain, un profil « désert » avec n ≈ 2, et une
calibration de TxPower par modèle de téléphone.

### 3. Le cycle 2 s / 8 s ralentit le radar

En mode survie, la distance ne se met à jour qu'une fois toutes les 10 s, soit
une dizaine de mètres de marche. Piste : la victime passe en émission continue
quand elle capte un secouriste proche.

### 4. Company ID

`0xFFFF` est réservé aux tests. Une publication demande un identifiant attribué
par le Bluetooth SIG, ou un UUID de service.

### 5. Aucune authentification

N'importe qui peut lire la position d'une victime ou émettre un faux SOS, et le
paquet n'a plus de place pour une signature. Les annonces étendues (Bluetooth 5)
lèveraient cette limite sur les téléphones compatibles.
