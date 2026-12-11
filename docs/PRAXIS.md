# LieferPanel in IntelliJ ausprobieren

## 1. Projekt öffnen

1. ZIP entpacken und in IntelliJ IDEA den Ordner `lieferpanel` mit der `pubspec.yaml` öffnen.
2. Flutter- und Dart-Plugins aktivieren. Wenn IntelliJ danach fragt, den installierten Flutter-SDK-Ordner auswählen.
3. Im Terminal `flutter pub get` ausführen. `flutter doctor` zeigt fehlende SDK- oder Plattformwerkzeuge.
4. Chrome, den Android-Emulator oder ein angeschlossenes Gerät auswählen. In `lib/main.dart` neben `main` auf **Run** klicken. Auf macOS sind auch die iOS- und macOS-Runner verfügbar.

Die App startet im Simulationsmodus. Zum erstmaligen Laden der OpenStreetMap-Karte brauchst du Internet. Die Auftragsliste und die Simulationslogik bleiben auch ohne Hintergrundkarte benutzbar.

## 2. Die Simulation durchspielen

1. **Tour optimieren** drücken. Die lokale Demo plant nach einer Näherung aus Luftlinien. Die Abholung am Anger bleibt vor der dazugehörigen Zustellung am Domplatz.
2. **Schicht starten** und mehrfach **95 m Fahrt simulieren** drücken. Der violette Fahrer-Marker bewegt sich zum aktiven Stopp. Das Fadenkreuz zentriert die Karte wieder auf den Fahrer.
3. **Funkloch simulieren** einschalten. Das pausiert die Anfragen ans Liefer-Backend. Für denselben Stopp kann die App die letzte Route anzeigen. Nach dem Wechsel zum nächsten Stopp erscheint bei fehlender Route die gepunktete Luftlinie.
4. **Abholung bestätigen** drücken und die App vollständig beenden. Nach dem Neustart ist der nächste Stopp aktiv. Wenn der Dienst erreichbar ist, wird der offene Eintrag abgearbeitet. Für einen Test mit dauerhaft unerreichbarem Dienst kannst du im Backend-Modus den Server vor dem App-Neustart stoppen.
5. Die Verbindung wiederherstellen und **Jetzt synchronisieren** drücken oder auf den automatischen Versuch warten. Die Karte hält offene Meldungen und die Auftragsliste sichtbar.
6. In der lokalen Demo kannst du die Tour nach dem letzten Stopp und nach beendetem Schichtmodus neu starten.

