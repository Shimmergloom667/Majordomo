# Majordomo – Planungsnotiz: Allgemeine UI-/Core-Verbesserungen & Schamanen-Modul

Stand: 2026-12-28 · Zielplattform: WoW Forever (`Interface: 16001`, Midnight-Retail-Client, Lua 5.1)

Diese Planungsnotiz bündelt die gesammelten Ideen für die Weiterentwicklung von **Majordomo** — strikt getrennt in **klassenübergreifende UI-/Core-Verbesserungen** (Teil A) und das **Schamanen-Modul (`Modules/Shaman.lua`)** (Teil B), ergänzt um bewusste **Abgrenzungen** (Teil C) sowie eine **`ForeverProbe`- & DB2-Prüfliste** vor dem Baustart (Teil D).

> **Grundsätze:** Clean-Room-Eigenentwicklung (keine Übernahme fremden Codes oder fremder Assets), klare Trennung `Core/` vs. `Modules/` (siehe [`core-vs-modules.md`](core-vs-modules.md)), konsequente Blizzard-Compliance (offener Lua-Code, keine Werbung/Spendenhinweise im Spiel) und strikte Vermeidung von Combat-Lockdown-Taint. Ungeprüfte WoW-Forever-Annahmen sind explizit als `[offen]` markiert, bereits empirisch geprüfte Fakten als `[Test]`.

---

## Teil A – Allgemeine UI- & `Core/`-Verbesserungen (für alle Klassen)

### A1. Leiste, Buttons & Status-Anzeige (`Core/UI.lua`, `Core/SecureButtons.lua`, `Core/BuffScanner.lua`)

| Priorität | Feature | Beschreibung & Nutzen für alle Klassen |
|---|---|---|
| **Hoch** | **Rahmenlose Mini-Leiste (`no frame`)** | Optionale Checkbox *„Rahmen & Hintergrund ausblenden“*, damit die Mini-Leiste bündig wie eine ActionBar (z. B. neben EllesmereUI) schwebt. |
| **Hoch** | **Deckkraft-Slider (`Opacity`) + Auto-Highlight** | Konfigurierbare Grund-Deckkraft im Ruhezustand (z. B. 35–100 %) + Schalter *„Volle Deckkraft bei Warnung/Aktivität“* (springt auf 100 %, sobald ein Buff fehlt, ausläuft oder ein Totem/CD aktiv ist). |
| **Hoch** | **Schlanker Laufzeit-Balken (`Duration Bar`)** | Optionaler 3-px-Fortschrittsbalken direkt unter (oder links neben) jedem Buff-/Totem-Button. Nutzt direkt die seit `v0.7.1` vorhandene `duration` & `expirationTime` (stark u. a. für Krieger-*Battle Shout*, Magier-Rüstung, Paladin-Segen, Druiden-Dornen, Schamanen-Totems). |
| **Hoch** | **Nativer Cooldown-Sweep (`Clock Sweep`)** | Echtes Blizzard-`Cooldown`-Overlay auf Action-Buttons (nützlich für Druiden-*Rebirth*, Schamanen-*Mana Tide*/*Ankh*/*Grounding*, Paladin-CDs). |
| **Hoch** | **`BuffScanner`: Aufladungen (`applications`)** | `Core/BuffScanner.lua` reicht `aura.applications` (Stacks/Charges) mit durch — ermöglicht farbcodierte Aufladungs-Badges (Schamanen-Schilde, künftig z. B. Priester *Inner Fire*). |
| **Mittel** | **4-Eckpunkte-Gruppenanzeige auf Icons** | 4 kleine, dunkel umrandete Eckpunkte für `party1..4` direkt auf Buff-/Totem-Buttons: **Klassenfarbe** = hat Buff / in Reichweite, **Rot** = fehlt. Modus wählbar: *Aus* / *Alle Punkte* / *Nur fehlende* (im Raid Fallback auf kompakten Zähler; skaliert automatisch mit `24–64 px` Icon-Größe). |
| **Mittel** | **Ungelernte Buttons automatisch ausblenden** | Noch nicht gelernte optionale Utility-/Cooldown-Buttons auf der Leiste automatisch ausblenden (hält das UI beim Leveln sauber). |
| **Niedrig (Polish)** | **Dezente Button-Effekte (`AnimationGroup`)** | Ein einzelner Opt-in-Schalter (*„Dezent animieren bei Ablauf/Warnung“*): sanftes Pulsieren bei bald ablaufendem Buff, kurzes Aufblitzen/Wackeln beim Auslaufen. GPU-beschleunigt über WoWs native `AnimationGroup` (keine 20 Einzelregler). |

