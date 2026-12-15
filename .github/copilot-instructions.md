# GitHub Copilot Instruktionen – Majordomo

Lies und befolge zwingend `AGENTS.md` in diesem Repository.

Kurzfassung:
- Arbeitssprache: Deutsch (Code/Bezeichner/Commits auf Englisch). Direkt, ehrlich, kein Corporate-Sprech, keine Spekulation. Keine Grokipedia-/Musk-Plattform-Quellen.
- Vor größeren Änderungen (neue Abhängigkeit, `SavedVariables`-Schemaänderung, Umbau) erst den Plan zeigen.
- Zielplattform: WoW Forever (`## Interface: 16001`, Midnight-Retail-Client, Lua 5.1). Moderne `C_*`-APIs nutzen, `SecureActionButtonTemplate`-Updates nur außerhalb `InCombatLockdown()`.
- Alle sichtbaren Texte über `Locale.lua` (`enUS` + `deDE`).
- Blizzard-Compliance: kostenlos, offener Lua-Code, keine Blizzard-Assets, kein „WoW“/„Warcraft“ im Namen, keine In-Game-Werbung/Spendenaufrufe.
