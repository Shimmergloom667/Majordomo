# GitHub Copilot Instruktionen – Majordomo

Lies und befolge zwingend `AGENTS.md` sowie `CONTRIBUTING.md` in diesem Repository.
Übergeordnete WoW-Forever-Regeln und empirische API-Testergebnisse liegen im Nachbar-Repo `../wow-forever-addons/` (`docs/wow-forever-wissensstand.md`, `.agents/rules/`).

## Kurzfassung
- Arbeitssprache: Deutsch (Code, Bezeichner, Commit-Messages auf Englisch). Direkt, ehrlich, kein Corporate-Sprech, keine Spekulation. Keine Grokipedia-/Musk-Plattform-Quellen.
- Vor größeren Änderungen (neue Abhängigkeit, `SavedVariables`-Schemaänderung, Umbau an `Core/`) erst den Plan zeigen.
- Zielplattform: WoW Forever (`## Interface: 16001`, Midnight-Retail-Client, Lua 5.1). Moderne `C_*`-APIs nutzen, `SecureActionButtonTemplate`-Updates und `C_UnitAuras`-Scans strikt außerhalb `InCombatLockdown()`.
- Alle sichtbaren Texte über `Locale.lua` (`enUS` + `deDE`).
- Blizzard-Compliance: kostenlos, offener Lua-Code, keine Blizzard-Assets, kein „WoW“/„Warcraft“ im Namen, keine In-Game-Werbung/Spendenaufrufe, keine echten Spielernamen in Logs/Commits.

## Modul-Architektur (wichtig bei neuen Klassen wie Paladin)
- Klassenspezifische Logik gehört nach `Modules/<Class>.lua` (Referenz: `Modules/Mage.lua`, Starter-Skelett: `Modules/Paladin.lua`), registriert via `ns.RegisterModule("<CLASSFILE>", mod)` und eingetragen in `Majordomo.toc`.
- `Core/` bleibt klassenunabhängig. Nutze die vorhandenen Core-Helpers (`core.SpellUtil`, `core.BuffScanner.ScanSelf`/`ScanGroup`/`ScanGroupByClass`, Rechtsklick-Auswahlmenüs über `desc.options`).
- Ungeprüfte Spell-IDs immer als `untested in Forever` markieren, bis sie gegen die Forever-DB2 (`wago.tools`, Produkt `wowf`) und/oder mit `ForeverProbe` (`/probe verify`) verifiziert wurden.