### A2. Bedienung, Layout, Einstellungen & Onboarding (`Core/Settings.lua`, `Core/UI.lua`)

- **Generisches „Sichtbare Aktionen“-Toggle-Grid:**
  Zweispaltige Icon-Pills (grau = aus, farbig + Rahmen = an) zentral im `Core/` über `action.key` (`MajordomoDB.hiddenActions[moduleId][key]`). Jeder Spieler kann einzelne Buttons seines Klassenmoduls ausblenden, ohne dass Klassenmodule dafür Sonderlogik brauchen.
- **Sichtbarkeits-Regeln (Solo / Gruppe):**
  Einfache Schalter *„In Gruppen/Raids anzeigen“* und *„Solo anzeigen“* (optional *„Im Kampf ausblenden“*).
- **Einheitlicher Layout-/Verschiebe-Modus (`/md unlock`):**
  Schmale Steuerleiste oben (`Einrasten`, `Raster`, `Alle zurücksetzen`, `Fertig`) + beschriftete blaue Drag-Boxen mit eigenem `Reset`-Knopf für alle Majordomo-Anker (Vollfenster, Mini-Leiste, Warn-Toast, künftige Alerts). Ersetzt den Umweg über `/md reagents test` zum Verschieben des Toasts.
- **Hover-Keybind-Modus (`/md bind`):**
  Über beliebige Majordomo-Buttons hovern, Taste (+ `Shift`/`Ctrl`/`Alt`) drücken, `Esc` löscht die Bindung (via `SetOverrideBindingClick`, außerhalb des Kampfs). Besonders hilfreich für Totems und *Battle Shout*, ohne eigene Makros pflegen zu müssen.
- **Settings-Redesign (linke Sidebar + Live-Preview):**
  - Linke Navigationsleiste mit `Media/Icon.tga`, Version, Quick-Buttons (`Layout entsperren`, `Keybind-Modus`) und **5–6 schlanken Kategorien**: *Allgemein*, *Aussehen & Leiste*, *Vorräte & Händler*, *Warnungen & Ready Check*, *<Aktive Klasse>*, *Profile*.
  - Gruppierte Sektions-Karten mit modernen flachen Toggle-Switches, `Seite zurücksetzen`-Button und visuellen **Mini-Skizzen-Karten** (reine `CreateTexture()`-Grafik, keine externen Assets) für Themes, Vollfenster/Mini-Leiste und Auswahlmenü-Stile (`Radial`/`Flyout`/`Expand`) inkl. Hover-Vorschau.
  - **Zuklappbares `[Preview]`-Panel** rechts am Settings-Fenster, das Änderungen live zeigt.
  - **Profile (Export/Import)** über Forevers natives `C_EncodingUtil` (`CBOR` + `CompressString` + `Base64`, bereits `[Test]`), ganz ohne Fremd-Bibliotheken.
- **Schlanke Onboarding-Tour (`/md setup`, max. 4–5 Schritte):**
  - Einmaliges Willkommens-/Update-Fenster mit `Media/Icon.tga`, `lastSeenTourVersion` in `MajordomoDB` (nie im Kampf, nie doppelte Popup-Ketten) und klarem Opt-in (*„Nichts wird geändert, bis du es auswählst“*).
  - 3-Spalten-Wizard (Schrittliste mit Haken links, Einstellungen Mitte, **animierte Live-Vorschau** rechts) straff in **4–5 Schritten**:
    1. *Look* (`Modern` / `Blizzard` / `EllesmereUI`)
    2. *Ansicht & Menüstil* (Vollfenster vs. Mini-Leiste + `Radial` / `Flyout` / `Expand`)
    3. *Vorräte & Händler* (Warnungen & Top-Up)
    4. *Klassen-Defaults* (optional; nutzt `Core/SpecInspector` zur automatischen Spec-Vorauswahl)
    5. *Fertig* (Verweis auf `/md config` & `/md setup`)
  - Presets im Setup zeigen nur sofort begreifbare Layout-/Look-Entscheidungen — keine Liste unerklärter Fachbegriffe vorweg.
