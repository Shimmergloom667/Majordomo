<img src="Media/Logo.png" width="88" align="right" alt="Majordomo Logo">

# Majordomo

Modulare Housekeeping-Suite für WoW Forever (`Interface: 16001`, Midnight-Retail-Client, Lua 5.1) mit Modulen für **alle 9 Klassen** (**Mage**, **Paladin**, **Druid**, **Shaman**, **Warrior**, **Rogue**, **Hunter**, **Warlock** und **Priest**):

- Wasser & Brot beschwören (automatisch höchster gelernter Rang + Taschenbestand)
- Eigenbuffs (Rüstung) & Gruppen-/Raidbuffs (Arkane Intelligenz / Arkane Brillanz für Manaklassen)
- Teleports & Portale über einen gemeinsamen Reise-Button (inkl. Runen-Zähler und dynamischem Spellbook-Scan für Forever-Städte)
- **Auswahlmenüs per Rechtsklick** in 3 wählbaren Stilen (`Radial`, lineares `Flyout` mit wählbarer Ausklapprichtung & Randüberwachung, `Expand-Bar`): Linksklick zaubert & wählt aus, Rechtsklick wählt nur als Standard
- **3 wählbare Looks:** `Modern`, `Blizzard` (klassischer Puristen-Look) und `EllesmereUI` (über die offizielle `EllesmereUI.RegisterSkin`-API)
- Klassenabhängiges Befüllen im Handelsfenster (Auto-Fill bei Gruppe/Whisper + manueller Button am Handelsfenster)
- Paladin: Für Gruppen- und Raidmitglieder wird ein Segen anhand von Klasse, Skillung und vorhandenen Segen vorgeschlagen; gewirkt wird per Klick.
- **Druid:** Mal/Gabe der Wildnis (inkl. Beeren-/Dornwurz-Anzeige), Dornen mit wählbarem Zielmodus (`SELF` / `TANK` / `ALL` / `OFF`), Wiederbelebung (`Revive` / `Rebirth` inkl. Toten-Scan & Samen-Zähler) und `Teleport: Moonglade` (alle 34 IDs live in Build `1.60.1.71542` verifiziert).
- **Shaman:** Totem-Set-Button (*Call of the Elements/Ancestors/Spirits* ab L20/30/40) + 4 Element-Slots im *Normal*-Stil mit bidirektionaler Blizzard-MultiCast-Synchronisation (`133–144`) und kampfsicheren Laufzeit-Timern (`UNIT_SPELLCAST_SUCCEEDED` + `GetTotemDuration`), *Totemic Recall* / *Totemic Call* (`437009`), Schilde (*Lightning* / *Water Shield* `408510`) mit farbcodiertem Aufladungs-Badge, Waffenverzauberungen (MH + Dual-Wield OH, kampfsicher über `C_Item.GetWeaponEnchantInfo`), *Ancestral Spirit* (Toten-Scan) sowie Reagenzien-Tracking (*Ankh*, *Shiny Fish Scales*, *Fish Oil* — alle IDs live in Build `1.60.1.71619` verifiziert).
- **Warrior:** *Battle Shout* (R1–R7, kampfsicherer Cast-Timer + Gruppen-Eckpunkte, defensiv *Commanding Shout* falls gelernt), Haltungs- & Prot-Schild-Wächter (`Core/SpecInspector` + Live-Stance im Kampf + Ready-Check-Warnung) sowie Munitions-/Wurfwaffen-Button mit Schnellwechsel.
- **Rogue:** Getrennte **Haupthand- & Nebenhand-Gift-Buttons** (alle klassischen Gifte + Wetzsteine, Laufzeit- & Aufladungs-Tracking im und außerhalb des Kampfs, Warnung bei niedrigen Charges, *Gifte mischen* im Rechtsklick-Menü, unterdrückt den doppelten Core-Waffenstein-Button außer beim Angeln), **Verstohlenheit** (`IsStealthed`/`GetShapeshiftForm`, kampfsicher), **Schlossknacken** inkl. Erkennung noch verschlossener Schließkassetten in den Taschen (`C_TooltipInfo.GetBagItem`, 1-Klick-Knacken) & 1-Klick-Button im Handelsfenster (Slot 7 *„Wird nicht gehandelt“*), **Wurfwaffen-Haltbarkeit** / Pfeile & Kugeln sowie Klassen-Reagenzien (*Blitzstrahlpulver*, *Blendungspulver*, *Diebeswerkzeug*, aktive Gifte — alle IDs live in Build `1.60.1.71619` verifiziert).
- **Hunter:** Aspekte (inkl. Forever-Ränge für *Aspekt des Wildtiers* & *Volltrefferaura*, Gruppen-Daze-Guard), Begleiter + integriertes 1-Klick-Füttern (`Core/PetManager.lua`, `C_PetInfo`, generischer Pet-Autocast-Switcher), *Aufspüren* (`C_Minimap.GetTrackingInfo`) und Köcher-/Munitions-Tracking (`Core/AmmoTracker.lua`).
- **Warlock:** *Dämonenhaut/-rüstung* (plus defensiv *Teufelsrüstung*), **Dämonen-Manager** (`Core/PetManager.lua`, sprachunabhängige NPC-ID-Erkennung, `Demonic Sacrifice`-Schutz, `Soul Link`-Wächter, generischer Pet-Autocast-Switcher & Gruppen-/Ready-Check-Warnungen), **Gesundheitsstein-Notfallbutton** (alle 15 Verbesserten Item-IDs, 2-min-Item-CD-Sweep + automatisches Handelsbefüllen über `TradeManager`), **Seelenstein** (Gruppen-/Raid-Buff-Scan, 30-min-CD, Heiler-priorisiertes Zielmenü & Ready-Check-Wächter), **Seelensplitter & Seelentaschen** (kampfsicher, *Seelendieb*-Rangwahl, `noShop`-Vorrats-Tracking), **Beschwörung** (*Ritual* / *Portal der Beschwörung*) sowie Utility inkl. Forever-Waffenverzauberungs-*Zauberstein* & *Feuerstein* (alle 136 IDs live in Build `1.60.1.71619` verifiziert).
- **Priest:** *Machtwort: Seelenstärke* / *Gebet der Seelenstärke* (1h-Forever-Dauer, alle Klassen), *Göttlicher Willen* / *Gebet der Willenskraft* (1h, Manaklassen-Filter), situativer *Schattenschutz* / *Gebet des Schattenschutzes* (`OFF` / `SELF` / `GROUP`), *Inneres Feuer* mit Aufladungs-Badge & niedriger-Aufladungen-Warnung, *Schattengestalt* (Hybrid aus Shapeshift + Aura + Off-Heal-Stummschaltung), *Furchtzauberschutz* (`Auto-Tank` / gepinntes Ziel / `Aus`, 30s-CD), *Seele der Macht* (Forever-Doppelbuff auf Priester + gepinnten Caster-Partner, 3m-CD), *Auferstehung* (Toten-Scan), *Utility* (*Levitieren* inkl. *Leichte Feder*, *Lichtbrunnen*, CC & Rassenzauber) sowie Kerzen-/Federn-Tracking und offensives `Strg+Linksklick`-Magiebannen im Cleansing-Grid (alle 97 IDs live in Build `1.60.1.71619` verifiziert).
- **Vorräte, Einkaufsliste, Bank-Butler & klassenübergreifende Leisten-Buttons:**
  - Togglebare Core-Buttons für alle Klassen: **Waffensteine / Zauber- & Manaöle / Angelköder** (`Core/WeaponEnhancement.lua`), **Buff Food** (`Core/BuffFood.lua`) und **Lager & Proviant** (`Core/CampConsumables.lua`: Forever-Campfire-Kits, Elixiere, Fläschchen, Schriftrollen).
  - **Smart-Munition, Wurfwaffen & Köcher (`Core/AmmoTracker.lua`):** Automatische Pfeil-/Kugel-Erkennung für Krieger, Schurken & Jäger (inkl. Zwei-Waffen-Modus & Köcher-/Beutel-Platzlogik bis `4000`) sowie Haltbarkeits-Tracking & Schnellwechsel für Wurfwaffen (`Thrown`, Slot 18).
  - **3-Tab-Einkaufsliste (`/md list`, `Core/ShoppingList.lua`):** *Vorräte* (Dauerbevorratung), *Einkauf* (Einmal-Liste ohne Warn-Toasts) und *Crafting* (direkt ans Berufe-Fenster `ProfessionsFrame` angedockt mit `+ Liste`, Material-Aggregation über Taschen, Bank & Twinks). Drag-&-Drop, Shift-Klick-Itemlink/Item-ID, **Auctionator-API-Integration** (gecachte Preise & NPC-Preise überall + 1-Klick *An Auctionator*), natives AH-Andocken (`C_AuctionHouse.SearchForItemKeys`, Mengen-Vorbelegung, *In Post*-Tracking & Briefkasten-Sync) sowie tab-sensitiver 1-Klick-Bank-Abruf (`C_Bank`).
