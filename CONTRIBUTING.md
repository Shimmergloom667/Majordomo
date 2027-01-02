# Contributing to Majordomo – Klassenmodule entwickeln

Diese Anleitung beschreibt, wie neue Klassenmodule in **Majordomo** gebaut werden (Referenz-Implementierung: `Modules/Mage.lua`, Starter-Skelett: `Modules/Paladin.lua`).

Für das generelle Workspace-Setup (die 3 Repos nebeneinander, VS Code + Copilot, AddOns-Verlinkung, `ForeverProbe`) siehe `../wow-forever-addons/docs/onboarding.md`.

---

## 1. Architektur-Prinzip: `Core/` vs. `Modules/`

- **`Core/`** ist klassenunabhängig: Event-Loop, `MajordomoDB`, UI (Vollfenster + Mini-Leiste), 3 Themes (`modern`, `blizzard`, `ellesmere`), Rechtsklick-Auswahlmenüs (`radial`, `flyout`, `expand`), `SecureButtons`, `BuffScanner`, `SpellUtil`, `TradeManager`, `Settings`.
- **`Modules/<Class>.lua`** enthält alles Klassenspezifische (Zauber-/Rangtabellen, Klassen-Status, Action-Descriptoren, optionale Slash-Befehle/Trade/Announce) und registriert sich am Dateiende mit:
  ```lua
  ns.RegisterModule("PALADIN", paladinModule)
  ```
  Der Schlüssel ist der englische `classFile`-Name aus `UnitClass("player")` (`"MAGE"`, `"PALADIN"`, `"PRIEST"`, `"WARLOCK"`, …).
- Neue Moduldateien müssen in `Majordomo.toc` eingetragen werden.
- **Fenster-Layering:** Jedes angedockte Majordomo-Fenster übernimmt die Frame-Strata seines Ankerfensters und erhält einen kleinen positiven Frame-Level-Versatz (standardmäßig `+1`), damit es davor liegt. Keine feste Strata wie `DIALOG` oder `HIGH` für angedockte Fenster verwenden. Beispiele: Flyout → Majordomo-Hauptfenster, Wardrobe-Seitenleiste → `CharacterFrame`. Bei dynamischen Host-Levels das Layering beim Anzeigen erneut abgleichen; interne Inhalte bleiben relativ zum jeweiligen Addon-Fenster gestaffelt.
- **Faustregel:** Wenn ein Feature nur eine Klasse betrifft, gehört es nach `Modules/<Class>.lua`. Nur wenn mehrere Klassen es brauchen (z. B. `BuffScanner.ScanGroupByClass`), gehört es nach `Core/`. Vor Änderungen an `Core/` oder dem `MajordomoDB`-Schema bitte kurz abstimmen (PR / Absprache).
- **Lebende Architektur-Notiz:** Konkrete Abgrenzung, Timing-Regel („im Modul reifen lassen → bei Stabilität oder 2. Klasse in `Core/` extrahieren“) und aktuelle Extraktions-Kandidaten stehen in [`docs/core-vs-modules.md`](docs/core-vs-modules.md).
- **Roadmap (UI-/Core-Optimierungen & Schamanen-Modul):** Gemeinsame Planungsnotiz für allgemeine UI-/Core-Verbesserungen, das Schamanen-Modul (`Modules/Shaman.lua`), bewusste Abgrenzungen und die `ForeverProbe`-Prüfliste siehe [`docs/shaman-and-ui-roadmap.md`](docs/shaman-and-ui-roadmap.md).

---

## 2. Modul-Schnittstelle (Contract)

Ein Modul ist eine Lua-Tabelle mit folgenden Pflicht- und Optional-Feldern:

### Pflichtfelder & -funktionen
| Feld / Funktion | Beschreibung |
|---|---|
| `id` | Klassen-ID, z. B. `"PALADIN"` |
| `displayName` | Lokalisierter Klassenname aus `ns.L`, z. B. `L.MODULE_PALADIN_NAME` |
| `OnInitialize(core)` | Initialisiert Default-Werte unter `core.db.moduleConfig[id]` und baut Spell-ID-Sets (`core.SpellUtil.BuildSpellIdSet`) |
| `RefreshState(core, reason)` | Aktualisiert den internen Zustand (bekannte Zauber, Reagenzien, Buff-Scans). Wird **strikt außerhalb `InCombatLockdown()`** gerufen |
| `GetActionDescriptors(core)` | Liefert eine geordnete Liste von Action-Descriptoren für Hauptfenster & Mini-Leiste (siehe Abschnitt 3) |

