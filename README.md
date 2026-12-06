# StopSpoiler

StopSpoiler schützt dich beim zeitversetzten Sportschauen auf dem iPhone. Du wählst deine Sportarten. Ab dem gelisteten Start blockiert die Safari-Erweiterung deren Websites. Optional schützt Bildschirmzeit genau die installierten Apps, die du für diese Sportart auswählst. Jede Session läuft bis zu deiner bewussten Freigabe.

## Einrichten

1. Tippe in der Zeitleiste auf den Schalter einer Sportart.
2. Aktiviere den mitgelieferten **StopSpoiler-Inhaltsblocker** in den Safari-Erweiterungen. Unter iOS 18 und neuer findest du sie in **Einstellungen › Apps › Safari › Erweiterungen**, unter iOS 17 in **Einstellungen › Safari › Erweiterungen**. Ab iOS 26.2 öffnet die App die Erweiterungseinstellungen direkt. Aktiviere die Erweiterung in den gewünschten Safari-Profilen. Nach deiner Rückkehr prüft StopSpoiler ihren Status.
   Aktiviere dort auch **StopSpoiler Freigabe** und erlaube der Erweiterung den Zugriff auf die geschützten Websites. Beim Aufruf einer gesperrten Domain öffnet Safari die lokale Seite **Spoilerschutz aktiv**. **In StopSpoiler freigeben** zeigt die zugehörigen Sessions. Erst **Jetzt freigeben** beendet den Schutz für die gewählte Session. Ohne Freigabe-Erweiterung greift weiterhin die Safari-Standardsperre.
3. Erlaube **Bildschirmzeit**, damit iOS den Monitor zum Start auch bei geschlossener App aufrufen kann. Wähle auf Wunsch einzelne Apps im iOS-Auswahldialog und bestätige deine Auswahl. Deine Auswahl gilt pro Sportart.
4. Aktiviere den Schutz. Du kannst mit Safari allein starten. Wenn Safari ausgeschaltet ist und du Apps gewählt hast, bietet die App **Nur Apps schützen** an. Spätere Änderungen findest du bei der jeweiligen Sportart unter **Sperrliste und Termine**.

Beim Einschalten zählen bereits gestartete Sessions des heutigen Tages. Über **Freigeben › Jetzt freigeben** beendest du eine Session. Teilen sich mehrere aktive Sessions eine Website oder App, bleibt diese bis zur letzten Freigabe geschützt. StopSpoiler filtert die Navigation in Safari. Andere Browser bleiben nutzbar, sofern du sie nicht selbst als zu schützende App auswählst.

## Unabhängige Sportlisten

| Liste | Enthaltene Starts | Safari-Websites |
| --- | --- | --- |
| [Formel 1](Catalog/sports/f1.json) | 2026, Grand-Prix-Qualifying und Hauptrennen | sky.de, the-race.com |
| [Fußball, Bundesliga](Catalog/sports/bundesliga.json) | Saison 2026/27, Spieltage 11 bis 18 (72 Spiele) | sky.de, kicker.de |

Jede Liste hat eine eigene Datei. Für eine Änderung bestehender Sportarten reicht ein Pull Request für diese Datei. Für eine neue Sportart füge ihre ID in [Catalog/index.json](Catalog/index.json) und die Datei `Catalog/sports/<id>.json` hinzu. Die App lädt den Index und anschließend jede Datei direkt von GitHub Raw. Eine fehlerhafte Sportliste behält ihre letzte gültige Kopie. Beim ersten Start ohne Netz stehen die gebündelten Listen zur Verfügung. Zum Aktualisieren nach unten ziehen.

- Vergib eine stabile Sport-ID und einen Namen. In `domains` stehen kleingeschriebene Hostnamen ohne Protokoll und Pfad. Die Sperre umfasst auch Subdomains.
- Ein Eintrag in `events` braucht eine innerhalb seiner Sportart stabile `id`, `title`, `meeting`, `startsAt` und eine offizielle HTTPS-`source`. Nutze ISO-8601-Zeiten mit Zeitzone und behalte IDs bei Verschiebungen bei. `endsAt` ist optional und beendet keine Sperre.
- Aktualisiere Formel 1 mit `python3 Scripts/import-f1.py 2026`. Der Importer schreibt ausschließlich die F1-Liste. Für die Bundesliga übernimmt die Liste die von der Liga bestätigten Anstoßzeiten. [F1-Kalender](https://www.formula1.com/en/racing/2026) · [Bundesliga-Ansetzungen](https://www.bundesliga.com/de/bundesliga/news/ansetzungen-spieltage-termine-zeitgenau-fans-24024)

## Entwickeln und testen

Öffne `StopSpoiler.xcodeproj` und wähle das Scheme **StopSpoiler**. Die App unterstützt iPhones ab iOS 17. **Product › Test** prüft unter anderem die native Einrichtung, zeitgesteuerte Sperren, überlappende Sportlisten und die Safari-Regeln mit dem WebKit-Compiler. Der UI-Test verwendet die fiktive Sportart [Test](Tests/Fixtures/test.json).

Der normale Simulator-Build verwendet die echte Safari-Erweiterung und die iOS-Bildschirmzeit-Autorisierung. Für die Autorisierung kann Xcode im Simulator Face ID nachbilden. Nur die isolierte zeitgesteuerte Test-Fixture simuliert die Berechtigungen. Auf dem iPhone verwendet StopSpoiler den FamilyActivityPicker und speichert ausschließlich die ausgewählten ApplicationTokens. iOS steuert den Monitor beim Gerätegebrauch. Für einen Gerätetest prüfe einen Start bei geschlossener App und die Freigabe bei überlappenden Sessions.

## Signierung und TestFlight

Wähle ein registriertes iPhone und starte das Scheme über Xcode. Eigene Forks brauchen eigene Bundle-IDs und eine gemeinsame App Group für die App und alle drei Erweiterungen. Passe dazu auch die Identifier in `Shared/SafariRules.swift` und die Raw-URL in `Shared/Catalog.swift` an.

Für TestFlight archivierst du das Release-Scheme für iOS. Der Account Holder benötigt die Family-Controls-Vertriebsfreigabe für `de.klausbreyer.stopspoiler` und `de.klausbreyer.stopspoiler.monitor`. Inhaltsblocker (`de.klausbreyer.stopspoiler.safari`) und Freigabe-Erweiterung (`de.klausbreyer.stopspoiler.releasepage`) verwenden dieselbe App Group. [Apples Anleitung](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement)

## Datenschutz und Lizenz

Deine App-Auswahl, aktiven Sessions und Freigaben bleiben im gemeinsamen Speicher auf dem Gerät. Der Kalenderabruf übermittelt an GitHub die üblichen Verbindungsdaten. Der Safari-Inhaltsblocker liefert deklarative Regeln. Die Freigabe-Erweiterung gleicht den aufgerufenen Host lokal mit aktiven Sperren ab. Sie speichert keine besuchten URLs und übermittelt sie an keinen Server. Der Quellcode steht unter der [MIT-Lizenz](LICENSE).