- **Kleiderschrank / Wardrobe (`/md wardrobe`, `Core/Wardrobe.lua`, `Core/WardrobeUI.lua`):**
  - **Hybrid aus nativen Blizzard-Sets (`C_EquipmentSet`) und Situations-Layern mit Undo-Stack:** 1-Klick-Wechsel über die Leiste oder das andockbare, skalierbare Charakterfenster-Panel; Situations-Layer (Reiten, Schwimmen mit Debounce, Stadt, Zonen/Instanzen inkl. Argentumdämmerung) stellen beim Deaktivieren exakt die vorherigen Slots wieder her (inkl. Schild-Restore nach 2H-Waffen & On-Use-Trinket-Schutz).
  - **Dual-Spec-Kopplung & Ready-Check-Wächter:** Basis-Sets lassen sich an `Spec 1` / `Spec 2` oder Talentbäume koppeln (optionales automatisches Umziehen beim Spec-Wechsel + Ready-Check-Warnung bei aktivem Layer oder falschem Set) und wechseln beim Bogen-/Gewehr-Wechsel automatisch die passende Munition mit.
  - **Smart-Assistent, Stat-Gewichte & Bank-Butler:** Empirische Live-Rating-Bewertung (`GetCombatRatingBonusForCombatRatingValue`), 19 anpassbare Spec-Presets (inkl. Rogue) + Pawn-String-Import, visuelle Slot-Auswahl am Charakterbild, 1-Klick-Einlagern/Zurückholen in/aus der Bank sowie `Majordomo: <Set>`-Hinweise im Item-Tooltip.
