# Changelog

Alle nennenswerten Änderungen an **Majordomo** werden hier dokumentiert.
Das Projekt folgt [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`).

## [0.17.0] - 2027-01-02

### Kampfsichere Secure-Flyouts für alle Klassen (`Core/FlyoutMenu.lua`, `Core/UI.lua`, `Core/Settings.lua`)
- **Vollständig kampfsicheres Auswahlmenü (`SecureHandlerBaseTemplate` & `SecureHandlerWrapScript`):** Jeder Action-Button mit Auswahlmenü erhält nun einen eigenen vor-gebauten, geschützten Flyout-Container (inkl. sicherem Schließen-Button), sodass situative Zauber wie Schamanen-Totems (*Erdstoß*, *Erdung*, *Erdbindung*, *Reinigung*), Krieger-Haltungen (*Stance Dance*), Jäger-Aspekte oder Paladin-Auren **mitten im Kampf** ohne Taint gewirkt werden können.
- **Wählbarer Auslöser (`Rechtsklick` oder `Hover`):** Unter *Aussehen & Leiste → Auswahlmenü (auch im Kampf)* lässt sich zwischen kampfsicherem **Rechtsklick-Toggle** und sofortigem **Hover-Flyout** umschalten. Der Hover-Modus nutzt Blizzards nativen `SecureHoverDriver` (`RegisterAutoHide` + `AddToAutoHide` mit 200 ms Übergangszeit), sodass schnelle Mausbewegungen ins Flyout ohne Abbruch greifen und offene Menüs beim Verlassen oder Button-Wechsel zuverlässig schließen.
- **Im Kampf situativ zaubern:** Ein Linksklick auf eine Option im Flyout während des Kampfs wirkt den Zauber sofort, ohne die gespeicherte Standard-Auswahl oder Blizzards MultiCast-Set anzutasten. Außerhalb des Kampfs bleiben Linksklick (zaubern & wählen) und Rechtsklick (Standard setzen) unverändert.
- **Aktiven Standard im Menü ausblenden (`hideAssignedInFlyout`):** Optionale Checkbox blendet die aktuell aktive/zugewiesene Haupt-Option aus dem Auswahlmenü aus, sodass nur noch die echten Alternativen erscheinen (inkl. Export/Import über `Core/ProfileUtil.lua`, Schema-Migration `v18 → v19`, Pausieren im Layout-/Keybind-Modus und neuer Unit-Testsuite `tests/FlyoutMenu_test.lua`).

### Krieger-Haltungsanzeige (`Modules/Warrior.lua`)
- **Aktives Stance-Icon bei Haltungs-Warnung:** Steht ein Schutz-Krieger z. B. in Kampfhaltung (`BAT`), zeigt der Haltungs-Button nun konsistent das **Kampfhaltungs-Icon** samt `BAT`-Badge und gelbem Warnrand (Linksklick wechselt weiterhin direkt in die erwartete Verteidigungshaltung; im Flyout erscheinen bei ausgeblendetem Standard sauber `DEF` und `BER`).

## [0.16.1] - 2027-01-02

### Erscheinungsbild: Blizzard-Standard & 9 Modern-Farbschemata
- **Blizzard-Look nach links & Erststart-Standard (`Core/Init.lua`, `Core/Theme.lua`, `Core/Settings.lua`, `Core/Onboarding.lua`):** Neue Installationen starten direkt im gewohnten **Blizzard**-Look (Reihenfolge in Einstellungen und Setup-Tour nun `Blizzard` | `Modern` | `EllesmereUI`). Bestehende `Modern`-Nutzer werden bei Schema-Migration (`v17 → v18`) nahtlos auf das bisherige Farbschema `Blau` migriert.
- **9 Modern-Farbschemata im 3×3-Grid:** `WoW` (warme Gold-/Braun-Akzente im flachen Modern-Layout, neuer Standard beim Wechsel auf Modern), `Rot`, `Gelb`, `Blau`, `Grün`, `Lila`, `Dark`, `Bright` (helleres Silber-/Eis-Slate mit stabilem Kontrast für helle Item- und Statusfarben) sowie `Klasse` (automatische WoW-Klassenfarbe aus `RAID_CLASS_COLORS`). Inklusive Live-Hover-Preview, dynamischer Modern-Sketch-Card, `/md theme modern <schema>`, Profil-Export/-Import (`Core/ProfileUtil.lua`) und neuer Unit-Testsuite `tests/Theme_test.lua`.

### Kampfsicheres Cleansing Grid & Live-Dispel-Warnbanner (`Core/DispelGrid.lua`, `Core/DispelAlert.lua`)
- **Blizzards native Midnight-`CustomAuraContainerTemplate`-Engine:** Sowohl die klickbaren Zellen des **Cleansing Grid** als auch das **Dispel-Warnbanner** laufen jetzt direkt über Blizzards kampfsicheres `CustomAuraContainerTemplate` + `CustomAuraButtonTemplate` (kein geblockter `GetDebuffDataByIndex`-Aufruf im Kampf mehr).
- **Cleansing Grid im Kampf:** Zellen leuchten im Kampf bei voller 100 %-Deckkraft in Dispel-Farbe (Gift = Grün, Krankheit = Gelb, Fluch = Lila, Magie = Blau) mit Leuchtrahmen, Puls-Animation, Restdauer-Balken und automatischem `L`/`R`-Klickhinweis auf und bleiben per 1-Klick (`SecureActionButtonTemplate`) direkt bannbar.
- **Live-Kampf-Warnbanner:** Zeigt im Kampf am Majordomo-Toast-Anker automatisch Debuff-Icon, Debuff-Namen, Dispel-Typ/Farbe, Spielernamen und Restdauer-Balken für dich (und in 5er-Gruppen für `party1..4`) und verschwindet nach dem Bannen selbstständig.

## [0.16.0] - 2027-01-02

### Neues Klassenmodul: Priester (`Modules/Priest.lua`) — alle 9 Klassen komplett!
- **Kern-Buff-Familien (Single & Gebet per Rechtsklick):**
  - **Seelenstärke (`fortitude`):** *Machtwort: Seelenstärke* R1–R6 (`1243`–`10938`, 1h-Forever-Dauer live verifiziert) & *Gebet der Seelenstärke* R1–R2 (`21562`/`21564`, Party & Raid) über alle Gruppen-/Raidmitglieder inkl. Kerzen-Anzeige und Ready-Check-Prüfung.
  - **Göttlicher Willen (`spirit`):** *Göttlicher Willen* R1–R4 (`14752`–`27841`, 1h) & *Gebet der Willenskraft* (`27681`) automatisch gefiltert auf Manaklassen.
  - **Schattenschutz (`shadowProt`):** *Schattenschutz* R1–R3 (`976`–`10958`, 10m) & *Gebet des Schattenschutzes* (`27683`) mit situativem Zielmodus **`OFF` (Standard, still)** / **`SELF`** / **`GROUP`** per Rechtsklick oder `/md shadowprot`.
- **Self-Buff & Stance:**
  - **Inneres Feuer (`innerFire`):** R1–R6 (`588`–`10952`) mit Aufladungs-Badge (`applications`), konfigurierbarer Niedrig-Aufladungs-Warnschwelle (`Aus` / `<=3` / `<=5` / `<=8`) und kampfsicherem Cast-Timer.
  - **Schattengestalt (`shadowform`):** `15473` mit Hybrid-Erkennung (`GetShapeshiftFormInfo` + Aura-Fallback + Kampf-Cast-Toggle) und abschaltbarer Warnung fürs Off-Healen (`/md shadowform`).
- **Support-Buffs, Wiederbelebung & Utility:**
  - **Furchtzauberschutz (`fearWard`):** `6346` mit Zielmodus `Auto (Tank)` / gepinntem Spieler (`/md fearward target`) / `Aus`, Buff-Überwachung und kampfsicherem 30s-Cooldown-Tracker.
  - **Seele der Macht (`powerInfusion`):** `10060` (stärkt in WoW Forever sowohl den Priester als auch das Ziel) mit Caster-priorisiertem Partner-Menü (`/md pi target|self`) und kampfsicherem 3m-Cooldown-Tracker.
  - **Auferstehung (`resurrection`):** R1–R5 (`2006`–`20770`) mit Toten-Scan und Gruppen-Auswahlmenü.
  - **Utility (`utility`):** *Levitieren* (`1706` inkl. *Leichte Feder*-Zähler), *Lichtbrunnen*, *Untote fesseln*, *Gedankenbesänftigung/-sicht/-kontrolle* sowie gelernte Rassenzauber (*Schattenwache*, *Berührung der Schwäche*, *Rückkopplung*, Forever-Einzelrang *Elunes Anmut* `2651`).
- **Reagenzien (`ReagentManager` & Einkaufsliste):** *Heilige Kerze* (`17028`, solange nur Gebet R1 gelernt), *Hochheilige Kerze* (`17029`) und *Leichte Feder* (`17056`).

### Core-Abrundungen
- **`Core/DispelGrid.lua`:** Priester erhalten zusätzlich **`Strg+Linksklick` = offensives *Magiebannen*** (`988`/`527`) auf `"target"` (analog zu Schamanen-*Reinigen*).
- **`Core/Wardrobe.lua`:** 3 neue Priester-Spec-Presets (*Disziplin*, *Heilig*, *Schatten*) — damit sind nun alle 9 Klassen im Kleiderschrank abgedeckt.
- **Tests & i18n:** Vollständige `enUS`/`deDE`-Lokalisierung in `Locale.lua` und neue Unit-Testsuite `tests/Priest_test.lua`.

## [0.15.0] - 2027-01-02

### Neues Klassenmodul: Hexenmeister (`Modules/Warlock.lua`)
- **Rüstung (`armor`):** *Dämonenhaut* R1–R2 (`687`, `696`, Dauer live gemessen `30 min`) & *Dämonenrüstung* R1–R5 (`706`, `1086`, `11733`–`11735`), plus defensiv *Teufelsrüstung* (`403619`, falls gelernt) mit Rechtsklick-Auswahl, 3-px-Laufzeitbalken und kampfsicherem Cast-Tracking (`UNIT_SPELLCAST_SUCCEEDED`).
- **Dämon (`demon`, angebunden an `Core/PetManager.lua`):** Sprachunabhängige Dämonen-Identifikation über `UnitGUID("pet")`-NPC-ID (`416` Wichtel, `1860` Leerwandler, `1863` Sukkubus, `417` Teufelsjäger, defensiv `17252` Teufelswache), `Demonic Sacrifice`-Erkennung (`18789`–`18792`, unterdrückt falsche „Kein Dämon“-Warnungen), `Soul Link`-Wächter (`19028`/`25228`), generischer Pet-Autocast-Switcher (inkl. *Qual*, *Leiden*, *Verführung*, *Zaubersperre*, *Phasenverschiebung*, *Feuerschild*) sowie Gruppen-/Ready-Check-Warnungen.
- **Gesundheitsstein (`healthstone`) als Notfallbutton + `TradeManager`:** Alle 5 Ränge inkl. sämtlicher **15 Item-IDs** (`0/2`, `1/2`, `2/2` Verbesserter Gesundheitsstein). Linksklick nutzt den Stein sofort bei Bestand (mit 2-min-Item-Cooldown-Sweep) oder stellt ihn bei leerer Tasche her; Rechtsklick bietet Rangwahl (Downranking fürs Handeln). Vollautomatisches Befüllen im Handelsfenster (`TRADE_SHOW` & Whisper-Trigger wie `hs`/`gs`/`keks`/`stein`).
- **Seelenstein (`soulstone`):** Alle 5 Ränge (`693`, `20752`, `20755`–`20757` → Items `5232`–`16896` → Buffs `20707`, `20762`–`20765`), Gruppen-/Raid-Zielscan (zeigt Träger + Restdauer), kampfsicherer 30-min-Item-Cooldown über `C_Container.GetItemCooldown`, priorisiertes Gruppenziel-Menü im Rechtsklick-Flyout (Heiler zuerst) und Ready-Check-Hinweis bei fehlendem Seelenstein.
- **Seelensplitter (`shards`) & Reagenzien:** Kampfsicherer Live-Splitterzähler (`6265`) inkl. Seelentaschen-Belegung (`bagType=4` / `class=1/1`), *Seelendieb* per Linksklick (Rangwahl & Sollwert-Presets per Rechtsklick), `noShop = true`-Vorratsüberwachung (Ready Check & Warnungen ohne AH-/Händler-Eintrag) sowie *Höllenstein* (`5565`) und *Dämonische Figur* (`16583`) im `ReagentManager`.
- **Beschwörung (`summon`) & Utility (`utility`):** *Ritual der Beschwörung* (`698`) + defensiv *Portal der Beschwörung* (`437169`, 5 Splitter), manueller Chat-Announce sowie kompakter Utility-Button (*Unendlicher Atem*, *Unsichtbarkeit entdecken*, *Dämonen spüren*, *Auge von Kilrogg* sowie Forever-Waffenverzauberungs-*Zauberstein* & *Feuerstein*).

### Core-Erweiterungen
- **`Core/SpellUtil.lua`:** `CountConjuredItems` und `FindBagStacksForSpellList` unterstützen jetzt optionale `itemIDs`-Listen pro Rang (für alle 15 Verbesserten Gesundheitsstein-Varianten).
- **`Core/SecureButtons.lua`:** `UpdateCooldown` zeichnet nun bei `trackCooldown = true` auch Item-Cooldown-Sweeps über das in WoW Forever kampfsichere `C_Container.GetItemCooldown`.
- **`Core/ReagentManager.lua` & `Core/ShoppingList.lua`:** Neues `noShop`-Flag für farmbare BoP-Vorräte (wie *Seelensplitter*), die im Vorrats-/Ready-Check überwacht, aber nicht beim Händler/AH eingekauft werden.
- **`Core/Wardrobe.lua`:** 3 neue Hexenmeister-Spec-Presets (*Gebrechen*, *Dämonologie*, *Zerstörung*).
- **Tests & i18n:** Vollständige `enUS`/`deDE`-Lokalisierung in `Locale.lua` und neue Unit-Testsuite `tests/Warlock_test.lua`.

## [0.14.1] - 2027-01-02

### Einkaufsliste & Crafting: Händler-Direktkauf & Berufe-Öffnen (`Core/ShoppingList.lua`, `Core/Settings.lua`)
- **Händler-Andocken & Auto-Open (`MerchantFrame`):** Neuer `List`/`Liste`-Button in der Titelleiste des Händlerfensters sowie optionales automatisches Andocken (`autoOpenAtMerchant`, standardmäßig aktiv), sobald der NPC mindestens ein fehlendes Item aus *Vorräte*, *Einkauf* oder *Crafting* verkauft (inkl. automatischem Tab-Wechsel bei Treffern und Live-Händlerpreisen auch ohne Auctionator).
- **1-Klick-Kauf beim Händler:** Fehlende Items, die der offene NPC für Gold verkauft, erhalten direkt in allen drei Tabs einen **`Buy`/`Kaufen`**-Button sowie im Footer einen **`Buy All (N)`/`Alle kaufen (N)`**-Button für den aktiven Tab (mit Packgrößen-, `maxStack`-Chunking-, Gold-, Taschenplatz-, Vorrats-, Kampf- und Extended-Cost-Schutz).
- **Crafting-Klick öffnet Berufe-Fenster:** Ein Klick auf `Craft` (oder `Select`/`Wählen` bei Verzauberkunst) bei geschlossenem oder anderem Berufe-Fenster lädt bei Bedarf `Blizzard_Professions`, öffnet über `C_TradeSkillUI.OpenRecipe` (mit Fallback auf `C_TradeSkillUI.OpenTradeSkill`) direkt den passenden Beruf mit vorausgewähltem Rezept und dockt die Einkaufsliste nahtlos vom Händler ans Berufe-Fenster um.
- **Tests:** Neue Unit-Tests für Händler-Scan, Live-Preise, Einzel-/Sammelkauf, Multi-Chunk, Gold-/Kampf-Guards und Berufe-Öffnen in `tests/ShoppingList_test.lua`.

## [0.14.0] - 2027-01-02

### Neues Klassenmodul: Jäger (`Modules/Hunter.lua`)
- **Aspekte (`aspect`):** Alle live in WoW Forever `1.60.1` (`Build 71619`) verifizierten Aspekte (`Hawk` R1–R7, `Monkey`, `Cheetah`, `Pack`, `Wild` R1–R2, `Beast` R1 + Forever R2–R4 `1299445`–`1299447`, defensiv `Viper`/`Falcon` wenn gelernt) inkl. Gruppen-Daze-Guard für *Aspekt des Rudels* / *Geparden* und Live-In-Combat-Update über `UNIT_SPELLCAST_SUCCEEDED`.
- **Volltrefferaura (`trueshot`, sichtbar sobald gelernt):** Alle 5 Forever-Ränge (neue Forever-R1/R2 `1299346`/`1299348` + Classic R3–R5 `19506`/`20905`/`20906`).
- **Begleiter + integriertes Füttern (`pet`):** Kontextabhängiger 1-Klick-Button (`Call Pet` → `Revive Pet` → 1-Klick-Füttern per Makro `/cast <Feed Pet>\n/use item:<id>` bei unglücklich/zufrieden → `Mend Pet`) mit integriertem Rechtsklick-Menü (Direkt-Füttern, Futterwahl/Pin via `C_PetInfo.CanPetEatItem`, generischer Autocast-Switcher für alle Pet-Fähigkeiten wie *Knurren*/*Ducken*/*Donnerstampfen*, Begleiter-Zauber & Wildtierausbildung inkl. freier TP) sowie optionalem Vorrats-Tracking für das aktive Tierfutter.
- **Aufspüren (`tracking`):** Live-Auswertung über `C_Minimap.GetTrackingInfo` (100 % `plain` auch im Kampf) mit Rechtsklick-Auswahl aller gelernten Spell-Trackings.
- **Munition (`ammo`):** Nutzt den erweiterten und zentralisierten `Core/AmmoTracker.lua` inkl. Köcher-/Beutel-Belegung und Mismatch-Wächter.

### Neue & erweiterte Core-Infrastruktur
- **Gemeinsamer Begleiter-Core (`Core/PetManager.lua`, `Core/Init.lua`):** Klassenübergreifende Basis für Jäger und (künftig) Hexenmeister: `C_PetInfo`-Auswertung (`GetPetHappiness`, `GetPetFoodTypes`, `CanPetEatItem`, `GetPetLoyalty`, `GetPetTrainingPoints`), Pet-Action-Bar-Modi (`PET_MODE_ASSIST` / `PET_MODE_DEFENSIVEASSIST` / `PET_MODE_PASSIVE` / `PET_MODE_AGGRESSIVE`), generischer Autocast-Switcher sowie Gruppen-/Ready-Check-Wächter (Taunt-Autocast `Growl`/`Torment`/`Suffering`, CC-Breaker `Thunderstomp`/`Seduction`/`Spell Lock`, Aggressiv- & Passiv-Stance).
- **Munition dedupliziert & erweitert (`Core/AmmoTracker.lua`, `Core/ReadyCheck.lua`, `Modules/Warrior.lua`, `Modules/Rogue.lua`):** Gemeinsamer `AmmoTracker.BuildActionDescriptor` für Krieger, Schurke und Jäger, Ammo-Slot- & Köcher-/Beutel-Mismatch-Erkennung sowie Live-In-Combat-Munitionszähler.
- **Kleiderschrank (`Core/Wardrobe.lua`):** 3 neue Jäger-Spec-Presets (*Tierherrschaft*, *Treffsicherheit*, *Überleben*).
- **Tests & i18n:** Vollständige `enUS`/`deDE`-Lokalisierung in `Locale.lua` sowie neue Unit-Testsuites `tests/PetManager_test.lua` und `tests/Hunter_test.lua`.

## [0.13.2] - 2027-01-02

### Dokumentation
- **Fenster-Layering:** Contributing-Anleitung um die Host-Strata- und Frame-Level-Versatz-Regel für angedockte Majordomo-Fenster ergänzt.

## [0.13.1] - 2027-01-02

### Paladin-Segen-Flyout
- **Einmaliger Sondersegen auf aktuelles Ziel:** Linksklick auf einen Segen im Flyout wirkt ihn auf das aktuelle WoW-Ziel, ohne die gespeicherte Standardauswahl zu ändern. Rechtsklick wählt weiterhin einen gespeicherten Standard; der Tooltip erläutert das Zielverhalten.

## [0.13.0] - 2027-01-01
### Neues Klassenmodul: Schurke (`Modules/Rogue.lua`)
- **Getrennte Haupthand- & Nebenhand-Gifte (`poisonMH` / `poisonOH`):**
  - Alle in WoW Forever `1.60.1` (`Build 71619`) live verifizierten klassischen Gifte (`Instant` I–VI, `Deadly` I–V, `Crippling` I–II, `Mind-numbing` I–III, `Wound` I–IV) plus Wetz-/Gewichtssteine für Raids.
  - Laufzeit- **und** Aufladungs-Tracking (`chargesRemaining`, live auch im Kampf über `C_Item.GetWeaponEnchantInfo` & `C_PaperDollInfo.GetTemporaryEnchantmentInfo`), konfigurierbare Aufladungs-Warnschwelle (`/md charges`, Standard `15`), Smart-Auto-Paarung (MH *Instant* / OH *Deadly*), *Gifte mischen* (`2842`) im Rechtsklick-Menü und automatische Unterdrückung des doppelten Core-Waffenstein-Buttons (`Core/WeaponEnhancement.lua`, außer bei angelegter Angelrute).
- **Verstohlenheit (`stealth`):**
  - Live-Status (`IsStealthed()` / `GetShapeshiftForm()` + `UPDATE_STEALTH` in `Core/Init.lua`, 100 % `plain` im Kampf) mit echtem An-/Aus-Toggle-Makro (`/cast [nostealth]` / `/cancelaura [stealth]`) und nativem Cooldown-Sweep (optional ausblendbar).
- **Schlossknacken (`picklock`) & Handelsfenster-Slot 7:**
  - Erkennt über `C_TooltipInfo.GetBagItem` + globales `LOCKED` gezielt noch verschlossene Schließkassetten in den Taschen, knackt per Linksklick direkt die nächste Kiste und listet im Rechtsklick-Menü alle Kisten sowie *Falle entschärfen* (`1842`).
  - Blendet am Handelsfenster automatisch einen 1-Klick-Button **„Knacken (Slot 7)“** ein, sobald ein Mitspieler etwas in *„Wird nicht gehandelt“* legt (`TradeRecipientItem7ItemButton`).
- **Klassen-Reagenzien & Ready Check:** *Blitzstrahlpulver* (`5140`), *Blendungspulver* (`5530`), *Diebeswerkzeug* (`5060`) und aktive MH/OH-Gifte in `ReagentManager` & Einkaufsliste; Ready-Check-Prüfung mit Dedup-Keys.

### Core-Erweiterungen: Wurfwaffen-Haltbarkeit, Makro-Buttons & Kleiderschrank-Presets
- **Wurfwaffen (`Core/AmmoTracker.lua`, `Modules/Warrior.lua`):** Trackt Wurfwaffen (`Thrown`, `class=2/16`) über ihre Forever-Haltbarkeit (`GetInventoryItemDurability(18)`, z. B. `184/200`) inkl. Warn-/Kaputt-Status und Rechtsklick-Wechsel für Schurken und Krieger (ohne sie fälschlich als Kauf-Consumables in die Einkaufsliste aufzunehmen).
- **Makro-Support (`Core/SecureButtons.lua`, `Core/UI.lua`, `Core/FlyoutMenu.lua`):** Neue Methode `SetMacroAction` für `actionType = "macro"` (inkl. `UpdateCooldown`-Sweep über `displaySpellID`).
- **Kleiderschrank (`Core/Wardrobe.lua`):** 3 neue Rogue-Spec-Presets (*Meucheln*, *Kampf*, *Täuschung*).
- **Tests & i18n:** Vollständige `enUS`/`deDE`-Lokalisierung in `Locale.lua` und neue Unit-Testsuite `tests/Rogue_test.lua`.

## [0.12.2] - 2027-01-01

### Bugfixes & Härtung: Kleiderschrank Zonen-Layer & Instanz-Übergänge (`Core/Wardrobe.lua`, `Locale.lua`)
- **On-Use-Trinket-Schutz bei Zonen-Layern:** `protectOnUseTrinkets` greift nur noch für kurzfristige Transit-Layer (`Reiten` / `Schwimmen` / `Stadt`). Explizite Dungeon-/Zonen-Layer (z. B. *Argentumdämmerung* in Scholomance / Stratholme / Naxxramas) tauschen nun immer exakt den gewählten Schmuck-Slot (z. B. *Siegel der Dämmerung* auf Trinket 2, auch über einem On-Use-Trinket) und stellen beim Verlassen der Instanz das ursprüngliche Trinket wieder her.
- **2-Phasen-Auto-Trigger & Portal-Reihenfolge:** Deaktiviert bei Zonen-/Instanzwechseln immer zuerst abgelaufene Layer (z. B. `Reiten` beim Ins-Portal-Reiten, inkl. `autoActivated`-Tracking über Ladebildschirme/`/reload` hinweg) und aktiviert erst danach neu passende Layer (`Argentumdämmerung`).
- **Ladebildschirm-Schutz & Verifikation:** `0,8 s`-Delay nach `PLAYER_ENTERING_WORLD` / `ZONE_CHANGED_NEW_AREA`, `IsInventoryReady()`-Guard (verhindert fehlerhafte `EMPTY`-Undo-Einträge während Ladebildschirmen) sowie `0,35 s`-Post-Equip-Retry.
- **Kein falsches „Bag is full“ & kein stilles `on`:** Beim Ablegen (`EMPTY`) wird jetzt über alle Spielertaschen (`0..NUM_BAG_SLOTS`) statt nur über Bag 0 (`PutItemInBackpack`) gesucht; Layer werden nicht mehr als aktiv markiert, wenn 0 Slots angelegt werden konnten.
- **Tests:** 3 neue Regressionstests in `tests/Wardrobe_test.lua` (Scholomance-Portal auf Mount mit On-Use-Trinket, 2× On-Use beim Mounten, Ladebildschirm-Guard).

## [0.12.1] - 2027-01-01

### Bugfixes & CI-Stabilität (`Core/WardrobeUI.lua`, `Core/ShoppingList.lua`)
- **Kleiderschrank Slot-Editor (`Core/WardrobeUI.lua`):** `ApplyFontSafe` über `UpdateSlotOverlays()` hochgezogen — behebt einen Runtime-Fehler beim Anzeigen der Slot-Overlays am Charakterfenster.
- **Einkaufsliste (`Core/ShoppingList.lua`):** `ns.Theme`-Guard in `EnsureAHAttachButton()` und `EnsureProfButtons()` ergänzt sowie `luacheck`-Warnungen bereinigt (alle 23/23 Lua-5.1-Testsuites & `luacheck` grün).

## [0.12.0] - 2027-01-01

### Erweiterte 3-Tab-Einkaufsliste, Crafting-Planer & AH-/Auctionator-Integration (`Core/ShoppingList.lua`, `Core/Init.lua`, `Core/Settings.lua`)
- **3 eigenständige Listen-Tabs im resizable & andockbaren Fenster (`/md list`):**
  - **`Vorräte` (Dauerbevorratung):** Klassen-Reagenzien, Munition, Waffensteine und eigene Dauer-Items mit einklappbaren Sektionen (*Vorrätig*, *Aus / 0*), Item-Hinzufügen per Drag-&-Drop, **Shift-Klick-Itemlink** (Chat/AH/Berufe) oder **Item-ID**, NPC-Händlerpreis-Erkennung und **Twink-Bank-Hinweis im Tooltip**.
  - **`Einkauf` (Einmal-Besorgung):** Neue Einmal-Liste ohne `ReagentManager`-Warn-Toasts — Items per Drag-&-Drop, Shift-Klick oder Item-ID hinzufügen, abhaken und per *Erledigte weg* aufräumen.
  - **`Crafting` (Berufe-Planer):** Direkt am Forever-Berufefenster (`ProfessionsFrame`) angeflanscht (dynamisch rechts hinter den `55 px` breiten Beruf-Tabs): **`[+ Liste]`**-Button am gewählten Rezept übernimmt die eingestellte Menge und öffnet den Crafting-Tab automatisch. Aggregiert alle Materialien über alle geplanten Rezepte mit optionalem *Bank einrechnen* & *Twinks einrechnen*, `[Craft]` (bzw. `[Wählen]` bei Verzauberkunst) und `[Liste leeren]`.
- **Auctionator-Integration (`Auctionator.API.v1`, optional) & natives Forever-AH (`C_AuctionHouse`):**
  - Zeigt abseits des AHs gecachte **Auctionator-Preise**, Preisalter und NPC-Händlerpreise inkl. geschätzter Gesamtkosten vs. eigenem Gold und aktualisiert sich automatisch über `RegisterForDBUpdate`.
  - **1-Klick-Export `[An Auctionator]`:** Überträgt die offenen Fehlmengen des aktiven Tabs exakt als Auctionator-Einkaufsliste (`CreateShoppingList` inkl. `quantity`).
  - **Natives Forever-AH:** Dockt über `[Einkaufsliste]` am `AuctionHouseFrame` an (optional automatisch in den Einstellungen), bietet Live-Batch-Preise via `C_AuctionHouse.SearchForItemKeys` (`[AH prüfen]`) und öffnet beim Klick auf ein fehlendes Item direkt das `CommoditiesBuyFrame` mit vorgefüllter Fehlmenge (`SetQuantitySelected`).
- **„In Post“-Tracking, Briefkasten-Sync & tab-sensitiver Bank-Butler:**
  - Schneidet AH-Käufe über das in Forever live verifizierte Event `AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION` sofort als *In Post* mit (kein Doppelkaufen im AH) und gleicht beim Öffnen des Briefkastens (`GetInboxItem`) den echten Postbestand in `db.mailCache` ab.
  - *Aus Bank holen* im Fenster bedient gezielt den aktiven Tab; der 1-Klick-Button am `BankFrame` bündelt alle 3 Tabs.

### Bugfix, Polish & Onboarding v3 (`Core/WardrobeUI.lua`, `Core/ShoppingList.lua`, `Core/UI.lua`, `Core/Onboarding.lua`)
- **Theme-Fonts in Kleiderschrank & Einkaufsliste:** Wendet `Theme.ApplyFont` (und konsistente `titleColor`/`textMuted`/`accent`-Farben) nun auf sämtliche FontStrings in `WardrobeUI` (Set-/Layer-Zeilen, Assistent, Upgrade-Banner, Slot-Editor, Icon-/Zonen-Picker, Gewichte-Fenster) sowie in `ShoppingList` an — behebt die Misch-Schriftarten bei `Modern` und `EllesmereUI`.
- **Währungssymbole & Vollfenster-Button:** Nutzt WoWs native Gold-/Silber-/Kupfer-Münz-Icons in Zeilen, Tooltips und Gesamtkosten-Zeile aller 3 Tabs; Header-Button im Vollfenster auf `$` umgestellt.
- **Onboarding v3 (`/md setup`):** Einrichtungstour auf `TOUR_VERSION = 3` (7 Schritte) erweitert — neuer Schritt 6 *Einkauf & AH* stellt die 3 Listen, Berufe-Anbindung und Auctionator-Integration vor (Bestandskunden springen beim Update einmalig direkt dorthin).
- **Tests, Schema & i18n:** DB-Schema non-destruktiv auf `v17` erweitert (`db.mailCache`, `db.shopping`), `OptionalDeps: EllesmereUI, Auctionator`, **850 paritätische `enUS`/`deDE`-Keys** und erweiterte Unit-Tests in `tests/ShoppingList_test.lua` & `tests/Onboarding_test.lua`.

## [0.11.0] - 2027-01-01

### Neuer Kleiderschrank (Wardrobe): Basis-Sets, Situations-Layer & Assistent (`Core/Wardrobe.lua`, `Core/WardrobeUI.lua`)
- **Hybrid-Architektur aus nativen Blizzard-Sets & Situations-Layern:**
  - **Blizzard Basis-Sets (`C_EquipmentSet`):** 1-Klick-Anlegen, Bearbeiten, Löschen (mit Sicherheitsabfrage) und Speichern nativer WoW-Sets direkt aus dem andockbaren, in der Größe anpassbaren **Kleiderschrank-Drawer** am Charakterfenster (`[Wardrobe]`-Button, `/md wardrobe` bzw. 1-Klick-Leistenbutton mit Auswahlmenü).
  - **Situations-Layer mit echtem Undo-Stack:** Leichtgewichtige Overlays für einzelne Slots (z. B. Reiten, Schwimmen, Angeln, Stadt, Argentumdämmerung) ohne Blizzard-Set-Slots zu verbrauchen — beim Deaktivieren stellt der Undo-Stack exakt die vorherigen Items wieder her (inkl. automatischem Snapshot & Restore von Einhandwaffe + Schild bei 2H-Layern wie Angel oder Hydrostab).
  - **Kontext-Trigger & Schutzmechanismen:** Automatische Layer für **Reiten**, **Schwimmen** (mit `1,0 s`-Debounce gegen Flackern an der Wasseroberfläche), **Stadt** sowie frei wählbare **Zonen/Instanzen** (inkl. *+ Aktuelle Instanz / Zone* für jede neue WoW-Forever-Instanz), **Freeze-Pause**, Instanz-Schutz für normale Auto-Layer sowie **On-Use-Trinket-Schutz** (`C_Item.GetItemSpell`, weicht automatisch auf den passiven Schmuck-Slot aus).
  - **Dual-Spec-Auto-Wechsel & Ready-Check-Wächter:** Basis-Sets lassen sich an **Dual-Spec-Slots** (`Spec 1` / `Spec 2` via `C_SpecializationInfo.GetActiveSpecGroup`) oder **Talentbäume** (`Prot` / `Fury` / `Arms` …) koppeln — für optionales automatisches Umziehen beim Umspeccen und Warnungen beim Ready Check (`Core/ReadyCheck.lua`) bei aktivem Layer oder Spec-Mismatch.
- **Smart-Assistent, empirische Stat-Gewichte & Pawn-Import:**
  - Bewertet Taschen- und angelegtes Gear über WoW Forevers Live-Rating-Umrechnung (`GetCombatRatingBonusForCombatRatingValue`) mit 16 eingebauten Klassen-Spec-Presets, kombinierter MH+OH-Waffenpaar-Bewertung, Resistenz-, Reit-, Angel-, Schwimm- und **Argentumdämmerung**-Preset (bevorzugt *Siegel / Rune der Dämmerung* über der Anstecknadel, wählbarer Schmuck-Slot `1/2`, automatische Zonen-Vorbelegung Stratholme/Scholomance/Naxxramas).
  - Eigenständiges 3-Spalten-**Gewichte-Fenster** (alle 23 Stats ohne Scrollen editierbar) inkl. **Pawn-String-Import**, Icon-Auswahl, visueller Slot-Bearbeitung direkt am Charakterbild (`+ Neues Set`), übersichtlicher Gruppierung (*Vorgeschlagene Wechsel* mit `[MH]`/`[OH]`- & `OH->MH`-Kennzeichnung vs. *Bereits angelegt*), Nullsummen-Schutz für Ringe/Trinkets und Beibehalten angelegter Proc-Items bei abgewählten Wechseln.
- **Bank-Butler & Item-Tooltips:**
  - 1-Klick-**Einlagern** inaktiver Sets & manueller Layer in die Bank (schützt aktives Set, geteilte Teile und Auto-Layer) sowie gezieltes **Zurückholen** pro Set/Layer bei offener Bank (`C_Bank`).
  - Optionales `Majordomo: <Set-Namen>`-Tag direkt im Item-Tooltip (`TooltipDataProcessor`).

### Bugfixes, Onboarding v2 & Munitions-Automatik (`Core/AmmoTracker.lua`, `Core/ReagentManager.lua`, `Core/Onboarding.lua`, `Core/Settings.lua`)
- **Munition & Setwechsel (`Core/AmmoTracker.lua`, `Core/Wardrobe.lua`):**
  - Bei `0`-Bestand fällt die automatische Munitionswahl auf die beste **NPC-Händler-Munition** (`Accurate Slugs` / `Jagged Arrow`) zurück statt auf gecraftete Thorium-Munition, sodass das Händler-Top-Up sofort greift (gecraftete Munition wird bei Besitz/Pin weiterhin automatisch getrackt).
  - Behebt einen Lua-Fallback-Bug, bei dem ein gepinnter Pfeil-Typ bei ungesetztem Kugel-Pin in Schusswaffen-Sets hineinwirkte, sowie das Timing beim automatischen Munitionswechsel zwischen Bogen- und Gewehr-Sets (`EQUIPMENT_SWAP_FINISHED` / `PLAYER_EQUIPMENT_CHANGED(18)` mit verifiziertem Retry).
- **Zonenwechsel-Schutz für Reagenzien (`Core/ReagentManager.lua`):** Ladebildschirm- und Zonenwechsel-Grace-Fenster + `1,5 s`-Bestätigungstimer bei Drops auf `0` verhindern falsche `Out of ... (0/X)`-Warnungen beim Kontinent-/Instanzwechsel.
- **Onboarding & Einstellungen (`Core/Onboarding.lua`, `Core/Settings.lua`):** Einrichtungstour auf `TOUR_VERSION = 2` (6 Schritte, neuer Schritt 5 *Kleiderschrank* mit Erklärung Basis-Set vs. Situations-Layer; Bestandskunden springen einmalig direkt dorthin); Wardrobe-Optionen in den Einstellungen ergänzt und Toggle-Refresh für den On-Use-Trinket-Schutz korrigiert.
- **Tests, Schema & i18n:** DB-Schema non-destruktiv auf `v16` erweitert, **782 paritätische `enUS`/`deDE`-Keys**, **23/23 Lua-5.1-Testsuites** grün (neu: `Wardrobe_test.lua`).

## [0.10.0] - 2026-12-31

### Neues Klassenmodul: Krieger (`Modules/Warrior.lua`)
- **Schlachtruf & Befehlsruf (`Battle Shout` R1–R7, defensiv `Commanding Shout` `403215` falls gelernt):**
  - 1-Klick-Cast des höchsten gelernten Rangs (wirkt in WoW Forever auf Party & Raid), kampfsicherer Cast-Timer über `UNIT_SPELLCAST_SUCCEEDED` inkl. 3-px-Laufzeitbalken sowie 4-Eckpunkte-Gruppenanzeige außerhalb des Kampfs.
- **Haltung & Prot-Schild-Wächter:**
  - Live-Anzeige der aktiven Haltung (`Battle`, `Defensive`, `Berserker` — über `GetShapeshiftForm` in Forever auch im Kampf 100 % `plain`), Rechtsklick-Auswahlmenü und automatische Erkennung von Protection-Skillungen (`Core/SpecInspector`) inkl. Warnung auf Button & beim Ready Check bei fehlendem Schild oder abweichender Ziel-Haltung.
- **Munitions-Button & Slash-Befehle:**
  - Zeigt aktive Munition + farbcodierten Bestand, Rechtsklick-Wechsel/Pinning aus den Taschen; neue Befehle `/md shout` und `/md stance`.

### Klassenübergreifende Vorrats- & Leisten-Buttons (`Core/WeaponEnhancement.lua`, `Core/BuffFood.lua`, `Core/CampConsumables.lua`)
- **Waffensteine, Zauber-/Manaöle & Angelköder (`Core/WeaponEnhancement.lua`, alle Klassen):**
  - Togglebarer 1-Klick-Button unter *Vorräte* (`/md oil` / `/md stone`) für Wetzsteine, Gewichtssteine, Wizard-/Mana-Öle und Angelköder via `SecureActionButtonTemplate` (`type="item"` + `target-slot=16/17`).
  - Live-Erkennung von MH & Dual-Wield-OH über `C_Item.GetWeaponEnchantInfo` (filtert Schamanen-Imbues `type == 3` sauber heraus) + `C_PaperDollInfo.GetTemporaryEnchantmentInfo` (100 % `plain` im Kampf).
  - Intelligente Vorauswahl nach Waffe & Klasse (Nahkampf-Klinge/Stumpfwaffe, Caster-Öle, Angelrute → Angelköder) plus optionale Anbindung an Vorräte & Einkaufsliste.
- **Buff-Food-Button („Schnucker“, `Core/BuffFood.lua`, alle Klassen):**
  - Togglebarer 1-Klick-Essensbutton (`/md food`) mit automatischer *Well Fed / Satt*-Aura-Erkennung, Restlaufzeit-Balken und Rechtsklick-Auswahl aus den Taschen.
- **Lager & Proviant (`Core/CampConsumables.lua`, alle Klassen):**
  - Togglebarer, neutraler 1-Klick-Button (`/md camp`) für Out-of-Combat-Verbrauchsgegenstände wie Forever-Campfire-Kits, Elixiere, Fläschchen und Schriftrollen (ohne `target-slot`; Heil-/Manatränke und Bandagen bleiben bewusst draußen).
- **`Core/SecureButtons.lua` & `Core/FlyoutMenu.lua`:** Unterstützen ab sofort native `SetItemAction(itemID, targetSlot)`-Buttons (inkl. Item-Tooltips) sowohl auf der Leiste als auch in Radial-/Flyout-/Expand-Menüs.

### Smart-Munition, Einkaufsliste, Bank-Butler & Auto-Reparatur (`Core/AmmoTracker.lua`, `Core/ShoppingList.lua`, `Core/ReagentManager.lua`)
- **Smart-Munition & Köcher-Intelligenz (`Core/AmmoTracker.lua`):**
  - Automatische Erkennung von Bogen/Armbrust (Pfeile) und Schusswaffe (Kugeln) inkl. manuellem Pinning und Zwei-Waffen-Option (*Pfeile & Kugeln überwachen*).
  - Erkennt Jäger-Köcher & Munitionsbeutel über `bagType`-Bitmasken, schlägt passende Zielmengen bis `4000` vor und schließt Köcher-Slots beim Händler-Top-Up für normale Reagenzien aus.
- **Einkaufsliste, Charakter-Bank-Cache & AH-Suche (`Core/ShoppingList.lua`, `/md list` / `/md shop`, `[C]`-Button im Vollfenster):**
  - Gruppiert fehlende Reagenzien, Munition und eigene Raid-Vorräte in *Auf der Bank*, *Kaufen / Craften*, *Vorrätig* und *Aus / 0* — voll themefähig in `Modern`, `EllesmereUI` und `Blizzard`.
  - **Direkte Pflege im Fenster:** Drag-&-Drop-Zone für eigene Items aus den Taschen, inline editierbare Soll-Mengen (Eingabe + Mausrad, `Shift` für größere Schritte) und 1-Klick-Entfernen für eigene Einträge.
  - **Bank-Butler (`C_Bank` Character-Tabs):** Synchronisiert beim Öffnen der Bank den Charakter-Bankstand und holt fehlenden Proviant per 1-Klick-Button (direkt am `BankFrame` oder aus der Einkaufsliste) aus der Bank.
  - **Auktionshaus-Schnellsuche:** Klick auf ein fehlendes Item bei offenem `AuctionHouseFrame` sucht es direkt im AH.
- **Haltbarkeit & Auto-Reparatur (`Core/ReagentManager.lua`, `Core/ReadyCheck.lua`):**
  - Ready-Check-Warnung bei niedriger Ausrüstungs-Haltbarkeit sowie optionales automatisches Reparieren beim Händler (Shift überspringt; `/md repair [auto]`).
- **Tests, Schema & i18n:** DB-Schema non-destruktiv auf `v15` erweitert, **583 paritätische `enUS`/`deDE`-Keys**, **22/22 Lua-5.1-Testsuites** grün (neu: `AmmoTracker_test.lua`, `ShoppingList_test.lua`, `Warrior_test.lua`).

## [0.9.0] - 2026-12-30

### Settings-Redesign, Profile & Onboarding (`Core/Settings.lua`, `Core/ProfileUtil.lua`, `Core/Onboarding.lua`)
- **Neues Einstellungsfenster mit linker Sidebar & Live-Vorschau:**
  - 6 schlanke Kategorien (*Allgemein*, *Aussehen & Leiste*, *Vorräte & Händler*, *Warnungen & Ready Check*, *`<Aktive Klasse>`*, *Profile*), scrollbare gruppierte Sektions-Karten, moderne flache Toggle-Switches (`Theme.CreateThemedToggle`) und Quick-Buttons (*Layout entsperren*, *Keybind-Modus*, *Ansicht wechseln*, *Seite zurücksetzen*).
  - Reine `CreateTexture()`-Mini-Skizzen-Karten für Themes (*Modern / Blizzard / EllesmereUI*), Ansicht (*Vollfenster / Mini-Leiste*) und Auswahlmenü-Stile (*Radial / Flyout / Expand-Bar*) inkl. Hover-Vorschau im zuklappbaren rechten **`[Preview]`**-Panel.
  - Deklarative klassenspezifische Einstellungen (`GetSettingsControls` / `ResetModuleSettings`) für alle 4 Klassenmodule (*Mage*, *Paladin*, *Druid*, *Shaman*).
- **Profil-Export & -Import (`Core/ProfileUtil.lua`):** Über WoW Forevers natives `C_EncodingUtil` (`SerializeCBOR` + `CompressString` mit `Zlib`-Prüfsumme + `EncodeBase64`, Prefix `MD1:`) ohne Fremd-Bibliotheken — mit Whitelist-Validierung, Bereichs-Clamping, Kampf-Schutz und optionalen Bildschirmpositionen.
- **5-Schritte-Onboarding-Tour (`/md setup`, `Core/Onboarding.lua`):** Einmaliges Willkommens-/Setup-Fenster (`lastSeenTourVersion`, nie im Kampf, klares Opt-in) mit 3-Spalten-Wizard und Live-Vorschau für Look, Leiste & Menü, Vorräte, Warnungen/Cleansing-Grid und Schnellzugriffen.

### Leiste, Buttons, Layout- & Keybind-Modus (`Core/UI.lua`, `Core/SecureButtons.lua`, `Core/LayoutMode.lua`, `Core/KeybindMode.lua`)
- **Rahmenlose Mini-Leiste & Deckkraft:** Hintergrund/Rahmen im Mini-Modus ausblendbar (bei gesperrter Position verschwinden auch Grip, Padding und `+`, sodass die Leiste bündig wie eine ActionBar sitzt); Ruhe-Deckkraft (`30–100 %`) mit Auto-Highlight auf 100 % bei Warnung, Aktivität oder Mouseover.
- **Button-Anzeigen & Effekte:** Schlanker 3-px-Laufzeit-Balken (`Duration Bar`, beim Schamanen in Elementfarben), nativer Blizzard-`Cooldown`-Sweep (`SPELL_UPDATE_COOLDOWN` mit `IsSecret`-Guard & GCD-Filter), 4-Eckpunkte-Gruppenanzeige (`party1..4`, Klassenfarbe vs. Rot, Modus *Aus / Alle / Nur fehlende*) und optionales GPU-Pulsieren (`AnimationGroup`) bei Warnung/Ablauf.
- **Sichtbare Aktionen & Sichtbarkeits-Regeln:** Generisches 2-Spalten-Toggle-Grid pro Klasse (`hiddenActions[moduleId][key]`) sowie kampfsichere Sichtbarkeits-Regeln (*Solo anzeigen*, *In Gruppe/Raid anzeigen*, *Im Kampf ausblenden*) über WoWs `RegisterStateDriver`.
- **Layout-Modus (`/md unlock`) & Hover-Keybinds (`/md bind`):** Top-Steuerleiste (*Einrasten*, *Raster*, *Alle zurücksetzen*, *Fertig*) mit beschrifteten Drag-Boxen inkl. eigenem Reset für Vollfenster, Mini-Leiste, Warn-Toast und Cleansing-Grid; Hover-Keybind-Modus via `SetOverrideBindingClick` (inkl. Modifier, Maustasten & Mausrad, `Esc` löscht Bindung).

### Warnungen, Dispel-Hilfe, Cleansing-Grid & Bugfixes (`Core/Toast.lua`, `Core/DispelAlert.lua`, `Core/DispelGrid.lua`, `Core/ReadyCheck.lua`)
- **Wiederverwendbares `Core/Toast.lua`:** Aus `Core/ReagentManager.lua` extrahiert mit farbcodierten Akzentleisten und flexiblem Kanal-Routing (`Toast` / `Banner` / `Info-Text` / `Aus` + optional Chat).
- **Kampfsicherer Dispel-Alert & klickbares Cleansing-Grid (`Core/DispelAlert.lua`, `Core/DispelGrid.lua`):**
  - Automatische Erkennung gelernter Reinigungszauber (*Shaman*, *Druid*, *Paladin*, *Mage*, *Priest*) und sofortige Warnung bei reinigbaren Debuffs über `UNIT_AURA` (`HARMFUL|RAID_PLAYER_DISPELLABLE` + Fallback & Secret-Guard) auch mitten im Kampf.
  - Standardmäßig aktives, minimalistisches **Cleansing-Grid** aus festen `SecureActionButtonTemplate`-Quadraten (1 pro Gruppen-/Raid-Mitglied, farbcodiert bei Debuff mit `L`/`R`-Klickhinweis, klassenspezifischer Klick-Belegung inkl. *Purge* auf `Strg+Links`, Tooltip-Legende und eigenem `/md unlock`-Anker).
- **Ready-Check-Wächter (`Core/ReadyCheck.lua`):** Kampfsicherer Check auf `READY_CHECK` (und `/md readycheck`) für offene Buff-Warnungen und knappe/leere Reagenzien.
- **Reagenzien-Fix (`Core/ReagentManager.lua`):** 3-Sekunden-Grace-Window nach `PLAYER_ENTERING_WORLD` verhindert falsche `Out of ... (0/20)`-Warnungen bei kurzzeitig noch unsynchronisierten Taschen nach Ladebildschirmen/Kontinentwechseln.
- **Paladin (`Modules/Paladin.lua`):** Kürzere, lokalisierte `/md blessing`-Hilfetexte.
- **Tests & Schema:** DB-Schema auf `v14` migriert (non-destruktiv), 468 paritätisch geprüfte `enUS`/`deDE`-Keys, 19/19 Lua-5.1-Testsuites und `luacheck` mit 0 Warnungen.

## [0.8.0] - 2026-12-28

### Neues Klassenmodul: Schamane (`Modules/Shaman.lua`)
- **Totem-Sets & 4 Element-Slots im Normal-Stil:**
  - Nativer 1-Klick-Button für *Call of the Elements* (`66842`), *Call of the Ancestors* (`66843`) und *Call of the Spirits* (`66844`) per Rechtsklick-Auswahlmenü.
  - 4 Element-Buttons (`Erde`, `Feuer`, `Wasser`, `Luft` in `SHAMAN_TOTEM_PRIORITIES`-Reihenfolge) mit dynamischer Erkennung über `GetMultiCastTotemSpells`, bidirektionaler Synchronisation mit Blizzards MultiCast-Slots (`133–144` via `SetMultiCastSpell`), situativer Aktiv-Anzeige (`ALT`) ohne Überschreiben des Standards, Hinweis bei fehlenden Quest-Totem-Items und automatischem Ausblenden noch ungelernter Slots.
  - Kampfsichere Totem-Laufzeit-Timer über `UNIT_SPELLCAST_SUCCEEDED` + `GetTotemDuration` (ohne Zugriff auf geheime `GetTotemInfo`-Felder im Kampf).
  - *Totemic Recall* (`36936`) & Forever-*Totemic Call* (`437009`) über gemeinsamen Auswahl-Button.
- **Schilde, Waffenverzauberungen, Wiederbelebung & Reagenzien:**
  - *Lightning Shield* (R1–R7) & Forever-*Water Shield* (`408510`) mit farbcodiertem Aufladungs-Badge (`3+` blau/ok, `2` gelb, `1` rot) und sekundengenauem Restzeit-Countdown.
  - Waffenverzauberungen (*Rockbiter*, *Flametongue*, *Frostbrand*, *Windfury*) mit kampfsicherer Live-Erkennung über `C_Item.GetWeaponEnchantInfo` (60 min, aktives Icon) sowie Dual-Wield-Erkennung (MH + OH).
  - *Ancestral Spirit* (R1–R5) mit Gruppen-/Raid-Toten-Scan sowie `ReagentManager`-Integration für *Ankh* (`17030`), *Shiny Fish Scales* (`17057`) und *Fish Oil* (`17058`).
  - Neue Slash-Befehle `/md shield`, `/md imbue` und `/md totemset`; alle Schamanen-IDs & APIs empirisch in WoW Forever `1.60.1.71619` verifiziert, abgesichert durch `tests/Shaman_test.lua`.

### Paladin (`Modules/Paladin.lua`)
- **Raid- & Mehr-Paladin-Segen:** Berücksichtigt fremde Paladin-Segen in Gruppe & Raid, ersetzt nicht-optimale eigene Segen sofort durch den bevorzugten freien Segen, trennt Feral-Tank und Feral-DPS ohne Rollenraten und vermeidet unnötige Talent-Inspects bei einheitlichen Klassen (`HUNTER`, `ROGUE`, `PRIEST`, `MAGE`, `WARLOCK`) sowie eindeutigen Krieger-/Paladin-Rollen.
- Behebt einen Bug im Paladin-Segen-Scan (`expirationTime`-Durchreichung in `GetUnitBuffsWithSource` sowie Raid-Schleifen-Verschachtelung in `SetSpec`).

### Core, UI & Projekt
- **Core-Erweiterungen:** `Core/BuffScanner.lua` reicht Buff-Aufladungen (`applications`) mit durch; `Core/Init.lua` ergänzt `PLAYER_TOTEM_UPDATE`-, `UPDATE_MULTI_CAST_ACTIONBAR`-, `UNIT_SPELLCAST_SUCCEEDED`- und `UNIT_INVENTORY_CHANGED`-Routing inkl. sicherem In-Combat-Display-Refresh; `Core/UI.lua` & `Core/SecureButtons.lua` unterstützen lückenloses Zeilen-Reflow für ausgeblendete Buttons, `iconTexture`-Überschreibung und `timer.keepBadge`.
- **Lizenz & Roadmap:** Lizenz ab v0.8.0 auf **All Rights Reserved** umgestellt (`LICENSE`, `README.md`; frühere Releases bis v0.7.1 behalten für bestehende Kopien GPLv3). Gemeinsame Planungsnotiz für künftige UI-/Core-Verbesserungen ergänzt (`docs/shaman-and-ui-roadmap.md`).

## [0.7.1] - 2026-12-23

### Core & UI (Sekundengenaue Buff-Restlaufzeiten)
- **Leichtgewichtiger Core-Countdown-Ticker (`Core/BuffScanner.lua`, `Core/ActionUtil.lua`, `Core/UI.lua`, `Core/Init.lua`):**
  - Buff-Restlaufzeiten behalten ihr kompaktes Format (`1h`, `29m`, unter 60s `59s` … `0s`), aktualisieren sich jetzt aber sekundengenau (inkl. exaktem Minutenwechsel und ohne übersprungene Sekunden).
  - Nutzt die beim Scan bereits bekannte `expirationTime` über einen reinen Anzeige-Tick (`0.5s`) ohne zusätzliche Aura-, Taschen- oder Zauberbuch-Abfragen und schreibt nur bei echtem Anzeigewechsel (`GetDurationBucket`) – dadurch praktisch null CPU-/Speicherlast.
  - Zählt die Button-Timer auch während `InCombatLockdown()` sauber weiter, ohne `C_UnitAuras` aufzurufen oder den `Kampf: pausiert`-Footer zu überschreiben.
  - Gruppen-Tooltips (`AppendGroupMissingTooltip`) berechnen ablaufende Restzeiten beim Hovern ebenfalls live aus `expirationTime`.
- **Klassenmodule & Tests:** Durchgereicht für alle Klassenmodule (`Modules/Mage.lua`, `Modules/Druid.lua`, `Modules/Paladin.lua` inkl. Footer-Warnungen); neue Unit-Test-Suite `tests/UITimers_test.lua` sowie erweiterte Tests in `tests/BuffScanner_test.lua` und `tests/ActionUtil_test.lua`.

## Unreleased

- Paladin: Segen in Gruppen und Raids anhand der bestätigten Klassen-/Skillungs-
  Prioritäten auswählen; fremde normale und große Segen belegen ihre Familie.
  Eigene Segen bleiben bis zur Auffrischungsschwelle erhalten. Bei unlesbarem
  Urheber oder vollständig belegten Familien wird nicht geraten.
- Manuelle Skillungszuordnung unterstützt Raidmitglieder. Buff-Urhebererkennung
  über `sourceUnit` und Gruppen-/Raidverhalten müssen noch live geprüft werden.

## [0.7.0] - 2026-12-22

### Core & UI (Reagenzien-Vorräte, Warnungen & Händler-Top-Up)
- **Neues klassenübergreifendes Kernmodul `Core/ReagentManager.lua`:**
  - **Händler-Nachkauf (Top-Up):** Füllt beim Öffnen eines passenden Händlers fehlende Reagenzien bis zum konfigurierten Zielbestand auf – wahlweise vollautomatisch (**Auto Top-Up**, standardmäßig *aus*, Shift beim Ansprechen überspringt einmalig) und/oder über einen **1-Klick-Nachkauf-Button** direkt am `MerchantFrame` (inkl. Kosten-/Mengen-Tooltip).
  - Empirisch gegen WoW Forever `1.60.1.71542` abgesichert: kauft strikt nur reine Gold-Items (`not hasExtendedCost`), rechnet Bezahlbarkeit selbst gegen `GetMoney()`, berücksichtigt Verkaufspackungen (`pack > 1`, z. B. 20er-Packs bei *Symbol of Kings*), stückelt über `GetMerchantItemMaxStack` und prüft freie Taschenplätze inkl. angefangener Teilstacks.
  - **Individuell schaltbare Vorrats-Warnungen:** Visuelle Hervorhebung (Button-Rand, Tooltip, Footer), einmalige Warnung beim Unterschreiten der Schwelle, gebündelte Erinnerung beim Betreten einer Hauptstadt (`uiMapID` + Forever-Fallback über `IsResting()` + Trade-Channel) sowie Warnung nach jedem Reagenz-Cast unterhalb der Schwelle (`UNIT_SPELLCAST_SUCCEEDED`, auch im Kampf aktiv).
  - **Flexible Ausgabekanäle & Majordomo-Toast:** Chat-Ausgabe und Bildschirm-Meldung getrennt konfigurierbar (`Aus` | `Toast` | `Banner` via `RaidWarningUtil` | `Info-Text` via `UIErrorsFrame`). Der eigene Majordomo-Toast nutzt das aktive Theme (`Modern` / `Blizzard` / `EllesmereUI`), zeigt Item-Icon und farbigen Akzentrand, lässt sich frei verschieben und direkt aus den Einstellungen testen.
- **Settings-Fenster mit Tabs (`Core/Settings.lua`, `Core/Init.lua`, Schema v9):**
  - Aufgeräumte Tab-Navigation **`Allgemein`** | **`Vorräte`** im Einstellungsfenster (nicht-destruktive `MajordomoDB`-Migration auf Schema v9).
  - Im Tab `Vorräte` lassen sich alle Händler- & Warn-Elemente einzeln schalten sowie pro gelerntem Reagenz Warnschwelle und Zielbestand (frei oder per Schnellbutton `Aus` / `1x` / `2x` Stack) einstellen; zusätzlich `/md reagents [autobuy|test|reset]`.

### Klassenmodule & Tests
- **Mage (`Modules/Mage.lua`):** Überwacht & kauft Teleportrunen (`17031`), Portalrunen (`17032`) sowie neu **Arcane Powder (`17020`)** für *Arcane Brilliance*.
- **Paladin (`Modules/Paladin.lua`):** Überwacht & kauft *Symbol of Kings* (`21177`, 20er-Pack / 100er-Stack) und *Symbol of Divinity* (`17033`), sobald die jeweiligen Zauber gelernt sind.
- **Druid (`Modules/Druid.lua`):** Überwacht & kauft das aktive *Gift of the Wild*-Reagenz (`17021`/`17026`) und den aktuellen *Rebirth*-Samen (`17034`–`17038`).
- **Tests & i18n:** Vollständige `enUS`/`deDE`-Übersetzung (273 Keys), neue Unit-Test-Suite `tests/ReagentManager_test.lua` und erweiterter Modul-Vertragstest (`GetReagentSpecs`) in `tests/ModuleContract_test.lua`.

## [0.6.0] - 2026-12-21

### Core & UI (Skalierbarkeit, Layout & Auswahlmenüs)
- **Skalierbare Mini-Leiste & Vollfenster (`Core/UI.lua`, `Core/SecureButtons.lua`):**
  - Mini-Leiste jetzt pixelgenau konfigurierbar: Icon-Größe (`24–64 px`, Standard `32 px`), Icon-Abstand (`0–16 px`, Standard `5 px`) und Außenrand (`0–16 px`, Standard `7 px`) – perfekt bündig anpassbar an Blizzard-Standard (`45 px`) oder Custom-ActionBars (z. B. EllesmereUI `50 px`).
  - Icon-Badges (`R2`, Restdauer), Menü-Indikator und Blizzard-Slot skalieren automatisch mit der Button-Größe mit.
  - Vollfenster separat skalierbar (`70–150 %`, Standard `100 %`) ohne Verpixelung der Mini-Leiste.
- **Neues Slider-Widget im EllesmereUI-Stil (`Core/Theme.lua`, `Core/Settings.lua`):**
  - Wiederverwendbare `Theme.CreateThemedSlider`-Zeile mit Akzent-Füllbalken, Mausrad-Feinjustierung und direktem Zahlen-Eingabefeld für exakte Pixel/Prozent in allen drei Themes (`Modern`, `Blizzard`, `EllesmereUI`).
  - Ersetzt auch den bisherigen `−/+`-Stepper für *Icons pro Reihe/Spalte* (`Auto` / `2–12`) und ergänzt einen separaten **„Standard“**-Reset-Button für Layout & Skalierung (Positionen bleiben erhalten).
- **Überarbeitetes lineares `Flyout` & wählbare Menü-Richtungen (`Core/FlyoutMenu.lua`, `Core/Settings.lua`):**
  - `Flyout` klappt jetzt klar getrennt von `Expand-Bar` als kompakte, titellose Icon-Linie direkt am geklickten Button aus (senkrecht zur Mini-Leiste bzw. direkt neben dem Icon im Vollfenster).
  - Konfigurierbare Ausklapprichtungen für Vollfenster (`Links`/`Rechts`, Standard `Links`), horizontale Mini-Leiste (`Oben`/`Unten`, Standard `Oben`) und vertikale Mini-Leiste (`Links`/`Rechts`, Standard `Links`) mit automatischer Bildschirmrand-Überwachung; die Richtungs-Optionen blenden sich im Einstellungsfenster dynamisch nur bei gewähltem `Flyout` ein.
- **Getrennte Positionen für Vollfenster & Mini-Leiste (`Core/UI.lua`, `Core/Init.lua`, Schema v8):**
  - Vollfenster (`fullPos`) und Mini-Leiste (`miniPos`) speichern ihre Bildschirmposition ab sofort unabhängig voneinander (non-destruktive Migration bestehender Profile; `/md reset` setzt beide zurück).
- **Slash-Befehle & Tests:** Neue Optionen `/md bar size|gap|pad|reset`, `/md scale <70-150|reset>`, `/md menu full|mini <direction>`, vollständige `enUS`/`deDE`-Texte und neue Unit-Test-Suite `tests/UILayout_test.lua`.

## [0.5.2] - 2026-12-20

### Core & UX (alle Klassenmodule)
- **Ampel-Logik für Gruppenbuffs:** Gelber `warn`-Rahmen (samt gelbem Badge, Status und Summary), wenn man selbst den Buff noch hat und nur andere Gruppenmitglieder fehlen oder der Buff bald abläuft; Rot (`alert`) nur noch, wenn der Buff einem selbst komplett fehlt.
- **Dynamische Warnschwelle für Kurzzeit-Buffs (`Core/BuffScanner.lua`):** Liest `aura.duration` und deckelt die Warnschwelle auf höchstens 20 % der Gesamtdauer (z. B. max. 2 Min. bei 10-Min.-Dornen, max. 1 Min. bei 5-Min.-Segen), während 30–60-Min.-Buffs weiterhin die eingestellten 3m / 5m / 10m nutzen.
- **Klare Trennung „Fehlend“ vs. „Läuft ab“ (`Core/ActionUtil.lua`, `Locale.lua`):** Ablaufende Gruppenbuffs werden im Status und Tooltip als `Expiring` / `Läuft ab` inklusive Restdauer je Spieler angezeigt statt fälschlich als `Missing`.
- **Echte Zauberreichweite & Self-First-Priorität (`Core/BuffScanner.lua`):** Prüft per `C_Spell.IsSpellInRange` (mit Fallback `UnitInRange` → `UnitIsVisible`) die reale Reichweite (z. B. 30 yd für MdW, Dornen, AI, Segen, Rez), kennzeichnet entfernte Ziele direkt als `out of range` und priorisiert im Raid immer zuerst den eigenen Charakter, dann Ziele in Reichweite.

## [0.5.1] - 2026-12-20

### Core
- **Neues Core-Submodul `Core/SpecInspector.lua`:** Sprachunabhängige Gruppen-Rollen- & Talentbaum-Erkennung über WoW Forevers live verifizierte **`C_Traits`**-API (`skillLineID`-basiert inkl. `spent == nil -> 0`-Handling bei 0-Punkte-Bäumen, gedrosseltem `NotifyInspect`, `InspectFrame`-Guard, 60s-Cache, `IsTank`-Helfer und Updates bei Talent-/Rollenänderungen).

### Paladin & Druid
- **Paladin (`Modules/Paladin.lua`):**
  - Auf `Core/SpecInspector` umgestellt (ersetzt die in WoW Forever leere `C_SpecializationInfo`-Abfrage); erkennt jetzt auch Krieger ohne zugewiesene Gruppenrolle automatisch als Tank (`protection`) vs. Schaden (`arms`/`fury`).
  - **Skillungsabhängige Erinnerungen:** Zorn der Gerechtigkeit nur bei Schutz-Skillung überwachen; bei Heilig stattdessen *Oath of Light* auf dem ausgewählten Tank prüfen (`/md oath target` / `/md oath auto`); bei Vergeltung wird der Erinnerungsbutton ausgeblendet. Unbekannte Skillungen und nicht lesbare Daten werden sicher angezeigt (Live-Test von *Oath of Light* steht noch aus).
- **Druid (`Modules/Druid.lua`):** Dornen im `TANK`-Modus nutzt jetzt `Core/SpecInspector.IsTank(unit)` (erkennt auch in Gruppen ohne Rollenzuweisung automatisch Protection-Krieger und Protection-Paladine); redundante Initialzuweisung für `luacheck` bereinigt.

### Tests
- Neue `tests/SpecInspector_test.lua` sowie aktualisierte `C_Traits`- und Paladin-Erinnerungs-Tests in `tests/PaladinBlessings_test.lua` und `tests/Druid_test.lua`.

## [0.5.0] - 2026-12-20

### Druid Module
- **Neues Klassenmodul `Modules/Druid.lua`** (alle 27 Spells + 7 Reagenzien gegen Forever-DB2 und live via `/fp verify druid` in Build `1.60.1.71542` verifiziert):
  - **Mal der Wildnis / Gabe der Wildnis:** Einzel- und Gruppen-/Raid-Buff (R1–R7 bzw. R1–R2) per Rechtsklick-Auswahlmenü inkl. Beeren-/Dornwurz-Zähler (`17021`/`17026`).
  - **Dornen (`Thorns`):** R1–R6 mit wählbarem Zielmodus über Rechtsklick-Menü und `/md thorns [self|tank|all|off]` (Standard: `SELF` fürs Solo-Leveln; `TANK` für Dungeons; `OFF` schaltet den Hinweis stumm).
  - **Wiederbelebung (`Revive` / `Rebirth`):** Forever-Out-of-Combat-`Revive` (R1–R5) und `Rebirth` (R1–R5) mit automatischem Scan toter Gruppenmitglieder und Samen-Vorrat für den höchsten gelernten `Rebirth`-Rang (`17034`–`17038`).
  - **Teleport: Mondlichtung (`18960`):** 1-Klick-Button ab Level 10.
  - `Omen of Clarity` (`16864`) ist in WoW Forever live bestätigt passiv und wird daher nicht als nachzubuffender Self-Buff getrackt.

### Core & Refactoring
- **Gemeinsame Core-Infrastruktur extrahiert (keine Duplikate zwischen Klassenmodulen):**
  - `Core/Init.lua`: Zentraler Secret-Value-Guard `core.IsSecret(value)`.
  - `Core/SpellUtil.lua`: Zentraler Reagenzien-/Item-Zähler `SpellUtil.CountItemSafe(itemID)`.
  - `Core/ActionUtil.lua`: UI-frame-freie (headless testbare) Status-Farbpalette (`COLORS`), `EvaluateItemStock`, `EvaluateSelfBuff`, `EvaluateGroupBuff` und `AppendGroupMissingTooltip`; `Modules/Mage.lua` und `Modules/Paladin.lua` darauf umgestellt.
  - `Core/BuffScanner.lua`: `ScanGroup` unterstützt jetzt neben Klassentabellen auch Prädikat-Filterfunktionen `function(unit, classFile)`; zusätzlich `ScanDeadGroupMembers()` für alle Rez-Klassen (strikt außerhalb `InCombatLockdown()`).
  - `Core/FlyoutMenu.lua`: Unterstützt reine Modus-Optionen (`selectOnly = true`) ohne Zaubercast.
- **Qualität & Tests:** Neue Unit-Test-Suites (`tests/Druid_test.lua`, `tests/ActionUtil_test.lua`), erweiterte Tests für `BuffScanner`, `SpellUtil` und `ModuleContract`, vollständige `enUS`/`deDE`-Lokalisierung.

## [0.4.2] - 2026-12-19

- Paladin: In Gruppen mit einem Paladin den besten Segen je Mitglied vorschlagen;
  Spezialisierungen können automatisch erkannt oder pro Spieler gesetzt werden.
  Keine automatische Zauberausführung und kein Ersatz bei ungelerntem Segen.
- Die Implementierung der Segensauswahl liegt zusammen mit dem Paladin-Modul in
  `Modules/Paladin.lua`.
- Die Forever-Spell-IDs und Inspect-Ergebnisse sind noch im Spiel zu verifizieren;
  Raids und Gruppen mit mehreren Paladinen sind von der neuen Auswahl ausgenommen.
- Große Segen werden noch nicht erkannt oder vorgeschlagen. Automatische
  Inspect-Abfragen können sich mit anderen Addons überschneiden.
- Bekannte Einschränkungen: Bei unvollständigen Gruppendaten kann die bisherige
  Auswahl greifen; die Zauberreichweite wird nicht geprüft und die manuelle
  Standardsegen-Auswahl wirkt im Gruppenmodus nicht auf den Hauptbutton.

## [0.4.1] - 2026-12-19

### Core & Media
- **Eigenes Addon-Icon & Logo:** Stilisiertes goldenes „M“-Emblem (`Media/Icon.tga` für In-Game-Minimap & AddOn-Liste via `## IconTexture`, `Media/Logo.png` fürs Repo).
- **Minimap-Button (`Core/MinimapButton.lua`):** GPLv3-sauberer Hybrid-Ansatz ohne Fremd-Libs – nutzt automatisch `LibDBIcon-1.0` + `LibDataBroker-1.1` falls geladen, sonst eigenen standardkonformen Minimap-Button (rund & quadratisch via `GetMinimapShape`, sammlerkompatibel) plus Blizzards natives Addon-Compartment.
- **Steuerung & Einstellungen:** Linksklick (Fenster), Shift+Linksklick (Mini-Leiste), Rechtsklick (Einstellungen), Ziehen (Position); umschaltbar per Checkbox in den Einstellungen oder `/md minimap` (`MajordomoDB` Schema v5).
- **Lizenz:** Offizielle GNU GPLv3 (`LICENSE`) ergänzt und automatisch im Release-ZIP enthalten.

## [0.4.0] - 2026-12-19

### Core
- **Konfigurierbare Mini-Leiste:** Ausrichtung (`Horizontal` / `Vertikal`) sowie mehrreihiger/mehrspaltiger Umbruch (`Auto` oder `2–12` Icons pro Reihe/Spalte) über Einstellungen (Stepper) und `/md bar horizontal|vertical|auto|2-12`.
- **Auswahlmenüs angepasst:** `Flyout`, `Radial` und `Expand-Bar` orientieren sich jetzt sauber an vertikaler und mehrreihiger Mini-Leiste.
- **In-Game-Versionshinweis (`Core/VersionCheck.lua`):** Sparsamer Peer-to-Peer-Abgleich über `C_ChatInfo.SendAddonMessage` (`GUILD`/`PARTY`/`RAID`, 5-Minuten-Cooldown, strikt außerhalb Kampf/Lockdown) mit einmaligem Chat-Hinweis bei neuerer Version.
- **SavedVariables-Schema v4:** Non-destructive Migration für `db.ui.miniOrientation` und `db.ui.miniMaxPerLine`.
- **Paladin-Starter-Skelett & Multi-Class-Core:** `Core/BuffScanner.ScanGroupByClass`, trade-optionale UI/Settings, `Modules/Paladin.lua` (Starter-Gerüst, Forever-Spell-IDs noch zu verifizieren) und `CONTRIBUTING.md`.
- **Release-Automatisierung:** GitHub-Workflow packt bei jedem `v*.*.*`-Tag automatisch eine saubere `Majordomo-vX.Y.Z.zip`.

## [0.3.0] - 2026-12-19

### Core & Mage
- Auswahlmenüs per Rechtsklick in 3 Stilen (`Radial`, `Flyout`, `Expand-Bar`) mit echten Secure-Action-Buttons.
- 3 Live-Themes: `Modern`, `Blizzard` und `EllesmereUI` (via `EllesmereUI.RegisterSkin`).
- Mage-Portal- & Teleport-Button mit Runen-Zähler und dynamischem `C_SpellBook`-Scan.
- Einstellungsfenster (`/md config`), Drag-Griff + Alt+Drag in der Mini-Leiste.

## [0.2.0] - 2026-12-19

### Core & Mage
- Erste vollständige Core-Suite (BuffScanner, SecureButtons, TradeManager, UI, i18n `enUS`/`deDE`) und Mage-Modul (Wasser, Brot, Rüstung, Arkane Intelligenz, Auto-Handel).
