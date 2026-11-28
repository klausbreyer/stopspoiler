# StopSpoiler

Eine native iPhone-App für alle, die Sport zeitversetzt anschauen. Du wählst deine Sportarten. StopSpoiler zeigt die Starts in deiner Zeitzone und sperrt die zugehörigen Websites und Apps, bis du die jeweilige Session freigibst.

Für die Formel 1 enthält der Kalender das Grand-Prix-Qualifying und das Hauptrennen. Die erste Sperrliste umfasst `sky.de` und `the-race.com`. Training, Sprint-Qualifying und Sprint sind ausgenommen. Die Oberfläche zeigt ausschließlich Startzeiten und Veranstaltungsnamen.

## Auf dem iPhone

1. Öffne `StopSpoiler.xcodeproj` in Xcode und wähle das Scheme **StopSpoiler**. Mindestversion ist iOS 17.
2. Wähle dein verbundenes iPhone als Ziel und starte die App. Für einen eigenen Fork konfiguriere dein Signing-Team, eigene Bundle-IDs und dieselbe eigene App Group in beiden Targets und in `Shared/Runtime.swift`.
3. Schalte Formel 1 ein und erlaube den Zugriff auf Bildschirmzeit. Beim Einschalten berücksichtigt die App auch bereits gestartete Sessions des heutigen Tages.
4. Öffne nach dem Anschauen die Zeitleiste. **Freigeben** mit anschließender Bestätigung beendet den Schutz für diese Session. Überschneiden sich mehrere Sperren, bleibt eine gemeinsame Domain bis zur letzten Freigabe gesperrt.

Ein Device-Activity-Monitor wendet die Regeln beim Gerätegebrauch auch bei geschlossener App an. Das Ende der Übertragung hebt keine Sperre auf. iOS verwaltet den Webfilter und die Sperren der gelisteten Apps. Während ein Webfilter aktiv ist, deaktiviert iOS auch privates Surfen in Safari. Eine Domain sperrt die zugehörige native App nicht automatisch. Apps haben eigene Listeneinträge. [Apple zum Webfilter](https://developer.apple.com/documentation/managedsettings/webcontentsettings/blockedbyfilter-swift.property)

## Kalender und Sperrlisten beitragen

Bearbeite [Catalog/catalog.json](Catalog/catalog.json) und öffne einen Pull Request. Die App lädt diese Datei beim Öffnen direkt von GitHub, höchstens einmal in fünf Minuten. Ziehe die Zeitleiste zum sofortigen Aktualisieren nach unten. Ohne Verbindung nutzt sie die letzte gültige Kopie, bei der Erstinstallation den mitgelieferten Stand. Aktive Sperren überleben Neustarts und das Entfernen einer Session aus dem Kalender.

- Jede Sportart hat eine stabile `id`, einen Anzeigenamen, `domains`, `apps` und `events`.
- Websites sind kleingeschriebene Hostnamen ohne Protokoll oder Pfad. Eine native App erhält ein Objekt mit ihrer Bundle-ID als `id` und ihrem lesbaren `name`. Der Katalog unterstützt insgesamt bis zu 50 verschiedene Domains und 50 Apps.
- Ein Termin enthält eine innerhalb der Sportart stabile `id`, `title`, `meeting`, `startsAt`, `endsAt` und eine offizielle HTTPS-`source`. Zeiten stehen in ISO 8601 mit Zeitzone. Behalte die ID bei Terminverschiebungen bei. Verwende keine Ergebnisdaten.
- Der Importer liest Qualifying und Rennen aus dem offiziellen F1-Kalender und übernimmt den ausgewiesenen UTC-Offset jeder Veranstaltung. Führe `python3 Scripts/import-f1.py 2026` aus und prüfe den Diff. Andere Sportarten, Sperrlisten und andere Jahre bleiben dabei erhalten. Für eine neue Saison muss der Kalender ergänzt werden. [Offizieller F1-Kalender](https://www.formula1.com/en/racing/2026)

## Simulator und Tests

Wähle einen iPhone-Simulator und starte **Product > Test**. Der UI-Test aktiviert die fiktive Sportart **Test**, wartet auf die Starts, startet die App neu, bricht eine Freigabe ab und gibt beide Sessions frei. Die Zustands-Tests prüfen überlappende Sperren, entfernte Kalendereinträge, Persistenz und ungültige Kataloge. Die [Testdaten](Tests/Fixtures/test.json) liegen außerhalb des Produktionskatalogs.

Der Debug-Build im Simulator bildet die Gerätesperre nach. Die App verwendet dieselben Kalender-, Zeit- und Freigaberegeln. Auf dem iPhone arbeitet sie mit Family Controls, Device Activity und Managed Settings. Prüfe dort insbesondere den Aufruf einer gesperrten Website in Safari bei geschlossener App und die Freigabe danach.

## TestFlight

Archiviere das Scheme **StopSpoiler** für ein generisches iOS-Gerät. Für die Distribution braucht der Account Holder das Family-Controls-Entitlement für **beide** Bundle-IDs, `de.klausbreyer.stopspoiler` und `de.klausbreyer.stopspoiler.monitor`. Verwende nach der Genehmigung aktualisierte Vertriebsprofile und lade das Archiv über den Xcode Organizer in App Store Connect. [Apples Antrag und Anleitung](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement)

## Datenschutz und Lizenz

Sportauswahl, Sperren und Freigaben bleiben auf dem Gerät. Beim Kalenderabruf erhält GitHub die üblichen Verbindungsdaten wie die IP-Adresse. StopSpoiler sendet dabei weder deine Sportauswahl noch deinen Browserverlauf. Der Quellcode steht unter der [MIT-Lizenz](LICENSE).