Der Funkloch-Schalter simuliert ausschließlich Fehler des Liefer-Backends. Mit Flugmodus oder abgeschaltetem Netzwerk testest du zusätzlich, welche bereits geladenen Tiles aus dem Cache sichtbar bleiben. Beim öffentlichen OSM-Dienst sind Vorratsdownloads untersagt. Für einen längeren Betrieb sind Tile-Quelle und Attribution per `TILE_URL`, `TILE_ATTRIBUTION` und `TILE_ATTRIBUTION_URL` konfigurierbar. Beachte die [OSM Tile Usage Policy](https://operations.osmfoundation.org/policies/tiles/).

## 3. Geräte-GPS ausprobieren

**Geräte-GPS** wählen und **Schicht starten** drücken. Erlaube den Standortzugriff während der Nutzung. Für den Android-Emulator findest du unter **Extended Controls → Location** einen Standort- und Routensimulator. Verwende Koordinaten um Erfurt und sende mehrere nacheinander. Beende die Schicht, um das GPS-Abo zu stoppen. Web-GPS braucht einen sicheren Browserkontext, etwa localhost oder HTTPS.

Der Marker nutzt Positionsfixes mit maximal 30 m gemeldeter Ungenauigkeit. Beim Upload gelten mindestens 10 m Bewegung und fünf Sekunden Abstand seit dem letzten erfolgreichen Upload. Der Heartbeat wird unabhängig davon etwa alle 60 Sekunden versucht, mit 150 Sekunden Ablaufzeit im Backend. Bei einer Abweichung von über 45 m in drei GPS-Fixes kann die App das nächste Teilstück neu berechnen. Automatische Neuabfragen sind auf mindestens 25 Sekunden Abstand begrenzt, mit einer unmittelbaren Neuberechnung beim ersten verwertbaren GPS-Fix. GPS, Heartbeat und Wiederholungen sind für den Vordergrund vorgesehen.

## 4. Eigenen REST-Dienst starten

Im Projektordner auf deinem Mac oder Entwicklungsrechner ausführen.

```sh
dart run bin/server.dart
curl http://127.0.0.1:8080/health
```

In IntelliJ unter **Run → Edit Configurations** bei der Flutter-Konfiguration in **Additional run args** eintragen.

| Ziel | Startparameter |
| --- | --- |
| Chrome auf demselben Rechner | `--dart-define=DELIVERY_API=http://127.0.0.1:8080` |
| Android-Studio-Emulator | `--dart-define=DELIVERY_API=http://10.0.2.2:8080` |
| Physisches Gerät | `--dart-define=DELIVERY_API=https://dein-entwicklungsserver` |

Für Android kannst du alternativ per USB zum lokal laufenden Backend weiterleiten. Verwende nach `adb reverse tcp:8080 tcp:8080` denselben Parameter wie für Chrome. Der HTTP-Debugzugriff ist auf Entwicklungsbuilds ausgelegt. Der lokale Browser darf den REST-Port von einer Lab-Seite auf localhost oder 127.0.0.1 aufrufen.

Der Server speichert die Tour und die Quittungen unter `var/tour.json`. Mit `TOUR_FILE=var/test-2.json dart run bin/server.dart` startest du mit einem neuen Backend-Zustand, ohne den vorherigen zu löschen. Um auch den lokalen App-Zustand eines alten Versuchs zu trennen, verwende parallel eine andere `PORT`-Nummer und passe `DELIVERY_API` an. Die App speichert je Backend-Adresse eine eigene Tour und Outbox. Native Runner nutzen eine lokale Datei mit temporärer Datei und atomarem Austausch. Im Browser liegt der Zustand im Speicher des jeweiligen Browserprofils und Ursprungs.

Die API unterstützt `GET /tour`, `POST /tour/plan`, `POST /tour/leg`, `POST /tour/events`, `GET /presence` und `POST /presence/heartbeat` sowie `POST /presence/position`. Eine veraltete Tourrevision erhält HTTP 409. Wiederholte Zustellmeldungen mit derselben ID liefern die vorhandene Quittung. Das Labor geht von einem Fahrer und einer Tour aus.

## 5. Echte Straßenrouten mit OSRM

Lade einen [regionalen OSM-Extrakt](https://download.geofabrik.de/europe/germany/thueringen.html) für Thüringen herunter und lege ihn als `region.osm.pbf` in einen separaten Ordner. Dort im Terminal ausführen.

```sh
osrm_image=ghcr.io/project-osrm/osrm-backend:latest

docker run --rm -v "$PWD:/data" "$osrm_image" \
  osrm-extract -p /opt/car.lua /data/region.osm.pbf
docker run --rm -v "$PWD:/data" "$osrm_image" \
  osrm-partition /data/region.osrm
docker run --rm -v "$PWD:/data" "$osrm_image" \
  osrm-customize /data/region.osrm
docker run --rm --name lieferpanel-osrm \
  -p 127.0.0.1:5000:5000 -v "$PWD:/data:ro" "$osrm_image" \
  osrm-routed --algorithm mld /data/region.osrm
```

Für wiederholbare Setups kannst du ein bestimmtes Container-Tag aus dem [OSRM-Projekt](https://github.com/Project-OSRM/osrm-backend) festlegen. Verwende bei der Aufbereitung und beim Serverstart dieselbe Version.

Zurück im Flutter-Projektordner den Dart-Dienst mit OSRM starten.

```sh
OSRM_URL=http://127.0.0.1:5000 dart run bin/server.dart
```

Die Flutter-App startest du weiterhin mit `DELIVERY_API`. Drücke **Tour optimieren** und lade das Teilstück erneut. Das Backend nutzt jetzt die Straßenfahrzeiten von OSRM `/table`. `/route` liefert die Straße als GeoJSON und die Karte zeichnet sie durchgezogen. Stoppe danach OSRM bei laufendem Dart-Dienst und drücke auf **Straßenroute neu laden**. Für denselben Stopp bleibt die gespeicherte Route mit Zeitangabe sichtbar. Abhol- und Zustellbestätigungen kannst du weiterhin im Dart-Dienst synchronisieren.

## 6. Prüfen

```sh
dart format --output=none --set-exit-if-changed lib bin test
flutter analyze
flutter test
flutter build web
```

Die Tests prüfen unter anderem eine asymmetrische Fahrzeitmatrix, Abholung vor Zustellung, Verbindungsfehler, Offline-Outbox, Wiederherstellung und idempotente Bestätigungen. Der Backend-Test verwendet eine lokale OSRM-Testantwort. Für den vollständigen Straßentest verwende Schritt 5.
