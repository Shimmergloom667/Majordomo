# Majordomo

Modulare Housekeeping-Suite für WoW Forever (`Interface: 16001`, Midnight-Retail-Client, Lua 5.1) – gestartet mit dem Modul **Mage**:

- Wasser & Brot beschwören über ein kompaktes, konfigurierbares Helper-UI
- Eigenbuffs & fehlende Gruppen-/Raidbuffs (z. B. Arkane Intelligenz für Manaklassen)
- Klassenabhängiges Auto-Trade (konfigurierbare Mengen Wasser/Brot je empfangender Klasse)
- Flexibles Angebot: manueller Announce-Button, Whisper-Trigger und reaktives Anhandeln

## Status

- **v0.1.0-Grundgerüst:** Suite-Core (`Core/Init.lua`), `Locale.lua` (`enUS`/`deDE`), `Modules/Mage.lua` mit Standard-Trade-Presets.
- **Nächster Schritt:** Forever-APIs und Magier-Zauber/Ränge über das parallele Diagnose-Addon `../ForeverProbe` im Spiel verifizieren, Ergebnisse in `../wow-forever-addons/docs/wow-forever-wissensstand.md` sichern und danach `BuffScanner`, `SecureButtons`, `TradeManager` und `UI` in `Majordomo` umsetzen.