- Flexibles UI: Skalierbares Vollfenster (`70–150 %`) und pixelgenau skalierbare Mini-Leiste (`24–64 px` Icons, Abstand & Außenrand konfigurierbar, horizontal/vertikal/mehrreihig, getrennte Positionsspeicherung für Vollfenster & Mini-Leiste, Drag-Griff & Alt+Drag), Einstellungsfenster mit Sidebar & Live-Vorschau, 7-Schritte-Onboarding-Tour (`/md setup`), Minimap-Button (Sammler-, LDB-/LibDBIcon- & Addon-Compartment-kompatibel) oder komplett ausblendbar (`/md`)

## Slash-Befehle

- `/md` – Fenster ein-/ausblenden
- `/md show` | `/md hide` | `/md mini` – Fenster anzeigen, ausblenden oder zur Mini-Leiste minimieren
- `/md config` – Einstellungsfenster öffnen (inkl. Live-Vorschau & Profil-Export/-Import)
- `/md setup` – 7-Schritte-Einrichtungstour öffnen
- `/md unlock` – Layout-/Verschiebe-Modus für alle Majordomo-Anker öffnen
- `/md bind` – Hover-Keybind-Modus für Majordomo-Buttons öffnen
- `/md readycheck` – Ready-Check-Prüfung manuell auslösen
- `/md theme modern|blizzard|ellesmere` – UI-Look wechseln
- `/md menu radial|flyout|expand | full left|right | mini up|down|left|right` – Auswahlmenü-Stil & -Richtung wechseln
- `/md bar horizontal|vertical|auto|2-12|size 24-64|gap 0-16|pad 0-16|reset` – Mini-Leiste ausrichten, Umbruch, Icon-Größe, Abstand oder Außenrand setzen
- `/md scale 70-150|reset` – Skalierung des Vollfensters setzen (Prozent)
- `/md minimap` – Minimap-Button ein-/ausblenden
- `/md lock` | `/md reset` – Fensterposition sperren/entsperren bzw. zurücksetzen
- `/md autotrade` – Automatisches Handelsbefüllen ein-/ausschalten (nur Module mit Handel, z. B. Mage)
- `/md reagents [autobuy|test|reset|add <id>|remove <id>]` – Vorräte anzeigen, Händler-Auto-Top-Up umschalten, eigene Items verwalten oder Toast testen
- `/md list` | `/md shop [pull|craft|buy|scan|auct]` – 3-Tab-Einkaufsliste öffnen, Bank-Abruf, Live-AH-Scan oder Auctionator-Export auslösen
- `/md wardrobe` | `/md gear` | `/md outfit [toggle|freeze]` – Kleiderschrank öffnen, Leistenbutton umschalten oder Auto-Layer pausieren
- `/md oil` | `/md stone` | `/md food` | `/md camp` – Core-Buttons für Waffensteine/-Öle, Buff Food bzw. Lager & Proviant umschalten
- `/md repair [auto]` – Haltbarkeit anzeigen oder Auto-Reparatur beim Händler umschalten
- `/md shout battle|commanding` | `/md stance auto|def|battle|zerk|off` – Krieger-Ruf bzw. Haltungs-Prüfung konfigurieren (Warrior)
- `/md poison mh|oh auto|<itemID>` | `/md charges <0-100>` – Haupt-/Nebenhand-Gift wählen bzw. Aufladungs-Warnschwelle setzen (Rogue)
- `/md armor` – Bevorzugte Magier- oder Hexenmeister-Rüstung wechseln (Mage / Warlock)
- `/md demon [imp|voidwalker|succubus|felhunter|taunt]` | `/md shards [Soll]` | `/md soulstone` – Dämon, Seelensplitter-Ziel bzw. Seelenstein-Status verwalten (Warlock)
- `/md shadowprot [off|self|group]` | `/md shadowform [on|off]` | `/md fearward [auto|off|target]` | `/md pi [target|self]` – Schattenschutz-Modus, Schattengestalt-Warnung, Furchtzauberschutz-Ziel bzw. Seele-der-Macht-Partner setzen (Priest)
- `/md fury` – Zorn-der-Gerechtigkeit-Hinweis umschalten (Paladin)
- `/md oath target|auto` – Gruppenmitglied für Oath of Light auswählen oder automatische Tankauswahl wiederherstellen (Paladin)
- `/md blessing <player|party1-4|raid1-40|target> <Spezialisierung|auto>` – Paladin-Spezialisierung für einen Spieler setzen oder auf automatische Erkennung zurücksetzen
- `/md thorns [self|tank|all|off]` – Zielmodus für Dornen wechseln oder zyklisch durchschalten (Druid)
- `/md shield` | `/md imbue [rockbiter|flametongue|frostbrand|windfury]` | `/md totemset [elements|ancestors|spirits]` – Schamanen-Schild, Waffenverzauberung bzw. Totem-Set wechseln (Shaman)
- `/md status` | `/md version` – Status bzw. Version anzeigen