### Optionale Funktionen
| Funktion | Beschreibung |
|---|---|
| `GetSummaryStatus(core)` | Liefert `{ text = "...", color = { r, g, b } }` für die Fußzeile |
| `GetHelpLines(core)` | Liefert eine Liste lokalisierter Hilfetexte für `/md help` |
| `HandleSlashCommand(core, cmd, arg)` | Behandelt klassenspezifische `/md <cmd>`-Befehle; gibt `true` zurück, wenn der Befehl verarbeitet wurde |
| `GetAnnounceMessage(core)` | Liefert einen Chat-Text für den manuellen „Ankündigen“-Button (nur Gruppe/Raid; kein automatischer Spam) |
| `GetTradeConfig(core)`, `SetAutoTradeEnabled(core, enabled)`, `GetTradePlan(core, classFile)` | Nur für Klassen mit Handels-Automatik (wie Mage). Fehlen diese Funktionen, blenden `UI` und `Settings` alle Trade-Elemente automatisch aus |

---

## 3. Action-Descriptor-Format (`GetActionDescriptors`)

Jeder Eintrag in der zurückgegebenen Liste erzeugt eine Zeile im Vollfenster und einen Icon-Button in der Mini-Leiste:

```lua
{
    key = "aura",                       -- eindeutiger Schlüssel innerhalb des Moduls
    globalName = "MajordomoBtnPaladinAura",
    section = "auras",                  -- Gruppen-Key ("conjure", "buffs", "utility", "auras", "blessings" oder eigener Key)
    sectionTitle = L.SECTION_AURAS,     -- optional: überschreibt den Section-Titel direkt
    label = L.LABEL_AURA,               -- Titel rechts neben dem Icon (Vollfenster)
    menuTitle = L.LABEL_AURA,           -- optional: Titel im Flyout-/Expand-Menü
    spellID = 465,                      -- numerische Spell-ID für Linksklick (nil = ausgegraut / nicht gelernt)
    iconSpellID = 465,                  -- Fallback-Icon-Spell-ID, falls noch nicht gelernt
    unit = nil,                         -- Ziel-Unit für SecureAction ("player", "party1", "raid3", oder nil)
    badge = "!",                        -- Text unten rechts im Icon (z. B. Anzahl, Restdauer, "!")
    badgeColor = { 1.0, 0.35, 0.35 },   -- optional: RGB für badge
    topBadge = "DEV",                   -- Kurztext oben links im Icon (z. B. Rang "R3" oder Kürzel)
    statusText = L.LABEL_NO_AURA,       -- Statuszeile im Vollfenster
    statusColor = { 0.95, 0.42, 0.42 }, -- RGB für statusText
    borderState = "alert",              -- "normal" | "ok" | "warn" | "alert" | "selected" | "disabled"
    options = auraOptions,              -- optional: öffnet per Rechtsklick das Auswahlmenü (radial/flyout/expand)
    onSelectOption = function(opt, didCast) ... end, -- Callback nach Klick im Auswahlmenü
    onRightClick = function(btn) ... end,            -- eigener Rechtsklick-Handler (nur wenn options == nil)
    tooltipBuilder = function(btn, tooltip) ... end, -- zusätzliche Tooltip-Zeilen
}
```

### Format der `options`-Einträge (Rechtsklick-Auswahlmenü)
```lua
{
    key = "DEVOTION",
    label = L.PALADIN_AURA_DEVOTION,
    shortLabel = "DEV",
    badge = "",                 -- optional (z. B. Reagenzien-Anzahl)
    spellID = 465,              -- numerische Spell-ID (nil = nicht gelernt / deaktiviert)
    iconSpellID = 465,
    unit = nil,                 -- Ziel-Unit für Linksklick-Cast
    learned = true,
    selected = true,            -- markiert aktuellen Standard blau
    extraLine = nil,            -- optionale Zusatzzeile im Tooltip
}
```
Im Auswahlmenü gilt automatisch: **Linksklick** zaubert (echter `SecureActionButton`) + setzt Standard, **Rechtsklick** setzt nur Standard.

