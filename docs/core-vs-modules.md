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
- **`Core/Init.lua` → `core.IsSecret(value)`:** Zentraler Secret-Value-Guard (genutzt von `BuffScanner`, `Paladin`, `Druid`).
- **`Core/SpellUtil.lua` → `SpellUtil.CountItemSafe(itemID)`:** Zentraler Reagenzien-/Item-Zähler (genutzt von `Mage`, `Paladin`, `Druid`).
- **`Core/ActionUtil.lua`:** UI-frame-freie (headless testbare) Status-Farbpalette (`COLORS`), `EvaluateItemStock`, `EvaluateSelfBuff`, `EvaluateGroupBuff` und `AppendGroupMissingTooltip` (genutzt von `Mage`, `Paladin`, `Druid`).
- **`Core/BuffScanner.lua`:** `ScanGroup` unterstützt jetzt neben Klassentabellen auch Prädikat-Filterfunktionen `function(unit, classFile)`; zusätzlich `ScanDeadGroupMembers()` für alle Rez-Klassen (Druide, Priester, Paladin, Schamane).
- **`Core/FlyoutMenu.lua`:** Unterstützt reine Modus-Optionen (`selectOnly = true`) ohne Zaubercast (z. B. Dornen-Modus „Aus“).

### Offene mittelfristige Kandidaten (nach In-Game-Verifikation)
- **Gruppen-Rollen-, Talent- & Inspect-Erkennung (`Modules/Paladin.lua`):**
  - `roleSpecs`, `treeNames`, `ReadTalentTree`, gedrosseltes `RequestInspect` (inkl. `InspectFrame`-Guard, `INSPECT_READY`-/`GROUP_ROSTER_UPDATE`-Caching) und `GetGuid` sind im Kern klassenunabhängig.
  - Nach In-Game-Verifikation der Forever-Inspect-APIs (`C_SpecializationInfo.GetSpecializationInfo` im Inspect-Kontext) als eigenes Core-Submodul (z. B. `Core/SpecInspector.lua`) auslagern.
  - Nutzen für weitere Klassen: z. B. Magier-Handel (Heiler-/Caster- vs. Melee-/Tank-Specs bei Druide/Schamane/Paladin) sowie künftige Module (Priester, Schamane).