## Architektur

- `Locale.lua` – `enUS` und `deDE` Lokalisierung
- `Core/Init.lua` – Initialisierung, `MajordomoDB` (Schema v17), Event-Routing, Slash-Befehle
- `Core/VersionCheck.lua` – Sparsamer In-Game-Versionsabgleich über `C_ChatInfo.SendAddonMessage` (`GUILD`/`PARTY`/`RAID`)
- `Core/Theme.lua` – Theme-Engine (`modern`, `blizzard`, `ellesmere` via `EllesmereUI.RegisterSkin`)
- `Core/SpellUtil.lua` – Rang-Erkennung (`IsSpellKnown`), Spell-Metadaten (`C_Spell.GetSpellInfo`), dynamischer `C_SpellBook`-Scan, Taschen-Scanner
- `Core/BuffScanner.lua` – Kampfsicherer Aura- & Toten-Scanner (`C_UnitAuras`, strikt außerhalb `InCombatLockdown()`)
- `Core/SpecInspector.lua` – Sprachunabhängige Gruppen-Rollen- & Talentbaum-Erkennung über WoW Forevers `C_Traits`-API (`skillLineID`, gedrosseltes `NotifyInspect`, 60s-Cache)
- `Core/ActionUtil.lua` – Klassenunabhängige Status-Farbpalette, Buff-/Bestands-Auswertung und Gruppen-Tooltip-Helper
- `Core/SecureButtons.lua` – `SecureActionButtonTemplate`-Fabrik (`AnyDown`/`AnyUp`, numerische Spell-IDs, Alt+Drag)
- `Core/FlyoutMenu.lua` – Generische Auswahlmenüs (`radial`, `flyout`, `expand`) mit echten Secure-Buttons
- `Core/TradeManager.lua` – `TRADE_SHOW`-Automatik, Whisper-Trigger-Tracking und manueller TradeFrame-Button
- `Core/AmmoTracker.lua` – Automatische Pfeil-/Kugel-Erkennung (Bogen/Armbrust/Gewehr), Zwei-Waffen-Modus & Jäger-Köcher/-Beutel-Slotlogik
- `Core/WeaponEnhancement.lua` – Klassenübergreifender Waffenstein-/Öl-/Angelköder-Button (MH/OH Dual Wield, `type~=3`-Filter gegen Schamanen-Imbues)
- `Core/BuffFood.lua` – Klassenübergreifender Buff-Food-Button (*Well Fed / Satt*-Erkennung + Rechtsklick-Auswahl)
- `Core/CampConsumables.lua` – Klassenübergreifender Lager- & Proviant-Button (Forever-Campfire-Kits, Elixiere, Fläschchen, Schriftrollen)
- `Core/ReagentManager.lua` – Klassenübergreifende Vorrats-Überwachung (Klassen-Reagenzien, Munition, Waffensteine, eigene Items), Warn-Trigger, Händler-Top-Up & Auto-Reparatur
- `Core/ShoppingList.lua` – 3-Tab-Einkaufsliste (*Vorräte* / *Einkauf* / *Crafting*), Professions- & AH-Docking, `Auctionator.API.v1`, `C_AuctionHouse`-Scan/Prefill, Briefkasten- & `C_Bank`-Cache/Abruf
- `Core/Wardrobe.lua` – Kleiderschrank-Engine (native `C_EquipmentSet`-Sets, Situations-Layer mit Undo-Stack, Auto-Trigger, Live-Stat-Bewertung, Pawn-Import, Dual-Spec-Wechsel & Bank-Butler)
- `Core/WardrobeUI.lua` – Kleiderschrank-Leistenbutton, andockbares skalierbares Charakterfenster-Panel, Gewichte-Fenster, Zonen-/Icon-Picker & visuelle Slot-Overlays am Charakterbild
- `Core/Settings.lua` – Einstellungsfenster mit Tabs (`Allgemein` | `Vorräte`) für Look, Menü-Stil, Mini-Leisten-Layout, Minimap-Button, Handel, Buff-Schwelle und Reagenzien-Verwaltung
- `Core/MinimapButton.lua` – Minimap-Button (nutzt `LibDBIcon-1.0`/`LibDataBroker-1.1` falls vorhanden, sonst eigener Minimap-Button + Blizzard Addon Compartment)
- `Media/Icon.tga` – Eigenes 128×128-Icon für Minimap-Button und In-Game-AddOn-Liste (`## IconTexture`)
- `Core/UI.lua` – Klassenunabhängiges Vollfenster / Mini-Leiste
- `Modules/Mage.lua` – Magier-Zauber-/Item-/Portal-Tabellen und Klassen-Presets
- `Modules/Paladin.lua` – Auren, Segen und Zorn der Gerechtigkeit; priorisierte Segen für Gruppen und Raids
- `Modules/Druid.lua` – Mal/Gabe der Wildnis, Dornen (Zielmodi), Wiederbelebung (`Revive`/`Rebirth` + Samen) und Teleport: Mondlichtung
- `Modules/Shaman.lua` – Totem-Sets & 4 Element-Slots (MultiCast-Sync + In-Combat-Timer), Totemic Recall/Call, Schilde (Aufladungen), Waffenverzauberungen (MH/OH), Geist der Ahnen & Reagenzien
- `Modules/Warrior.lua` – Battle/Commanding Shout (In-Combat-Timer + Gruppen-Eckpunkte), Haltungs- & Prot-Schild-Wächter, Munitions-/Wurfwaffen-Button
- `Modules/Rogue.lua` – MH/OH-Gifte inkl. Aufladungen, Verstohlenheit, Schlossknacken (Taschen-Kisten & Trade Slot 7), Munition/Wurfwaffen, Reagenzien & Diebeswerkzeug
- `Modules/Hunter.lua` – Aspekte, Volltrefferaura, Begleiter inkl. Füttern & Autocast-Switcher, `C_Minimap`-Aufspüren und Köcher/Munition
- `Modules/Warlock.lua` – Dämonenrüstung, Dämonen & `PetManager`-Autocast, Gesundheitsstein-Notfallbutton + Handel, Seelenstein-Gruppenscan, Seelensplitter & Seelentaschen, Beschwörung und Utility/Waffensteine
- `Modules/Priest.lua` – Seelenstärke/Willenskraft/Schattenschutz (Single & Gebet), Inneres Feuer (Aufladungen), Schattengestalt, Furchtzauberschutz, Seele der Macht, Auferstehung, Utility & Kerzen/Federn

