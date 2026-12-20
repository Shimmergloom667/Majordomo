# Changelog

Alle nennenswerten Änderungen an **Majordomo** werden hier dokumentiert.
Das Projekt folgt [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`).

## [0.5.0] - 2026-12-20

### Druid Module
- **Neues Klassenmodul `Modules/Druid.lua`** (alle 27 Spells + 7 Reagenzien gegen Forever-DB2 und live via `/fp verify druid` in Build `1.60.1.71542` verifiziert):
  - **Mal der Wildnis / Gabe der Wildnis:** Einzel- und Gruppen-/Raid-Buff (R1–R7 bzw. R1–R2) per Rechtsklick-Auswahlmenü inkl. Beeren-/Dornwurz-Zähler (`17021`/`17026`).
  - **Dornen (`Thorns`):** R1–R6 mit wählbarem Zielmodus über Rechtsklick-Menü und `/md thorns [self|tank|all|off]` (Standard: `SELF` fürs Solo-Leveln; `TANK` für Dungeons; `OFF` schaltet den Hinweis stumm).
  - **Wiederbelebung (`Revive` / `Rebirth`):** Forever-Out-of-Combat-`Revive` (R1–R5) und `Rebirth` (R1–R5) mit automatischem Scan toter Gruppenmitglieder und Samen-Vorrat für den höchsten gelernten `Rebirth`-Rang (`17034`–`17038`).
  - **Teleport: Mondlichtung (`18960`):** 1-Klick-Button ab Level 10.
  - `Omen of Clarity` (`16864`) ist in WoW Forever live bestätigt passiv und wird daher nicht als nachzubuffender Self-Buff getrackt.

### Core & Refactoring
- **Gemeinsame Core-Infrastruktur extrahiert (keine Duplikate zwischen Klassenmodulen):**
  - `Core/Init.lua`: Zentraler Secret-Value-Guard `core.IsSecret(value)`.
  - `Core/SpellUtil.lua`: Zentraler Reagenzien-/Item-Zähler `SpellUtil.CountItemSafe(itemID)`.
  - `Core/ActionUtil.lua`: UI-frame-freie (headless testbare) Status-Farbpalette (`COLORS`), `EvaluateItemStock`, `EvaluateSelfBuff`, `EvaluateGroupBuff` und `AppendGroupMissingTooltip`; `Modules/Mage.lua` und `Modules/Paladin.lua` darauf umgestellt.
  - `Core/BuffScanner.lua`: `ScanGroup` unterstützt jetzt neben Klassentabellen auch Prädikat-Filterfunktionen `function(unit, classFile)`; zusätzlich `ScanDeadGroupMembers()` für alle Rez-Klassen (strikt außerhalb `InCombatLockdown()`).
  - `Core/FlyoutMenu.lua`: Unterstützt reine Modus-Optionen (`selectOnly = true`) ohne Zaubercast.
- **Qualität & Tests:** Neue Unit-Test-Suites (`tests/Druid_test.lua`, `tests/ActionUtil_test.lua`), erweiterte Tests für `BuffScanner`, `SpellUtil` und `ModuleContract`, vollständige `enUS`/`deDE`-Lokalisierung.

## [0.5.0] - 2026-12-20

### Druid Module
- **Neues Klassenmodul `Modules/Druid.lua`** (alle 27 Spells + 7 Reagenzien gegen Forever-DB2 und live via `/fp verify druid` in Build `1.60.1.71542` verifiziert):
  - **Mal der Wildnis / Gabe der Wildnis:** Einzel- und Gruppen-/Raid-Buff (R1–R7 bzw. R1–R2) per Rechtsklick-Auswahlmenü inkl. Beeren-/Dornwurz-Zähler (`17021`/`17026`).
  - **Dornen (`Thorns`):** R1–R6 mit wählbarem Zielmodus über Rechtsklick-Menü und `/md thorns [self|tank|all|off]` (Standard: `SELF` fürs Solo-Leveln; `TANK` für Dungeons; `OFF` schaltet den Hinweis stumm).
  - **Wiederbelebung (`Revive` / `Rebirth`):** Forever-Out-of-Combat-`Revive` (R1–R5) und `Rebirth` (R1–R5) mit automatischem Scan toter Gruppenmitglieder und Samen-Vorrat für den höchsten gelernten `Rebirth`-Rang (`17034`–`17038`).
  - **Teleport: Mondlichtung (`18960`):** 1-Klick-Button ab Level 10.
  - `Omen of Clarity` (`16864`) ist in WoW Forever live bestätigt passiv und wird daher nicht als nachzubuffender Self-Buff getrackt.

### Core & Refactoring
- **Gemeinsame Core-Infrastruktur extrahiert (keine Duplikate zwischen Klassenmodulen):**
  - `Core/Init.lua`: Zentraler Secret-Value-Guard `core.IsSecret(value)`.
  - `Core/SpellUtil.lua`: Zentraler Reagenzien-/Item-Zähler `SpellUtil.CountItemSafe(itemID)`.
  - `Core/ActionUtil.lua`: UI-frame-freie (headless testbare) Status-Farbpalette (`COLORS`), `EvaluateItemStock`, `EvaluateSelfBuff`, `EvaluateGroupBuff` und `AppendGroupMissingTooltip`; `Modules/Mage.lua` und `Modules/Paladin.lua` darauf umgestellt.
  - `Core/BuffScanner.lua`: `ScanGroup` unterstützt jetzt neben Klassentabellen auch Prädikat-Filterfunktionen `function(unit, classFile)`; zusätzlich `ScanDeadGroupMembers()` für alle Rez-Klassen (strikt außerhalb `InCombatLockdown()`).
  - `Core/FlyoutMenu.lua`: Unterstützt reine Modus-Optionen (`selectOnly = true`) ohne Zaubercast.
- **Qualität & Tests:** Neue Unit-Test-Suites (`tests/Druid_test.lua`, `tests/ActionUtil_test.lua`), erweiterte Tests für `BuffScanner`, `SpellUtil` und `ModuleContract`, vollständige `enUS`/`deDE`-Lokalisierung.

## Unreleased

- Paladin: Die eigene Talentverteilung über den gemeinsamen, sprachunabhängigen
  `SpecInspector` auswerten. Nicht gelieferte Null-Punkte-Bäume gelten als 0;
  ungültige oder geheime Werte bleiben unbekannt.
- Eingecheckte Merge-Konfliktmarkierungen im Paladin-Modul bereinigt und die
  gemeinsame Buff-Statusauswertung mit den skillungsabhängigen Hinweisen verbunden.
- Paladin: Zorn der Gerechtigkeit nur bei Schutz-Skillung überwachen; bei Heilig
  stattdessen Oath of Light auf dem ausgewählten Tank prüfen. Vergeltung blendet
  den Erinnerungsbutton aus. Die Auswahl erfolgt anhand der Talentpunkte;
  unbekannte Skillungen und nicht lesbare Daten werden angezeigt.
- Bei mehreren Tanks kann mit `/md oath target` ein Ziel gesetzt und mit
  `/md oath auto` zurückgesetzt werden. Live-Test der neuen Logik steht aus.

## [0.4.2] - 2026-12-19

- Paladin: In Gruppen mit einem Paladin den besten Segen je Mitglied vorschlagen;
  Spezialisierungen können automatisch erkannt oder pro Spieler gesetzt werden.
  Keine automatische Zauberausführung und kein Ersatz bei ungelerntem Segen.
- Die Implementierung der Segensauswahl liegt zusammen mit dem Paladin-Modul in
  `Modules/Paladin.lua`.
- Die Forever-Spell-IDs und Inspect-Ergebnisse sind noch im Spiel zu verifizieren;
  Raids und Gruppen mit mehreren Paladinen sind von der neuen Auswahl ausgenommen.
- Große Segen werden noch nicht erkannt oder vorgeschlagen. Automatische
  Inspect-Abfragen können sich mit anderen Addons überschneiden.
- Bekannte Einschränkungen: Bei unvollständigen Gruppendaten kann die bisherige
  Auswahl greifen; die Zauberreichweite wird nicht geprüft und die manuelle
  Standardsegen-Auswahl wirkt im Gruppenmodus nicht auf den Hauptbutton.

## [0.4.1] - 2026-12-19

### Core & Media
- **Eigenes Addon-Icon & Logo:** Stilisiertes goldenes „M“-Emblem (`Media/Icon.tga` für In-Game-Minimap & AddOn-Liste via `## IconTexture`, `Media/Logo.png` fürs Repo).
- **Minimap-Button (`Core/MinimapButton.lua`):** GPLv3-sauberer Hybrid-Ansatz ohne Fremd-Libs – nutzt automatisch `LibDBIcon-1.0` + `LibDataBroker-1.1` falls geladen, sonst eigenen standardkonformen Minimap-Button (rund & quadratisch via `GetMinimapShape`, sammlerkompatibel) plus Blizzards natives Addon-Compartment.
- **Steuerung & Einstellungen:** Linksklick (Fenster), Shift+Linksklick (Mini-Leiste), Rechtsklick (Einstellungen), Ziehen (Position); umschaltbar per Checkbox in den Einstellungen oder `/md minimap` (`MajordomoDB` Schema v5).
- **Lizenz:** Offizielle GNU GPLv3 (`LICENSE`) ergänzt und automatisch im Release-ZIP enthalten.

## [0.4.0] - 2026-12-19

### Core
- **Konfigurierbare Mini-Leiste:** Ausrichtung (`Horizontal` / `Vertikal`) sowie mehrreihiger/mehrspaltiger Umbruch (`Auto` oder `2–12` Icons pro Reihe/Spalte) über Einstellungen (Stepper) und `/md bar horizontal|vertical|auto|2-12`.
- **Auswahlmenüs angepasst:** `Flyout`, `Radial` und `Expand-Bar` orientieren sich jetzt sauber an vertikaler und mehrreihiger Mini-Leiste.
- **In-Game-Versionshinweis (`Core/VersionCheck.lua`):** Sparsamer Peer-to-Peer-Abgleich über `C_ChatInfo.SendAddonMessage` (`GUILD`/`PARTY`/`RAID`, 5-Minuten-Cooldown, strikt außerhalb Kampf/Lockdown) mit einmaligem Chat-Hinweis bei neuerer Version.
- **SavedVariables-Schema v4:** Non-destructive Migration für `db.ui.miniOrientation` und `db.ui.miniMaxPerLine`.
- **Paladin-Starter-Skelett & Multi-Class-Core:** `Core/BuffScanner.ScanGroupByClass`, trade-optionale UI/Settings, `Modules/Paladin.lua` (Starter-Gerüst, Forever-Spell-IDs noch zu verifizieren) und `CONTRIBUTING.md`.
- **Release-Automatisierung:** GitHub-Workflow packt bei jedem `v*.*.*`-Tag automatisch eine saubere `Majordomo-vX.Y.Z.zip`.

## [0.3.0] - 2026-12-19

### Core & Mage
- Auswahlmenüs per Rechtsklick in 3 Stilen (`Radial`, `Flyout`, `Expand-Bar`) mit echten Secure-Action-Buttons.
- 3 Live-Themes: `Modern`, `Blizzard` und `EllesmereUI` (via `EllesmereUI.RegisterSkin`).
- Mage-Portal- & Teleport-Button mit Runen-Zähler und dynamischem `C_SpellBook`-Scan.
- Einstellungsfenster (`/md config`), Drag-Griff + Alt+Drag in der Mini-Leiste.

## [0.2.0] - 2026-12-19

### Core & Mage
- Erste vollständige Core-Suite (BuffScanner, SecureButtons, TradeManager, UI, i18n `enUS`/`deDE`) und Mage-Modul (Wasser, Brot, Rüstung, Arkane Intelligenz, Auto-Handel).
