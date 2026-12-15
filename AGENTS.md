# Majordomo – Agenten- und Projektleitlinien

Eigenständiges Repository für die WoW-Forever-Housekeeping-Suite **Majordomo** (primär WoW Forever, gestartet mit dem Modul `Mage`).
Übergeordnete Dokumentation und Referenz-Wissensstand liegen im Hub-Repository `../wow-forever-addons` (`docs/wow-forever-wissensstand.md`).

## 1. Kommunikation & Arbeitsweise

- **Arbeitssprache:** Vorrangig **Deutsch** (Code, Bezeichner, Commit-Messages und englische Lokalisierung auf Englisch; Kommentare knapp und einheitlich).
- **Ton:** Direkt, ehrlich, ohne Corporate-Sprech, ohne Floskeln.
- **Keine Spekulation:** Unsicheres klar benennen; Fakten mit Quellen oder eigenen Tests (über `../ForeverProbe`) belegen. Keine Quellen von Grokipedia oder mit Bezug zu Elon Musk (X/Twitter, Tesla, SpaceX, Grok/xAI).
- **Fehlerkultur:** Eigene Fehler direkt fixen ohne Entschuldigungsschleifen; Denkfehler direkt ansprechen.
- **Erst fragen, erst planen:** Vor größeren Änderungen (neue Abhängigkeit, `SavedVariables`-Schemaänderung, Architektur-Umbau) zuerst den Plan zeigen.

## 2. Architektur & Technische Leitplanken (WoW Forever)

- **Zielclient:** Midnight-Retail-Client (`## Interface: 16001`, Lua 5.1) – **nicht** Classic.
- **Suite-Architektur:**
  - `Core/` enthält klassenunabhängige Infrastruktur (Init/Registry, BuffScanner, SecureButtons, TradeManager, UI, i18n).
  - `Modules/` enthält pro Klasse ein zu-/abschaltbares Modul (z. B. `Modules/Mage.lua`).
- **Moderne APIs:** Konsequent `C_*`-Namespaces nutzen (`C_ChatInfo`, `C_EncodingUtil`, `C_Item`, `C_PartyInfo`). Veraltete globale Funktionen (`GetLootMethod`, `GetItemInfo`, `C_PartyInfo.GetLootThreshold`) fehlen in Forever.
- **Midnight Secret Values & Protected Actions:**
  - Keine Kampfautomatisierung; Zauber nur per Hardware-Aktion auf `SecureActionButtonTemplate` (Anpassungen strikt außerhalb `InCombatLockdown()`).
  - Kampfdaten nicht für Logik oder Arithmetik nutzen.
- **Qualität & Sicherheit:** Taint vermeiden, `local addonName, ns = ...`, alle sichtbaren Texte über `Locale.lua` (`enUS` + `deDE`), `pcall` + Validierung an Grenzen.

## 3. Blizzard-Richtlinien & Rechtliches

- Kostenlos, offener und lesbarer Lua-Code (kein Obfuscating).
- Kein „WoW“ oder „Warcraft“ im Addon-Namen.
- Keine Blizzard-Assets (Grafiken, Icons, Texte, Musik) ins Repo kopieren.
- Keine Werbung und keine Spendenaufrufe im Spiel; keine Chat-Dauerpings (Announce nur manuell auf Klick).
- Fremde Bibliotheken nur nach Lizenzprüfung einbinden.
- Testdaten nur mit erfundenen Namen; Test-Addons (`ForeverProbe`) nach Testabenden deaktivieren.