Für unklare Rollen/Spezialisierungen kann der Paladin das Ziel auswählen und z. B.
`/md blessing target enhancement` setzen. Zulässige Werte sind `tank`, `damage`,
`holy`, `protection`, `retribution`, `elemental`, `enhancement`, `restoration`,
`balance` und `feral`, jeweils nur für passende Klassen. Die Zuordnung wird pro
Spieler gespeichert; `auto` entfernt sie. Das Addon nutzt zugewiesene Gruppenrollen
und versucht bei Bedarf eine Inspect-Abfrage. Deren Ergebnis basiert auf dem
Talentbaum mit den meisten Punkten und kann manuell korrigiert werden. Bei
unbekannter Spezialisierung, fehlender Sichtbarkeit, fehlgeschlagenem Buff-Scan
oder nicht gelerntem bestverfügbarem Segen erfolgt ein Hinweis statt einer Annahme.
Für Gruppen und Raids gilt folgende feste Reihenfolge:

| Klasse / Skillung | Segen: höchste bis niedrigste Priorität |
|---|---|
| Krieger Tank | Könige → Macht → Weisheit |
| Krieger Schaden, Schurke, Schamane Verstärkung | Macht → Könige → Weisheit |
| Paladin Heilig, Priester, Magier, Schamane Elementar/Wiederherstellung, Druide Gleichgewicht/Wiederherstellung | Weisheit → Könige → Macht |
| Paladin Schutz, Hexenmeister | Könige → Weisheit → Macht |
| Paladin Vergeltung, Jäger, Druide Wildheit | Könige → Macht → Weisheit |

