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

## 3. Offene Extraktions-Kandidaten (Stand nach `v0.4.2`)

Diese Liste wächst mit dem Projekt mit und wird bei Refactoring-Passes abgearbeitet.

### Kleine Duplikate (geringes Risiko, jederzeit extrahierbar)
- **`CountItemSafe(itemID)`:** Identisch vorhanden in `Modules/Mage.lua` und `Modules/Paladin.lua` → nach `Core/SpellUtil.lua` verschieben.
- **`IsSecret(value)`:** Doppelt vorhanden in `Core/BuffScanner.lua` und `Modules/Paladin.lua` → einmal zentral als `core.IsSecret(value)` in `Core/Init.lua` bereitstellen.
- **Status-Farbpalette & Gruppen-Buff-Formatierung/Tooltips:** Farbwerte (`ok`, `warn`, `alert`, `disabled`), „X fehlen / Alle gebufft (Dauer)“-Statusbildung und die `missingUnits`-Tooltip-Schleife sind in `Modules/Mage.lua` und `Modules/Paladin.lua` weitgehend deckungsgleich → als schlanke Helper im Core bündeln.

### Mittelfristige Kandidaten (nach Abschluss & In-Game-Verifikation)
- **Gruppen-Rollen-, Talent- & Inspect-Erkennung (`Modules/Paladin.lua`):**
  - `roleSpecs`, `treeNames`, `ReadTalentTree`, gedrosseltes `RequestInspect` (inkl. `InspectFrame`-Guard, `INSPECT_READY`-/`GROUP_ROSTER_UPDATE`-Caching) und `GetGuid` sind im Kern klassenunabhängig.
  - Nach Abschluss des Paladin-Feature-Sets und In-Game-Verifikation der Forever-Inspect-APIs als eigenes Core-Submodul (z. B. `Core/SpecInspector.lua`) auslagern.
  - Nutzen für weitere Klassen: z. B. Magier-Handel (Heiler-/Caster- vs. Melee-/Tank-Specs bei Druide/Schamane/Paladin) sowie künftige Module (Priester, Druide, Schamane).
