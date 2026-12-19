# Majordomo

Modulare Housekeeping-Suite für WoW Forever (`Interface: 16001`, Midnight-Retail-Client, Lua 5.1) – gestartet mit dem Modul **Mage**:

- Wasser & Brot beschwören (automatisch höchster gelernter Rang + Taschenbestand)
- Eigenbuffs (Rüstung mit Rechtsklick-Wechsel Frost-/Eisrüstung ↔ Magische Rüstung) & Gruppen-/Raidbuffs (Arkane Intelligenz für Manaklassen)
- Klassenabhängiges Befüllen im Handelsfenster (Auto-Fill bei Gruppe/Whisper + manueller Button am Handelsfenster)
- Flexibles UI: Vollfenster mit Sektionen, minimierbar zur kompakten Mini-Leiste oder komplett ausblendbar (`/md`)
- Manueller Announce-Button (nur auf Klick, nur in Gruppe/Raid)

## Slash-Befehle

- `/md` – Fenster ein-/ausblenden
- `/md show` | `/md hide` | `/md mini` – Fenster anzeigen, ausblenden oder zur Mini-Leiste minimieren
- `/md lock` – Fensterposition sperren/entsperren
- `/md reset` – Fensterposition zurücksetzen
- `/md autotrade` – Automatisches Handelsbefüllen ein-/ausschalten
- `/md armor` – Bevorzugte Magier-Rüstung wechseln (Frost-/Eisrüstung vs. Magische Rüstung)
- `/md status` – Aktives Modul, Schema-Version und Auto-Trade-Status anzeigen
- `/md version` – Version anzeigen

## Architektur

- `Locale.lua` – `enUS` und `deDE` Lokalisierung
- `Core/Init.lua` – Initialisierung, `MajordomoDB` (Schema v2), Event-Routing, Slash-Befehle
- `Core/SpellUtil.lua` – Rang-Erkennung (`IsSpellKnown`), dynamische Spell-Metadaten (`C_Spell.GetSpellInfo`), Taschen-Scanner (`C_Container` / `C_Item`)
- `Core/BuffScanner.lua` – Kampfsicherer Aura-Scanner (`C_UnitAuras`, strikt außerhalb `InCombatLockdown()`)
- `Core/SecureButtons.lua` – `SecureActionButtonTemplate`-Fabrik (`RegisterForClicks("AnyDown", "AnyUp")`, numerische Spell-IDs)
- `Core/TradeManager.lua` – `TRADE_SHOW`-Automatik, Whisper-Trigger-Tracking und manueller TradeFrame-Button
- `Core/UI.lua` – Klassenunabhängiges Vollfenster / Mini-Leiste
- `Modules/Mage.lua` – Magier-Zauber-/Item-Tabellen, Rüstungslogik und Klassen-Presets
