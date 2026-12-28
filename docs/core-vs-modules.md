# Leitlinie: `Core/` vs. `Modules/<Class>.lua`

Lebende Architektur-Notiz für **Majordomo**. Ziel ist es, die Klassenmodule dauerhaft schlank, lesbar und konsistent zu halten, während wiederverwendbare Infrastruktur zentral im `Core/` gepflegt wird.

---

## 1. Grundsatz: Was gehört wohin?

### In `Modules/<Class>.lua` (strikt klassenspezifisch)
- Zauber-, Rang-, Item- und Reagenzientabellen der Klasse (inkl. Verifikations-Status für WoW Forever)
- Klassenspezifische Defaults, Prioritäten und Presets (z. B. Magier-Handelsmengen, Paladin-Segensprioritäten)
- Auswertung des klasseneigenen Zustands (`RefreshState`) und Zusammenbau der Action-Descriptoren (`GetActionDescriptors`)
- Klassenspezifische Slash-Commands, Help-Zeilen und manuelle Announce-Texte

### In `Core/` (klassenunabhängige Infrastruktur)
- Allgemeine API- und Sicherheits-Wrapper (z. B. Secret-Value-Guards, `pcall`-geschützte Item-/Spell-Abfragen)
- Wiederverwendbare Gruppen- und Aura-Scanner (`Core/BuffScanner.lua`)
- Generische Gruppendaten- und Inspect-/Spec-Erkennung (sobald stabil und im Spiel verifiziert)
- Wiederkehrende UI-/Formatierungs-Helper (Status-Farbpalette, Gruppen-Buff-Status & Tooltip-Listen, Menüs, Themes, SecureButtons)
- Lifecycle, `MajordomoDB`, Settings, Minimap-Button, Trade-Grundgerüst, VersionCheck

---

## 2. Timing-Regel: Erst reifen lassen, dann extrahieren

Um verfrühte Abstraktionen und unnötige Merge-Konflikte bei paralleler Arbeit zu vermeiden:

1. **Während der Entwicklung eines neuen Klassen-Features:** Neue Hilfslogik darf zunächst direkt im eigenen Klassenmodul entstehen und dort im Spiel (WoW Forever `16001`) verifiziert werden.
2. **Extraktion in `Core/`**, sobald eine der Bedingungen greift:
   - Dieselbe Logik wird in einer **zweiten Klasse** benötigt (Rule of Two), **oder**
   - die Logik ist im Spiel verifiziert, stabil und klar klassenunabhängig.
3. **Abstimmung vor Core-Umbauten:** Änderungen an `Core/`-Schnittstellen oder dem `MajordomoDB`-Schema kurz abstimmen (bzw. per Pull Request gegen `main` einreichen).

---

## 3. Extraktions-Status (Stand ab Druiden-Modul)

Diese Liste wächst mit dem Projekt mit und wird bei Refactoring-Passes abgearbeitet.

### Bereits in `Core/` extrahiert
- **`Core/Init.lua` → `core.IsSecret(value)`:** Zentraler Secret-Value-Guard (genutzt von `BuffScanner`, `SpecInspector`, `Paladin`, `Druid`).
- **`Core/SpellUtil.lua` → `SpellUtil.CountItemSafe(itemID)`:** Zentraler Reagenzien-/Item-Zähler (genutzt von `Mage`, `Paladin`, `Druid`).
- **`Core/ActionUtil.lua`:** UI-frame-freie (headless testbare) Status-Farbpalette (`COLORS`), `EvaluateItemStock`, `EvaluateSelfBuff`, `EvaluateGroupBuff` und `AppendGroupMissingTooltip` (genutzt von `Mage`, `Paladin`, `Druid`).
- **`Core/BuffScanner.lua`:** `ScanGroup` unterstützt jetzt neben Klassentabellen auch Prädikat-Filterfunktionen `function(unit, classFile)`; zusätzlich `ScanDeadGroupMembers()` für alle Rez-Klassen (Druide, Priester, Paladin, Schamane).
- **`Core/FlyoutMenu.lua`:** Unterstützt reine Modus-Optionen (`selectOnly = true`) ohne Zaubercast (z. B. Dornen-Modus „Aus“).
- **`Core/SpecInspector.lua`:** Sprachunabhängige Gruppen-Rollen- & Talentbaum-Erkennung über WoW Forevers live verifizierte **`C_Traits`**-API (`skillLineID`-basiert inkl. `spent == nil -> 0`-Handling, gedrosseltem `NotifyInspect`, `InspectFrame`-Guard, 60s-Cache, `IsTank`-Helfer). Genutzt von `Modules/Paladin.lua` (Segen-Prioritäten inkl. Krieger ohne Gruppenrolle) und `Modules/Druid.lua` (Dornen-Tank-Modus); künftig auch für Magier-Handel (Hybrid-Specs) und weitere Klassen nutzbar.
- **`Core/ReagentManager.lua`:** Klassenübergreifende Reagenzien-Überwachung, individuell schaltbare Warn-Trigger (visuell, Unterschreiten, Hauptstadt, Post-Cast), thematisierter verschiebbarer Warn-Toast sowie Händler-Top-Up (Auto Top-Up + 1-Klick-Button am `MerchantFrame`). Angebunden über die optionale Modul-Methode `GetReagentSpecs(core)` in `Modules/Mage.lua`, `Modules/Paladin.lua` und `Modules/Druid.lua`.

### Offene mittelfristige Kandidaten
- Gesammelte UI-/Core-Optimierungen (u. a. `Core/Toast.lua`, Laufzeit-Balken, Deckkraft/rahmenlose Mini-Leiste, Layout-/Keybind-Modus, Ready-Check-Wächter, Settings-Redesign, `Core/RaidAssign`) sowie die Planung für `Modules/Shaman.lua` sind dokumentiert in [`shaman-and-ui-roadmap.md`](shaman-and-ui-roadmap.md).
