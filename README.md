# Jubla Material

Smartphone-App, mit der die Jungwacht Blauring ihr Material übersichtlich
verwaltet: Foto, Lagerort, Menge und Zustand pro Material, Ausleihe für Lager und
Gruppen, Warnung beim Mindestbestand und NFC-Sticker zum schnellen Finden.

Gebaut mit Flutter, läuft auf **Android**, **iPhone** und im **Browser am PC**
(Materialübersicht und Erfassung am grossen Bildschirm).

![Materialliste](screenshots/01_materialliste.png)

## Funktionen

| Bereich | Was die App kann |
|---|---|
| **Material** | Bezeichnung, Foto (Kamera oder Galerie), Kategorie, Lagerort, Menge mit Einheit, Notizen |
| **Übersicht** | Suche über Name, Lagerort und Notizen, Filter nach Kategorie, Gruppierung nach Kategorie, Lagerort oder alphabetisch |
| **Zustand** | Gut, Gebrauchsspuren, Reparatur nötig, Defekt; Defektes wird oben in der Liste hervorgehoben |
| **Mindestbestand** | Warnung, sobald die Menge unter den Mindestbestand fällt (z.B. für Zündhölzer oder Batterien) |
| **Ausleihe / Lagerliste** | Material an ein Lager oder eine Gruppe ausleihen, mit Rückgabedatum. Teilrückgaben möglich, «Alles zurück», Liste teilen (z.B. als Packliste fürs Sommerlager), Verlauf |
| **Reservationen** | Material für einen Zeitraum (von–bis) vorreservieren, z.B. fürs Sommerlager. Die App zeigt, wie viel im Zeitraum noch frei ist, und verhindert Doppelbelegungen. Reservationen werden beim Abholen mit «Ausgeben» zur Ausleihe |
| **NFC** | Sticker mit einem Material verknüpfen und beschreiben. Beim Scannen öffnet sich das Material. Auf Android öffnet ein beschriebener Sticker die App auch, wenn sie geschlossen ist |
| **Kategorien & Lagerorte** | Kategorien anlegen, umbenennen und sortieren. Lagerorte umbenennen und anzeigen, was an einem Ort liegt |
| **Backup** | Export als ZIP mit allen Daten und Fotos, Import auf einem anderen Handy (zusammenführen oder ersetzen) |

## Installation auf Android

1. `jubla-material.apk` aufs Handy kopieren (z.B. per Mail, WhatsApp, Google Drive oder USB-Kabel).
2. Die Datei antippen. Beim ersten Mal fragt Android, ob die Installation aus dieser Quelle erlaubt ist: **Zulassen**.
3. Die App «Jubla Material» öffnen.

> Die APK ist mit einem Entwicklungsschlüssel signiert. Sie eignet sich zum
> direkten Installieren, aber nicht für den Google Play Store.

## Am PC im Browser

Die Web-Version läuft in Chrome, Edge, Firefox und Safari, ohne Installation:
**https://&lt;dein-github-name&gt;.github.io/jubla-material/**

* Auf grossen Bildschirmen zeigt die App links die Liste und rechts die Details
  des gewählten Materials.
* Fotos werden als Datei ausgewählt (z.B. von der Handykamera auf den PC kopiert).
* NFC gibt es im Browser nicht. Der Scannen-Tab ist dort ausgeblendet.
* Die Daten liegen **im Browser auf diesem PC** (IndexedDB). Ein anderer Browser
  oder ein anderer PC sieht sie nicht. Der Abgleich mit dem Handy läuft wie
  zwischen zwei Handys über **Backup exportieren / importieren**.
* Wird der Browserverlauf inklusive «Website-Daten» gelöscht, sind die Daten weg.
  Deshalb regelmässig ein Backup herunterladen.
* In Chrome/Edge lässt sich die Seite über das Installieren-Symbol in der
  Adressleiste wie ein Programm aufs Desktop legen.

### Veröffentlichen (einmalig einrichten)

Die Datei `.github/workflows/web.yml` baut bei jeder Änderung auf `main` die
Web-Version, führt die Tests aus und stellt sie auf GitHub Pages. Einmalig auf
GitHub unter **Settings → Pages → Build and deployment → Source** die Option
**GitHub Actions** wählen.

## Installation auf dem iPhone

Apple erlaubt Apps nur über Xcode oder den App Store. Dafür braucht es:

* einen Mac mit Xcode und Flutter ([Anleitung](https://docs.flutter.dev/get-started/install/macos)),
* eine Apple-ID. Für NFC verlangt Apple ein **kostenpflichtiges Apple-Developer-Konto**
  (99 USD/Jahr). Mit einer kostenlosen Apple-ID funktioniert die App ohne NFC,
  sie muss dann aber alle 7 Tage neu installiert werden.

```bash
cd jubla_material
flutter pub get
open ios/Runner.xcworkspace
```

In Xcode unter *Runner → Signing & Capabilities* das eigene Team wählen, die
Bundle-ID bei Bedarf anpassen und die Capability **Near Field Communication Tag
Reading** prüfen (die Datei `Runner.entitlements` ist bereits vorbereitet).
Danach das iPhone anschliessen und auf ▶ klicken.

## NFC-Sticker

* **Empfohlen:** NTAG213, NTAG215 oder NTAG216 (NFC Forum Typ 2), z.B. als runde
  Aufkleber mit 25–30 mm Durchmesser. Für Metall (Kisten, Werkzeug) braucht es
  «On-Metal»- oder «Anti-Metal»-Sticker.
* **Verknüpfen:** Material öffnen, «Sticker beschreiben» antippen und den Sticker
  an die Rückseite des Handys halten. Alternativ im Tab «Scannen» einen neuen
  Sticker scannen und «Neues Material erfassen» oder «Bestehendem Material
  zuordnen» wählen.
* Auf dem Sticker wird die Adresse `jublamaterial://item/<ID>` gespeichert. So
  erkennt jedes Handy mit der App (und den importierten Daten) den Sticker.
  Schreibgeschützte Sticker werden über ihre Seriennummer verknüpft.

## Reservationen und Doppelbelegung

* Im Material unter **Reservationen → Reservieren** oder im Tab **Ausleihe → Reserviert**
  einen Zeitraum wählen. Angezeigt wird, wie viel im ganzen Zeitraum frei ist und
  welche Ausleihen oder Reservationen den Rest belegen.
* Mehr als frei ist, lässt sich weder reservieren noch ausleihen. Eine Ausleihe
  ohne Rückgabedatum gilt als belegt, bis sie zurück ist. Ausleihen ist darum vor
  einer Reservation nur mit einem Rückgabedatum davor möglich.
* **Ausgeben** macht aus der Reservation eine Ausleihe bis zum Ende des Zeitraums.
  Mit «Alles ausgeben» geht das für eine ganze Reservation (z.B. alles fürs Lager)
  auf einmal.
* Die Prüfung läuft auf dem jeweiligen Gerät. Reservieren zwei Leute gleichzeitig
  auf verschiedenen Geräten, merkt die App das beim **Zusammenführen** eines Backups.
  Sie meldet doppelt belegtes Material und markiert es rot in der Liste.
  Tipp: Reservationen möglichst über ein Gerät (z.B. den PC) führen.

## Daten zwischen Handys teilen

Die Daten liegen nur lokal auf dem Handy. Es gibt keinen Server und kein Konto.

1. Unter **Mehr → Backup exportieren** die ZIP-Datei teilen (WhatsApp, Mail, Cloud).
2. Auf dem anderen Handy unter **Mehr → Backup importieren** die Datei wählen:
   * **Zusammenführen:** Neues Material kommt dazu. Bei Material, das auf beiden
     Handys existiert, gewinnt der neuer bearbeitete Stand. Rückgaben werden übernommen.
   * **Ersetzen:** Der Bestand auf dem Handy wird komplett durch das Backup ersetzt.

Tipp: Bestimmt eine Person als «Materialchef*in», die den aktuellen Stand
regelmässig exportiert und in eure Leiter-Gruppe stellt.

Gelöschtes Material wird beim Zusammenführen nicht übertragen. Nach grösseren
Aufräumaktionen besser **Ersetzen** verwenden.

## Entwicklung

```bash
flutter pub get
flutter test                                        # Unit- und Widget-Tests
flutter test test_screenshots --update-goldens      # Screenshots neu erzeugen
flutter build apk --release                         # Android-APK
flutter build web --release --no-web-resources-cdn  # Web-Version (Ordner build/web)
```

Projektstruktur:

```
lib/
  main.dart                 Start der App
  models/                   Material (Item), Ausleihe (Loan), Reservation
  data/store.dart           Datenhaltung, Ausleihe, Reservationen, Backup
  data/storage/             Speicher: Dateien (Handy) bzw. IndexedDB (Browser)
  services/nfc_service.dart NFC lesen/schreiben
  ui/                       Bildschirme, Design, NFC-Dialoge
android/…/MainActivity.kt   Öffnet die App beim Scannen eines Stickers
```

## Screenshots

PC / Browser:

![Material am PC](screenshots/pc_01_material.png)

Handy:

| | | |
|---|---|---|
| ![](screenshots/01_materialliste.png) | ![](screenshots/02_detail.png) | ![](screenshots/03_bearbeiten.png) |
| ![](screenshots/04_nfc.png) | ![](screenshots/05_ausleihe.png) | ![](screenshots/06_mehr.png) |