Ein aktiver eigener Segen bleibt bis zur Auffrischungsschwelle bestehen. Danach
wird der beste Segen vorgeschlagen, dessen Familie nicht bereits durch einen
anderen Paladin belegt ist. Normale und große Segen belegen dieselbe Familie;
gewirkt werden weiterhin nur normale Segen. Sind alle Familien belegt oder ist
der Urheber nicht lesbar, erscheint ein Hinweis statt eines Vorschlags. Die
Erkennung des Urhebers über `sourceUnit` muss in WoW Forever noch live geprüft
werden. Die Reihenfolge ist derzeit nicht pro Klasse einstellbar.

Die Erinnerung für Zorn der Gerechtigkeit warnt nur bei Schutz-Skillung, wenn
sie mit `/md fury` aktiviert ist. Bei Heilig wird stattdessen Oath of Light auf
dem Tank geprüft; Vergeltung blendet den Button aus. Ein einzelner zugewiesener
Tank wird automatisch gewählt, bei mehreren Tanks muss das Ziel mit
`/md oath target` ausgewählt werden. Die Auswahl wird pro Spieler gespeichert;
`/md oath auto` entfernt sie. Ohne zugewiesene Tankrolle kann der Tank ebenfalls
manuell ausgewählt werden. Bei unbekannter Skillung oder nicht lesbarem Buff
erscheint ein Hinweis statt einer Annahme. Der Zauber wird per Klick gewirkt.
Die zugrunde liegenden Talentbaum-APIs wurden für eigene und inspizierte
Charaktere live geprüft; ihre Einbindung in Majordomo und die Oath-Buffprüfung
müssen noch im Spiel getestet werden.