---

## 4. Hilfsfunktionen auf `core` (`ns`)

- **`core.SpellUtil`:**
  - `IsSpellKnownSafe(spellID)` – `pcall`-geschützte Prüfung via `IsSpellKnown`
  - `GetHighestKnownSpell(rankList)` – läuft absteigend über `{ { rank = 1, spellID = ... }, ... }`
  - `GetSpellMeta(spellID)` – Name & Icon über `C_Spell.GetSpellInfo`
  - `BuildSpellIdSet(listOfRankLists)` – erzeugt `{ [spellID] = true }` für den `BuffScanner`
  - `ScanSpellBookByPrefixes(prefixes)` – dynamischer `C_SpellBook`-Scan (nützlich für Forever-spezifische Zauber)
- **`core.BuffScanner`:** (alle Funktionen geben im Kampf strikt `nil` zurück!)
  - `ScanSelf(validSpellIdSet, thresholdSeconds)`
  - `ScanGroup(validSpellIdSet, eligibleClassSet, thresholdSeconds)`
  - `ScanGroupByClass(spellSetByClass, defaultSpellSet, thresholdSeconds)` – ideal für klassenspezifische Paladin-Segen (`{ WARRIOR = mightSet, PRIEST = wisdomSet, ... }`); liefert zusätzlich `missingByClass[classFile]`
- **Weitere Helpers:** `core.IsInCombat()`, `core.RequestRefresh(reason)`, `core.FormatDuration(seconds)`, `core.Print(text)`, `core.CopyTable(tbl)`

---

## 5. Wichtige WoW-Forever-Regeln (`Interface: 16001`)

1. **Keine Kampf-Automatisierung, kein Taint:**
   - Niemals `SetAttribute`, `Show`/`Hide` auf Secure-Frames oder `C_UnitAuras` während `InCombatLockdown()` aufrufen (`C_UnitAuras` wirft im Kampf Fehler / Secret Values).
   - Zauber werden **immer** über numerische Spell-IDs auf `SecureActionButtonTemplate` gebunden (nie lokalisierte Namen, wegen `deDE`/`enUS` und Zauberrängen).
2. **Keine ungetesteten Fakten als sicher markieren:**
   - Spell-IDs immer gegen die Forever-Client-DB2 (`wago.tools`, Produkt `wowf`) **und/oder** mit `ForeverProbe` (`/probe verify`, `/probe cast <id> player`) verifizieren; ungeprüfte IDs klar als `untested in Forever` kommentieren.
3. **Lokalisierung:**
   - Alle sichtbaren Strings in `Locale.lua` sowohl für `enUS` **als auch** `deDE` pflegen.
4. **Blizzard-Compliance & Datenschutz:**
   - Offener Lua-Code, keine Blizzard-Assets ins Repo, keine Werbung/Spendenaufrufe, keine echten Charakternamen von Mitspielern in Commits, Logs oder Beispielen.

---

## 6. Fahrplan für `Modules/Paladin.lua` (Starter-Skelett → v1)

Ein lauffähiges Minimal-Gerüst liegt bereits in `Modules/Paladin.lua` (Auren, Einzel-Segen, Zorn-der-Gerechtigkeit-Toggle). Empfohlene nächste Schritte:

1. **In-Game-Laufzeitverhalten in WoW Forever prüfen:**
   - Die Paladin-Spell- und Item-IDs (alle 6 Auren, `Might`/`Wisdom`/`Kings` inkl. Großer Segen, `Righteous Fury` `25780`, `Symbol of Kings` `21177`, `Symbol of Divinity` `17033`) sind per DB2 **und** Live-Client (`/fp verify`, Build `71542`) verifiziert; `Blessing of Salvation` (`1038`), `Light` (`19977–19979`) und `Sanctuary` (`20911–20914`) existieren in Forever nicht (`GetSpellInfo == nil`).
   - Im Spiel auf einem Paladin noch Live-Cast (`/probe cast <id> player`), Aura-IDs und Inspect-Ergebnisse gegenprüfen.