- **Hover-Flyout-Trigger (`Core/FlyoutMenu.lua`, `[offen]`):**
  Optionaler Hover-Öffner zusätzlich zum Rechtsklick — perspektivisch inkl. `SecureHandlerEnterLeaveTemplate`, falls In-Combat-Flyouts in WoW Forever sauber und taintfrei laufen (erst per `ForeverProbe` prüfen).

### A3. Housekeeping-Events, In-Combat-Timer & Benachrichtigungen

- **Generisches `Core/Toast.lua` (Extraktion aus `Core/ReagentManager.lua`):**
  Den bereits vorhandenen, themefähigen und verschiebbaren Majordomo-Toast (inkl. Kanalwahl `Toast` / `Banner` / `Info-Text` / `Aus`) in ein wiederverwendbares Core-Modul auslagern.
- **In-Combat-Cast-Timer für zeitbasierte Kurz-Buffs (z. B. Krieger *Battle Shout*, Totems, Waffen-Imbues):**
  - Laut Live-Test (`[Test]`, Build `71542`) liefert `UNIT_SPELLCAST_SUCCEEDED` für `"player"` **auch im Kampf** eine normale, lesbare `spellID` (`plain`).
  - Zusammen mit der Out-of-Combat-`expirationTime` aus `BuffScanner` und dem `v0.7.1`-Countdown-Ticker kann Majordomo zeitbasierte Kurz-Buffs **völlig taintfrei und ohne Cooldown-Manager-Hacks** im Bosskampf weiterzählen, beim Nachcasten zurücksetzen und per opt-in `Core/Toast` / Button-Effekt vor Ablauf warnen.
- **Ready-Check-Wächter (`READY_CHECK`):**
  Optionaler, rein kampfsicherer Check beim Start eines Ready Checks: Prüft den Zustand des aktiven Klassenmoduls (z. B. fehlende Rüstung, Segen, Aura, Dornen, *Battle Shout*, Waffenverzauberung, Schild, knappe Reagenzien oder fehlende Totem-Items) und meldet offene Punkte kompakt über `Core/Toast`.

### A4. Gruppen-/Raid-Koordination, Dispel & Architektur (Phase 2/3)

- **Klassenübergreifendes `Core/RaidAssign` (Paladin + Schamane + weitere Klassen):**
  - Gemeinsames Zuweisungsfenster über `C_ChatInfo.SendAddonMessage` (`PARTY`/`RAID`) + `C_EncodingUtil` (sparsam gesendet, keine Dauerpings).
  - Abdeckungs-Kopfzeile + Konflikt-Badges (`CLASH` / `RAID`), Spielerzeilen mit Spec & Gruppe aus `Core/SpecInspector`, Klick/Mausrad-Wechsel, `Auto-Assign`, `Clear`, `Refresh` und Berechtigungsmodell (eigene Zeile immer, Raid-Lead/Assist alle, optional `Free Assign`).
  - **Verbesserung gegenüber reinen Addon-Listen:** Mitspieler *ohne* Majordomo trotzdem grau in der Liste anzeigen (*„kein Addon“*), damit sie bei der Einteilung nicht übersehen werden.
- **Klassenübergreifende Raid-Callouts (`Core/RaidCallouts`, `[offen]`):**
  Struktureller Vorteil von Majordomo als All-Klassen-Suite: Raidleiter jeder Klasse haben das Addon ohnehin installiert und können per Klick gezielte Alerts (über `Core/Toast`) für *Mana Tide Totem*, *Innervate*, *Rebirth*, *Power Infusion* oder *Blessing of Protection* auslösen. **Voraussetzung:** Live-Test in `ForeverProbe`, ob `C_ChatInfo.SendAddonMessage` in Forever während eines laufenden Bosskampfs zugestellt wird (`[offen]`).