## Mitentwickeln

Anleitung für neue Klassenmodule, Schnittstelle und WoW-Forever-Regeln: siehe [CONTRIBUTING.md](CONTRIBUTING.md).
Übergeordnetes Entwickler-Setup (3 Repos + VS Code / Copilot + `ForeverProbe`): siehe `../wow-forever-addons/docs/onboarding.md`.

## Versionierung & Releases

- Das Projekt nutzt **Semantic Versioning** (`MAJOR.MINOR.PATCH`) in `Majordomo.toc` (siehe [CHANGELOG.md](CHANGELOG.md)).
- Jeder Git-Tag `vX.Y.Z` löst automatisch den GitHub-Release-Workflow (`.github/workflows/release.yml`) aus, der prüft, ob Tag und `## Version:` übereinstimmen, und eine fertige `Majordomo-vX.Y.Z.zip` anhängt.

## Transparenz-Hinweis (KI-gestützte Entwicklung)

Dieses Addon wird im Wesentlichen **agentisch mit KI-Coding-Agenten** entwickelt – unter menschlicher Konzeption, Steuerung, Code-Prüfung und empirischen Tests direkt im Spiel (WoW Forever). Der gesamte Lua-Code liegt offen und unverschleiert in diesem Repository. Wer bewusst keine KI-entwickelten Addons nutzen möchte, soll das vor der Installation klar wissen.

## Lizenz

**All Rights Reserved** – Copyright © 2026 the Majordomo authors. Siehe [LICENSE](LICENSE).
Der Lua-Code liegt gemäß Blizzards Add-On-Richtlinien kostenlos und offen lesbar vor; Kopieren, Modifizieren, Forken oder Weiterverbreiten ohne vorherige schriftliche Zustimmung ist nicht gestattet. (Frühere bis einschließlich v0.7.1 unter GPLv3 veröffentlichte Releases behalten für bestehende Kopien ihre ursprüngliche Lizenz.)