2. **Große Segen (Greater Blessings) & Reagenzien:**
   - Analog zu Arkane Intelligenz vs. Arkane Brillanz in `Modules/Mage.lua` zwischen Einzel- und Großem Segen umschaltbar machen (`Greater Blessing of Might` `25782`/`25916`, `Wisdom` `25894`/`25918`, `Kings` `25898`; *Symbol of Kings* `21177` als Badge anzeigen).
3. **Mehrere Paladine:**
   - Segen-Zuweisungen und weitere Prioritäten zwischen Paladinen koordinieren.
4. **Optional:** Siegel-Auswahlbutton (Rechtsklick-Menü), manueller Paladin-Announce (`GetAnnounceMessage`).

### Segen-Prioritäten (PvE)

In Gruppen mit bis zu fünf Spielern und genau einem Paladin wird die erste
Priorität verwendet. Das Wirken erfolgt per Klick; ist der beste Segen nicht
gelernt, wird kein Ersatz vorgeschlagen. Spezialisierung und Rolle werden nach
Möglichkeit automatisch erkannt und können per `/md blessing` manuell gesetzt
werden. Die weiteren Prioritäten und die Abstimmung mehrerer Paladine sind
geplant, aber noch nicht implementiert. `–` bedeutet keinen weiteren Segen.

| Klasse / Spezialisierung | 1. Priorität | 2. Priorität | 3. Priorität |
|---|---|---|---|
| Krieger (Schaden) | Macht | Könige | – |
| Krieger (Tank) | Könige | Macht | – |
| Paladin (Vergeltung) | Könige | Macht | Weisheit |
| Paladin (Schutz) | Könige | Weisheit | Macht |
| Paladin (Heilig) | Weisheit | Könige | – |
| Jäger | Könige | Weisheit | – |
| Schurke | Macht | Könige | – |
| Priester (Heilig / Disziplin) | Weisheit | Könige | – |
| Priester (Schatten) | Weisheit | Könige | – |
| Schamane (Wiederherstellung) | Weisheit | Könige | – |
| Schamane (Elementar) | Weisheit | Könige | – |
| Schamane (Verstärkung) | Macht | Könige | Weisheit |
| Magier | Weisheit | Könige | – |
| Hexenmeister | Könige | Weisheit | – |
| Druide (Wiederherstellung) | Weisheit | Könige | – |
| Druide (Gleichgewicht) | Weisheit | Könige | – |
| Druide (Wildheit, Schaden) | Könige | Macht | – |
| Druide (Wildheit, Tank) | Könige | Macht | – |

Die Abstimmung mehrerer Paladine soll kompatible Addon-Versionen koordinieren.
Ohne kompatible Version soll ein Hinweis erscheinen und anhand sichtbarer
Segen bestmöglich fortgefahren werden. Ob unterschiedliche Segen von zwei
Paladinen gleichzeitig bestehen bleiben und welche Inspect-Ergebnisse Forever
liefert, ist noch im Spiel zu prüfen. Die automatischen Inspect-Abfragen nutzen
die [Forever-API-Referenz](https://github.com/Ketho/wow-ui-source-forever/tree/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated);
Talentbaum-Zuordnungen, Inspect-Ergebnisse und Live-Casts sind weiterhin im Spiel zu verifizieren.

Lokaler Funktionstest & Linter (Lua 5.1.5 + `luacheck`):
```powershell
luacheck .
lua tests/run_all.lua
```
`tests/ModuleContract_test.lua` lädt automatisch jedes in `Majordomo.toc` eingetragene `Modules/*.lua`-Modul und prüft Pflichtschnittstelle, Combat-Lockdown-Sicherheit und Action-Descriptoren. Klassenspezifische Tests (`tests/<Class>_test.lua`) nutzen den gemeinsamen Mock in `tests/helpers/wow_mock.lua` und werden von `tests/run_all.lua` automatisch mit ausgeführt.

---

## 7. Git-Workflow

- `main` bleibt jederzeit lauffähig.
- Neue Features/Module auf einem Feature-Branch entwickeln (z. B. `git checkout -b feat/paladin-module`) und als Pull Request gegen `main` stellen.
- Commit-Messages auf Englisch, knapp und beschreibend.