- **Klassenübergreifender Dispel-/Cleansing-Helfer (`[offen]`):**
  Optionaler Alert (besonders wertvoll für Nicht-Heiler wie Magier, Schamane, Druide, Vergelter) für Flüche, Gifte, Krankheiten und ggf. offensives *Purge*/*Dispel*. Da Addons wie Decursive in Forever laufen, sind offizielle Filter (`HARMFUL|RAID_PLAYER_DISPELLABLE`) vielversprechend — exakte Rückgabewerte (`plain` vs. `SECRET`) vorab per `ForeverProbe` im Dungeon-Kampf prüfen.
- **Langfristige Architektur-Option (`LoadOnDemand`):**
  Vorerst bleibt alles in einem schlanken `Majordomo`-Addon (inaktive Klassenmodule kosten 0 CPU). Sobald Config-UI + Onboarding-Tour stark wachsen, ist **`Majordomo_Options`** (`## LoadOnDemand: 1`, `## Group: Majordomo`) als einziges optionales Sub-Addon sinnvoll — aber **keine** Aufspaltung in 15 Mini-Sub-Addons.

---

## Teil B – Schamanenmodul-spezifische Planung (`Modules/Shaman.lua`)

### B1. Startpaket (v1)

1. **4 Element-Totem-Slots (`Erde`, `Feuer`, `Wasser`, `Luft`) im *Normal*-Stil:**
   - Farbcodierung in den 4 Elementfarben (Erde = Braun, Feuer = Rot/Orange, Wasser = Blau, Luft = Hellgrau/Weiß) für Ränder & Laufzeit-Balken.
   - Rechtsklick-Auswahlmenü (`Core/FlyoutMenu`) pro Element mit allen gelernten Totems dieses Elements (*Linksklick = stellen + wählen, Rechtsklick = Standard setzen*).
   - **Normal-Stil-Verhalten:** Der gesetzte Standard bleibt im Slot verankert; wird situativ ein anderes Totem desselben Elements gestellt (z. B. *Tremor* statt *Strength of Earth*), wird das aktive Totem samt Restlaufzeit sauber hervorgehoben, ohne den Standard zu überschreiben.
   - 4-Eckpunkte-Gruppenanzeige + Tooltip-Namensliste für Gruppenmitglieder in/außer Reichweite (im Rahmen der verifizierten APIs).
2. **Nativer 1-Klick-Totem-Set-Button (`Call of the Elements` / `Ancestors` / `Spirits`):**
   - WoW Forever bietet nativ die 3 Blizzard-Totem-Sets ab **L20** (*Call of the Elements*), **L30** (*Call of the Ancestors*) und **L40** (*Call of the Spirits*) `[offen – Spell-IDs & APIs noch live verifizieren]`.
   - Ab L20 stellt 1 Klick über `SecureActionButtonTemplate` das komplette 4er-Set (Rechtsklick-Menü wechselt zwischen den gelernten Sets).
   - Bidirektionale Synchronisation (strikt außerhalb `InCombatLockdown()`) zwischen den 4 Majordomo-Element-Slots und Blizzards MultiCast-Set-Slots.
3. **Schilde (`Lightning Shield` / `Water Shield`):**
   - Ein gemeinsamer Schild-Button mit Rechtsklick-Auswahl zwischen *Lightning Shield* und *Water Shield* (`408510` bereits `[Test]` in Forever gesichtet).
   - Aufladungszahl (`applications`) direkt als farbcodiertes Badge: `3+` grün/blau (`ok`), `2` gelb (`warn`), `1` rot (`alert`).
   - Out-of-Combat-Tracking sicher über `Core/BuffScanner`.
4. **Waffenverzauberungen (`Weapon Imbues`):**
   - Unterstützung für *Rockbiter*, *Flametongue*, *Frostbrand*, *Windfury* (Auswahl per Rechtsklick-Menü; Prüfung über `GetWeaponEnchantInfo()`).
   - **Dual-Wield-Ansicht:** Bei Zweihand/Schild normales Einzel-Icon; bei zwei Einhandwaffen (Verstärker) geteiltes MH/OH-Icon mit getrennter Laufzeit-/Statusanzeige.
5. **Utility & Reagenzien (`Core/ReagentManager`-Integration):**
   - **Ankh / Reincarnation:** Bestands-Badge + Cooldown-Anzeige; `Ankh` (`17030`, 5er-Stack bereits `[Test]` in Build `71542`) direkt an `Core/ReagentManager` (Warn-Toast & Händler-Top-Up) angebunden.
   - **Totemic Recall:** Eigener Utility-Button (automatisch ausgeblendet, solange noch nicht gelernt).
   - **Weitere Reagenzien (vor Baustart in DB2 prüfen):** *Shiny Fish Scales* (`17057`, *Water Breathing*) und *Fish Oil* (`17058`, *Water Walking*).
   - **Ready-Check-Beitrag:** Prüft Waffenverzauberung (MH/OH), aktives Schild, Ankh-Vorrat und vorhandene Element-Totem-Items im Inventar (Erd-/Feuer-/Wasser-/Lufttotem).

### B2. Ausbaustufen für Schamanen (Phase 2)

- **Totem zerstört vs. regulär abgelaufen:** Über `PLAYER_TOTEM_UPDATE` erkennen, wenn ein Totem verschwindet, obwohl laut Timer noch Restlaufzeit übrig war → optionaler Hinweis über `Core/Toast` / Button-Effekt (kein Combat-Log nötig).
- **Optionales Hover-Flyout (ggf. im Kampf):** Schnelles Stellen situativer Totems (*Tremor*, *Grounding*, *Earthbind*, *Cleansing*) — erst nach `ForeverProbe`-Test von `SecureHandlerEnterLeaveTemplate`.
- **Pulse-Indikator (Nice-to-have):** Feiner Puls-Balken für periodische Totems (*Tremor*, *Cleansing*, *Mana Spring*) nach Verifikation der Forever-Pulsintervalle.
- **Totem-Assignments & Raid-Callouts:** Anbindung an `Core/RaidAssign` (inkl. Resistenz-Bedarf) und `Core/RaidCallouts` (*Mana Tide Totem*).
- **Bewertung Mid-Fight-Schild-Warnung (`[offen]`):** Da Blitz-/Wasserschild durch Treffer vorzeitig auf 0 Charges fallen können, hilft `UNIT_SPELLCAST_SUCCEEDED` allein nicht. Ein möglicher Hook an Blizzards *Cooldown Manager* bringt Edit-Mode-Taint- und Patch-Risiken mit sich — wird **nicht** in v1 eingebaut und erst später (falls überhaupt gewünscht und über `ForeverProbe` als sauber belegt) separat bewertet.

### B3. Erwartete WoW-Forever-Abgrenzung (vor Baustart per DB2 gegenprüfen `[offen]`)

Voraussichtlich **nicht** in WoW Forever enthalten (spart TBC-Ballast):
- *Earth Shield*, *Bloodlust / Heroism*, *Drums of Battle*, *Totem of Wrath*, *Wrath of Air*, *Fire Nova Totem*, *Earth / Fire Elemental*.

---

## Teil C – Bewusst NICHT übernommene Ideen (Scope & Blizzard-Policy)

| Bereich | Bewusst gestrichen | Begründung |
|---|---|---|
| **Totem-Bar-Stile** | 8 parallele Bar-Stile (`Dynamic`, `Single`, `Compact`, `Dropped`, `Grid`, `Totem Rows` …) | Overkill für Majordomo; *Normal*-Stil + unsere bestehende Vollfenster/Mini-Leiste decken den Bedarf sauber ab. |
| **Zusatz-HUDs** | Schwebende Shield-Charge-Zahl, separates `Totem Coverage`-Namensfenster, `Totem Range` für fremde Totems | Zu viel UI-Gewusel; in Majordomo reichen Eckpunkte + Hover-Tooltip. |
| **Combat-/Bossmod-Features** | Target-DoT-/Rotations-Tracker (*Flame/Frost Shock*, *Stormstrike*), Mob-Datenbank-*Tremor Reminder*, PvP-*Totem Plates* | Gehört zu Nameplates/Bossmods (DBM/BigWigs); zudem sind `UnitName` auf `target`/`nameplateX` in Dungeons laut `[Test]` `SECRET`. |
| **Settings & Onboarding** | 21-Schritte-Tour, 12–20 Detailregler pro Balken/Effekt, 25 Sidebar-Unterpunkte, 15 kleinteilige Sub-Addons, Live-CPU-Meter | Majordomo bleibt schlank, übersichtlich und mit einem Ordner leicht wartbar. |
| **Blizzard-Policy (No-Go)** | Patreon-/Spenden-Buttons, Supporter-Listen, Discord-Werbebanner im Spiel | Verstößt gegen Blizzards Add-On-Policy und unsere `AGENTS.md`. |

---

## Teil D – `ForeverProbe`- & DB2-Prüfliste vor Baustart von `Modules/Shaman.lua`

Bevor die erste Zeile Code für `Modules/Shaman.lua` (oder kampfrelevante Core-Erweiterungen) entsteht, klären wir folgende Punkte empirisch gegen die Forever-DB2, `wow-ui-source-forever` und live im Spiel (u. a. am Level-28-Schamanen):

1. **Forever-DB2 & Spellbook (alle Schamanen-IDs):** `[offen]`
   - Vollständige Spell-ID- und Rang-Tabellen für alle Totems (Erde/Feuer/Wasser/Luft), Schilde (*Lightning Shield*, *Water Shield* `408510`), Waffenverzauberungen (*Rockbiter*, *Flametongue*, *Frostbrand*, *Windfury*), *Call of the Elements/Ancestors/Spirits*, *Totemic Recall*, *Reincarnation*, *Ancestral Spirit*, *Water Breathing/Walking*, *Cure Poison/Disease*.
   - Prüfen, welche Totems in WoW Forever **raidweit** vs. nur **gruppenweit** wirken.
   - Prüfen, welche Totems/Spells Forever-spezifische IDs haben und ob *Shiny Fish Scales* / *Fish Oil* noch Reagenzien sind.
   - Abgleichen, welche TBC-Spells (Abschnitt B3) tatsächlich fehlen.
2. **Native Totem- & Waffen-APIs (`wow-ui-source-forever` + `ForeverProbe`, auch im Kampf!):** `[offen]`
   - `GetTotemInfo(1..4)` & `PLAYER_TOTEM_UPDATE`: Rückgabewerte (`haveTotem`, `name`, `startTime`, `duration`, `icon`) außerhalb **und im Kampf** (`plain` vs. `SECRET`).
   - `GetWeaponEnchantInfo()`: Rückgabewerte für MH & OH außerhalb **und im Kampf** (`plain` vs. `SECRET`).
   - MultiCast-/Totem-Set-APIs (`GetMultiCastTotemSpells`, `SetMultiCastSpell`, Action-Slots `133..144`, `MultiCastActionBarFrame` etc.) im Forever-Client prüfen.
3. **Gruppen-Reichweite & Auren im Dungeon-Kampf (`ForeverProbe`):** `[offen]`
   - `UnitInRange(unit)` und `C_Spell.IsSpellInRange(spellID, unit)` auf `party1..4` im Dungeon-Kampf (`plain` vs. `SECRET`).
   - `C_UnitAuras` mit gezielten Filtern (`"HELPFUL|PLAYER"` und `"HARMFUL|RAID_PLAYER_DISPELLABLE"`) sowie `C_LossOfControl` im Dungeon-Kampf testen.
4. **In-Combat-Flyout & Addon-Kommunikation (`ForeverProbe`):** `[offen]`
   - `SecureHandlerEnterLeaveTemplate` (Hover-Flyout im Kampf) auf Taint-Freiheit in Forever prüfen.
   - `C_ChatInfo.SendAddonMessage` (`PARTY`/`RAID`) während eines laufenden Dungeon-/Bosskampfs testen (entscheidet, ob Raid-Callouts im Kampf funktionieren).
