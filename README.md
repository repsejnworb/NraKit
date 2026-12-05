<p align="center">
  <img src=".github/logo.png" alt="NraKit logo" width="200">
</p>

# NraKit

A WoW Forever addon with a collection of small quality-of-life tweaks.

Every feature is **off by default**, so turn on only what you want.

## Features at a Glance

Grouped as in the NraKit window.

- **Alerts & Toasts**
  - [Alerts & Toasts](#alerts--toasts): how NraKit's messages look: cards at the top of the screen, or the original text
- **Interface**
  - [Class-Colored Health Bars](#class-colored-health-bars): players' health bars in their class colour
  - [Engaged-Only Nameplates](#engaged-only-nameplates): full nameplates only for what's fighting you
  - [Cooldown Manager Fade](#cooldown-manager-fade): cooldown bars fade out after combat
  - [Damage Meter Look](#damage-meter-look): a clean, flat damage meter
  - [Hide Micro Menu Notifications](#hide-micro-menu-notifications): no more "new" dots on the menu buttons
  - [Radial Menus](#radial-menus): hold a key, flick to a spell, item or mount, let go
- **Classes**
  - [Warrior](#warrior)
    - Proc alerts for Overpower, Revenge, Victory Rush and Execute
    - Tactical Mastery mark on the Personal Resource Display's rage bar
- **Quests**
  - [Best Quest Reward](#best-quest-reward): marks the reward that sells for the most
  - [Quest Level](#quest-level): quest levels in front of their titles
  - [Quests to Turn In](#quests-to-turn-in): finished quests by where you hand them in
  - [Quest Tracker](#quest-tracker): NraKit's own tracker for quests, recipes and achievements
- **Bags & Items**
  - [Bag Tithe](#bag-tithe): your least valuable slots, to sell or delete
  - [Potential Upgrades](#potential-upgrades): arrows on gear that beats what you wear
  - [Inventory Tracker](#inventory-tracker)
    - How many of an item each character has, and where, in its tooltip
    - A browser of every character's bags, bank, mail and gear
    - Which of your characters know a recipe
    - Every character's gold, by hovering yours
  - [Open Clams](#open-clams): opens your clams, one click each
  - [Wishlist](#wishlist): gear you want, by slot, ticked off when you get it
- **Professions**
  - [Known Recipes](#known-recipes): a green check on recipes you already know
  - [Sous Chef](#sous-chef): cooking recipes you're only a vendor item short of
  - [Double-Click Fishing](#double-click-fishing): double right-click to cast
- **Auction House**
  - [Sell List](#sell-list)
    - What's worth selling, by auction house and vendor price
    - Ranked by how much more the auction house pays
    - Opens beside the auction house, merchants, bank or mailbox
    - Takes items out of your bank and mail for you
  - [Auctionator Prices](#auctionator-prices)
    - What each Waylaid Crate bundle costs, and a shopping list for them
    - What a craft costs, on recipe tooltips
- **Mail**
  - [Mail](#mail)
    - Open only the mails you tick (Shift-click for a range)
    - Collect just auction gold, purchases or expired auctions
    - Subjects written from what you attach; the last recipient remembered
    - Alt+click to attach every stack of an item
- **Trackers & Reminders**
  - [Unspent Talent Points](#unspent-talent-points): a nudge while you have points to spend
  - [Unlearned Abilities](#unlearned-abilities): spells on your bars you no longer know stand out
  - [Reminders & To-Dos](#reminders--to-dos)
    - Reminders at a time, a level, a zone or your next login
    - To-dos on a list on screen, zone ones while you're there
    - Notes for your other characters
  - [Campfire Timer](#campfire-timer): a timer while you rest at a campfire
  - [Farm Goals](#farm-goals)
    - Goals for items, gold, skills, levels and more, with progress bars
    - Rate per hour, time left and what it's worth
    - A fanfare when one's done, and a history
  - [Unit Scanner](#unit-scanner): an alert when a mob or player from your list shows up
  - [Notifications](#notifications)
    - Alerts for chat: an NPC speaking, words in Trade, any whisper while AFK
    - Alerts for values: bags nearly full, health and mana back, low durability
    - Buffs running out, landing, being attacked, loot, quests and cooldowns
    - A card with the NPC's face, your note and its own sound
- **Social**
  - [Player Notes](#player-notes)
    - Labels, tags, stars and dated notes on players
    - Warnings when someone you'd avoid joins your group
    - Share notes with friends in chat
  - [Inspect Anything](#inspect-anything): one key to inspect your target's gear
  - [Leave Group with /leave](#leave-group-with-leave): leave any group with /leave
- **Tools**
  - [Lookup](#lookup)
    - Every item in the game by name or ID
    - Every spell, with its class
    - Every recipe, with what it costs and earns
  - [Copy Wowhead Link](#copy-wowhead-link): Ctrl+C on anything for its Wowhead link
  - [Shortcuts](#shortcuts): /remind, /todo, /item and more, as short commands
  - [NraKit Button](#nrakit-button): NraKit's icon anywhere on screen

## Getting Started

### The NraKit Window

Type `/nrakit` (or `/nra`) to open NraKit's window.

- Features are grouped in a sidebar, with a search box, an on/off switch per feature and its options
  right underneath.
- **Starter packs** at the top of All Features: Questing, Gathering & Farming, Auction House & Mail and
  Everyday Comforts, each a set of features turned on with one click (each keeps its own switch). Hide
  them once you're set up.
- A feature with a message on screen has a **Preview** button on its card, to see it with made-up content.
- The same settings are also in the game's Settings panel under **AddOns → NraKit**.
- NraKit's windows (Settings, Inventory, Goals, Notes, Lookup, Wishlist, Reminders & To-Do, Notifications, Shopping List,
  Sell List) work as **tabs of one window**. Only the tabs of features you've turned on show, on a second row when
  they don't fit. Opening one whose feature is off (by its command) says what it does and turns it on with one
  click.
- NraKit is also in the **addon button by the minimap**: left-click for settings, right-click for a
  menu of its windows.

<img width="783" height="558" alt="nraKitUI" src=".github/screenshots/nraKitUI.png" />

### Profiles

Each character uses a **profile**: a set of NraKit's settings. Everything starts in **Default**, so
nothing changes until you make another, for an alt that wants other features or another layout.

- A profile holds every feature's on/off switch, its settings and **where things are on screen** (the
  lists, the NraKit button). Your goals, reminders, notes, wishlist and lists aren't in it: they stay
  as they are, whichever profile you use.
- The **Profiles** page in the NraKit window (the sidebar says which one you use): **New** (a copy of
  the one in use), **Use** another (its settings at once), **Copy Into Mine**, **Rename**, **Delete**
  and **Reset to Defaults** (those last ones ask again first). It says which characters use each one.
- `/nra profile` says which one you use; `/nra profile <name>` switches (from a macro too).

### What's New and Updates

- **What's New** (`/nra new`, at the top of the NraKit window) lists what changed in each version, and
  new features can be turned on right there.
- After an update, NraKit says so in one chat line.
- It also tells you when a **newer version is out**, if someone in your guild or group already has it.
  NraKit shares its version with other NraKit users there; switch it off on the What's New page.
- `/nra who` lists who in your guild and group runs NraKit, which version, and how many NraKit users
  you've come across (this session and in all).

### Chat Commands

- `/nra help` lists the chat commands; add `help` after one for details (e.g. `/nra goal help`).
- `/nra preview` shows any of NraKit's on-screen messages (goal complete, quest reminders, alerts...)
  with made-up content, to see how they look (e.g. `/nra preview goal`).
- `/nra debug` lists the features that can log what they do, to report a problem: `/nra debug sell`
  turns one on, `/nra debug copy` shows the last lines in a box to copy, `/nra debug off` stops it.

### Sounds

Alert sounds (Campfire Timer, Unit Scanner, Notifications, Farm Goals, Player Notes, Reminders & To-Dos) can be changed:

- Pick from a short list of good ones (hover to hear them).
- Or use **More sounds...** to search every game sound, plus any sounds other addons share through
  LibSharedMedia.

## Features

Grouped as in the NraKit window.

### Alerts & Toasts

How NraKit's messages on screen look, for every feature: goals done, arriving in a zone with quests
to hand in, notifications, reminders, abilities you no longer know. Always on: just its options.

- **Cards** (the default): translucent cards in one stack at the top of the screen, a picture, what
  happened, and a line along the bottom showing how long it stays. The mouse on one keeps it up;
  right-click it (or its x) to dismiss it; a goal done gets a shine.
- **Original:** the floating text in the middle of the screen. Notifications, reminders and anything with
  buttons stay cards.
- **Move Alerts** puts the stack where you like. Set how see-through and how big the cards are, how
  long they stay and how many show at once: a **live preview** in the settings shows each change at
  once. **Preview Alerts** shows one of each on screen.

[Back to the overview](#features-at-a-glance)

### Interface

#### Class-Colored Health Bars

Player, target, target of target, focus and party frames show **class-colored health bars** when the
unit is a player. NPCs keep the default color.

#### Engaged-Only Nameplates

Full nameplates only for enemies that are **actually fighting you** (optionally your group too).

- Other enemy NPCs are hidden (in or out of combat), or optionally show just their name, styled like
  the game's own overhead names.
- Target, focus and enemy players always get full plates.
- Optionally turns enemy nameplates **on when entering combat and off when leaving it**. If you turned
  them on yourself (V key), they stay on.
- Hidden plates can still be clicked where their bar would be, because addons can't change a plate's
  click area during combat.

<img width="600" height="441" alt="engagedNameplatesOnly" src=".github/screenshots/engagedNameplatesOnly.png" />

#### Cooldown Manager Fade

The game's **Cooldown Manager** bars show in combat and **fade out a while after it**, animated,
instead of just vanishing.

- Set the bars to **Always** in Edit Mode: one set to "In combat" is hidden by the game before it can
  fade. Visible is the bar's own Edit Mode opacity.
- Pick **which bars**: Essential Cooldowns and Utility Cooldowns (on by default), Tracked Buffs and
  Tracked Bars.
- **Stay after combat** (10 seconds), **Fade over** (2 seconds) and **Faded opacity** (0%, or a
  faint trace).
- They also come back with a **hostile target** (lining up a pull), fading right away when you drop
  it, and while the **mouse is over** a bar. Each is an option.
- Every change is animated: fading in is quick, but never a jump.

#### Damage Meter Look

A **clean, flat look** for the game's own damage meter.

- The header becomes a thin dark strip with a small gold title and small grey buttons (optionally only
  while the mouse is over the meter).
- The bars get a flat fill in a softer class colour, with outlined text.
- Size, style, icons and class colours are still set in Edit Mode.
- Turning it off asks for a reload to bring back the game's look.
- `/nra dps` shows or hides the damage meter (the game's own setting), whether or not the look is on.
  `/nra dps show` and `/nra dps hide` do one or the other. With the meter's visibility set to
  **Always** in Edit Mode, `/nra dps` alone decides (NraKit doesn't change Edit Mode for you).

<img width="336" height="145" alt="damageMeterLook" src=".github/screenshots/damageMeterLook.png" />

#### Hide Micro Menu Notifications

- Hides the blue "new" dot on the Shop button.
- Shows the Legacy button's dot only while you have unspent Legacy Tree points (not for every new
  challenge).

#### Radial Menus

**Rings** of your spells, items, mounts, toys and macros, like OPie's: **hold a ring's key**, flick the
mouse toward a slot and **let go** to use it. Works in combat.

- **On tap:** let go without moving to use the ring's **tap slot** (a gold dot), or keep the ring
  open to be clicked (the middle is the tap slot; right-click or Esc closes it).
- Comes with a **Target Markers** ring: the skull on top, the others round it, and a tap clears the
  target's marker. And a **Trade Skills** ring: every profession's window (Disenchant, a campfire, Find
  Minerals and Find Herbs, and Forever's camp skills too), each character seeing only the ones it knows. Give them a key to use them.
- And a **Quest Items** ring that **fills itself**: the quest items in your bags you can use, items
  that start a quest, and the item buttons your quest log has. They come and go as you loot and hand
  in (out of combat: in combat the ring stays as it was until it ends).
- **Spells you don't know** are left out of the live ring (any rank counts), so one ring fits all your
  characters. The editor still shows them.
- **The editor** (`/nra rings`): the ring's name and its key (a keycap: click it, press the key), and
  the ring itself, big, with a **"+"** where the next slot goes.
  - **One search** under the ring finds spells, items, mounts, toys, macros, raid markers, your other
    rings and **NraKit's own windows** (Farm Goals, Notifications...), saying what each is. **More...**
    has markers, rings and windows to click, and **Macro Text** for any macro line.
  - **Drop** spells, items, mounts, toys and macros on the ring, and **drag** a slot round to move it.
  - Beside it, the **inspector**: the ring's own settings, or, with a slot clicked, that slot: change
    it (it keeps its name, icon and Show Only), give it a name or the icon of a spell or item, Show
    Only, make it the tap slot, remove it.
  - **...** has Share in Chat, Duplicate and Delete (it asks first).
- **Rings inside rings:** put one of your rings on another. Let go on it and that ring opens in its
  place, to click one of its slots.
- **Show Only:** a slot can show only in or out of combat, in a group or solo, mounted or not,
  indoors or outdoors. It's checked each time the ring opens; the others close up round the gap.
- **Share in Chat** puts a link to the ring in your chat box. Others with NraKit click it to see the
  ring (and every slot, macros in full) and add it, with the rings inside it. Your key stays yours.
- A ring can be **for** everyone, one class or one character. Its key can have Alt, Ctrl or
  Shift, or be a mouse button (4, 5 or the middle one); NraKit says when it replaces one of the game's
  bindings.
- **After use:** close the ring, or keep it open for the next (mark three targets in a row); Esc or
  right-click closes it.
- **Number keys:** while a ring is open, 1 to 9 and 0 use its first ten slots (numbered on the ring),
  instead of your action bar.
- **Tooltips** of the slot you point at show beside the ring, and slots turn **red** out of range of
  your target and **blue** when you're short of mana or rage, as action bars do.
- Spells cast your **highest rank**. Cooldowns sweep round each slot (in combat the game hides the
  times, so slots on cooldown are greyed out instead), and items show how many you carry.
- **Import from OPie** (with OPie loaded) copies the rings you made there: spells, items, mounts,
  toys, macros, macro text, raid markers, rings inside rings and their show-when conditions. OPie's
  own special slots are left out (it says which). Unbind them in OPie so the keys are NraKit's.
- **Settings** (also the button under the rings): on tap, after use, where rings open, number keys,
  tooltips, size and cooldown numbers. **Each ring can have its own** on tap, after use, opening
  place, number keys and size, in the editor's inspector: **Default** follows Settings (and says what
  that is), and what a ring sets itself shows in gold. `/nra preview rings` shows one in the middle
  of the screen.

[Back to the overview](#features-at-a-glance)

### Classes

#### Warrior

**Tactical Mastery mark:** the rage bar of the **Personal Resource Display** shows a small arrow at how much rage you **keep when you
change stance**: 10 from Tactical Mastery, plus 5 per rank of Improved Tactical Mastery. It follows what you've
learned and your talents by itself. The arrow sits at the top, bottom or both, at the size you like, and you can
shade the bar up to it.

**Proc alerts:** the game shows no proc glow for **Overpower, Revenge, Victory Rush and Execute**, so NraKit makes
their action buttons glow (the game's own proc glow) while you can use them. Bright means press it now; dim means
it's up but you're short of rage or it's on cooldown. A thin gold bar along the button drains as the proc runs out,
turning orange with the glow pulsing at the end; Victory Rush also counts down its seconds. Its time comes from its
buff; NraKit learns Overpower's and Revenge's the first time one runs out.
Optionally a sound, and the icon next to the Personal Resource Display's rage bar.

[Back to the overview](#features-at-a-glance)

### Quests

#### Best Quest Reward

When a quest offers a choice of rewards, a **gold coin** marks the one that sells to a vendor for the
most gold (vendor price × stack size).

#### Quest Level

The quest's level in front of its title in the quest dialog and quest details, e.g.
"[24] The Defias Brotherhood", colored by difficulty like the quest log.

#### Quests to Turn In

`/nra done` (or a key under Key Bindings → NraKit) shows a small window listing your **finished quests
by the zone you turn them in**: the zone you're in first, then the nearest ("Wetlands (6): The Doomed
Fleet, ...").

- **Click** a quest to open the map on it (its turn-in shows there; the list stays open).
- **Right-click** it, or click its **round quest icon** (as in the objective tracker), to make it your
  waypoint.
- **Shift+click** to link it.
- Entering a zone where you have quests to turn in shows a **small message** (click it to open the
  list; a chat line is optional), and can open the window (off by default). The message lists them
  one per line (click one to open the list), together with your **to-dos** there (Reminders & To-Dos).

<img width="293" height="409" alt="questsDoneList" src=".github/screenshots/questsDoneList.png" />
<img width="301" height="101" alt="questTurninReminderToast" src=".github/screenshots/questTurninReminderToast.png" />

#### Quest Tracker

NraKit's **own tracker**, in place of the game's (which it hides; a setting): your quests, profession
recipes and achievements in one list, like the Goals and Reminders lists.

<img width="274" height="898" alt="questTracker" src=".github/screenshots/questTracker.png" />
<img width="294" height="244" alt="focusedQuestTracker" src=".github/screenshots/focusedQuestTracker.png" />

*Everything showing (left), and focused on Now and your hand-ins, the rest tucked away until you
point at it (right).*

- **Every quest in your log**, not just the tracked ones: no 25-quest limit. Hide one from its menu
  (**Hide from the Tracker**); hidden quests wait in a folded **Hidden** part at the bottom, to **Show
  Again**. Or show only the quests you track (a setting). The header says how many quests are in your
  log, of the most you can have ("30/40", amber when nearly full).

- **Quests in the order of what you're doing**: **Now** (quests you accepted, progressed or fought a
  mob for lately),
  **This Zone** (quests whose objectives are where you are), **Ready to Hand In** (finished quests
  you hand in here), **Done** (finished quests for other zones), **Quests**, each with a small title
  you can click to fold it. Or simply as you tracked them. Stay on top for, where finished quests go
  (by zone, always on top, or where they are) and the This Zone part are settings.
- **Now stays steady**: a quest that progresses goes on top of Now, unless it already progressed in
  the last 2 minutes (**Keep places in Now for**, 0 to 10 minutes): then it keeps its place, so two
  quests done together don't swap at every kill, and it **flashes** gold instead. Nothing moves while
  the mouse is over the list.
- **Add to Now** (right-click a quest): one you're about to do goes on top of Now with a pin, and stays
  until you hand it in or take it out. **Remove from Now** takes any quest out until it progresses again.
- **Timed quests** show their **time left** in place of their progress (orange in the last 5 minutes,
  red in the last one), with their objectives on lines under them. They **stay in Now while their time
  runs**, even untracked (**Timed quests in Now**).
- **Your waypoint in Now**: the quest you make your waypoint (its round icon, in the tracker or on the
  map) shows under Now while it is, even one you don't track or hid. When you change your waypoint it
  goes back where it was, unless you made progress on it (then it stays like any quest you're doing).
- **Your order of sections** (by default Now, Ready to Hand In, This Zone, Done, Quests...): drag them
  into place in the settings (or use their arrows; Reset
  Order puts them back), or right-click a section's title for Move Up / Move Down.
- **Section sizes**: in the settings, a slider per section, **1 to 20 rows or All**, and one choice
  for the section that **fills the rest** of the list. Right-click a section's title (or the cog →
  Section Sizes) for the same as presets (all, 3, 5, 8, 12 rows, fill the rest). Past its rows a
  section scrolls on its own,
  and shows it: "+7 more" in its title, the next row peeking in and fading out at the edge, and a
  scroll marker beside it. By default every section shows all its rows (the list grows with them)
  and Quests fills the rest, so Now and your hand-ins always stay in view. A thin line sets this
  zone's parts apart from the rest.
- **Focus**: any section can be **out of focus** (a checkbox per section, or right-click its title).
  **Tuck Away** (the default): it leaves the list, and a line at the end says what's there; point at
  the header (or that line) a moment and it **slides back in**, going again a moment after the mouse
  leaves the list. The rows you point at never bring it back, so nothing moves while you aim at a
  quest. **Fade in Place**: faded where it is instead (**Faded to**: 0% to 80%; its title a little
  less), back while the mouse is over the list. Quest item buttons go with their row. The cog's
  **Focus** has presets: Everything, Now and This Zone, Now Only (Ready to Hand In stays in focus in
  these), a checkbox per section for your own mix (Now and Professions, say), and the choice of Tuck
  Away or Fade in Place. **In combat: fade all but Now** is a setting
  too (in combat the list doesn't change shape, so that one fades; off by default). By default Now,
  Ready to Hand In and This Zone are in focus, and the rest is tucked away. **Show Everything**: the
  eye on the header (or a key, under Key Bindings > NraKit) shows every section until you click it
  again, without changing your focus settings: for deciding where to go next.
- **Changes slide into place**: a quest moving to another section, or sections coming back, moves
  smoothly instead of jumping.
- **Finished quests say where they're handed in** (an arrow and "Feralas"), in place of their progress;
  Done keeps those for the same zone together, the nearest zone first. A known turn-in place wins
  over the quest log's zone heading.
- **Finished quests in green**, with a tick before the title, wherever they are (a green title
  without a tick is still an easy quest; with Quest Level on, the level keeps its colour). A quest
  that just finished flashes green. A setting, on by default.
- **Readable on any ground**: section titles sit on a soft dark band, and the round icon of a quest
  that isn't finished stays in the background so the "?" of finished ones stands out.
- **Track a quest when you progress it** (off by default): an untracked quest joins the tracker.
- **The quests that matter get two lines**: the full title, then the objectives (with the game's tick
  for done ones). **Objectives**: for Now and This Zone (default), only Now, every quest, or none.
  The others are **one line** each: the title (level-coloured, with its level when Quest Level is on)
  and progress ("3/8"; nothing for a single "talk to" kind of objective), in columns that line up, up to the list's right edge. Point at any quest to see everything, or show
  its objectives from its menu.
- **Number the Route** (on by default): this zone's quests (This Zone, Ready to Hand In and Now) get a
  number in their round icon, in the order to do them: from you to the nearest, then the nearest
  from there. Hand-ins are on the way (a gold number where you hand it in), quests at the same spot
  share a number, and This Zone and Ready to Hand In are sorted by it. The numbers **stay put as you
  move**: they change when your quests do (progress, accepted, finished, handed in, another zone), or
  when you've clearly gone another way for a few seconds (never while the mouse is over the list).
- **Group Quests by zone** (on by default): in Quests, a light subtitle per zone with two or more of
  your quests, saying how many and their levels ("Stranglethorn Vale 5 · 37-42"), the most first, so
  your next trip is at the top. Quests alone in their zone are under Elsewhere, each showing its zone.
  Click a subtitle to fold it.
- **Distances**: for quests in this zone (and Now; the default), every quest, or off ("1.5k" past
  1000 yards).
  Far-off quests keep the room for their title.
- As in the game's tracker: the **round icon** makes it your waypoint, a **click** shows it on the
  map, **Shift-click** links it, **right-click** has waypoint, map, share, untrack and abandon.
- **Quest item buttons** on a quest's line, to use its item.
- **Professions**: tracked recipes with the reagents you're still missing ("1/2 Linen Cloth"), or
  Ready. Click one to open it. **Achievements**: tracked ones with what's left to do.
- The settings of NraKit's other lists: size, background and overall opacity, width, height (it
  scrolls past that) or **grow with its items** (as tall as your quests, up to the screen's edge),
  header on top or bottom, hide the header (and how long it stays after the mouse leaves), lock, hide in
  combat, and a **resize grip** at its corner. **Attach it** (drag it near another list's edge, which lights up, and let go; Shift-drag or the **link** on its header takes it out) to another list (below, above or beside it):
  it follows that one, takes its place while that one is hidden, and they move and fade together.
- **The title comes first**: a quest showing its objectives gets the whole line for its title, and a
  distance only shows when the whole title fits beside it.
- **Now is kept** over a reload or logout (per character).
- **In combat** it doesn't scroll, move or change its rows (its item buttons have to stay put, a rule
  of the game); progress still updates, and it catches up after the fight. Folding a section or zone
  below every quest item still happens at once; one that would move an item button folds when the
  fight ends (its arrow turns now, and one chat line says so).
- Its header: click to fold, Shift-click to hide until your next login (`/nra tracker show` brings
  it back), right-click for its settings. Its **cog** has **quick settings** (what to show, the order,
  objectives, finished quests, section sizes, numbering the route, section titles, distances, the game's tracker, lock, hide
  the header, in combat, your hidden quests); right-click it for all of them, where every one of
  them is too (under the Sections heading).

[Back to the overview](#features-at-a-glance)

### Bags & Items

#### Bag Tithe

A button next to the bag sort button (separate or combined bags) **highlights your least valuable bag
slots** (price × stack size: the vendor's, or with Auctionator the auction house's when that's more,
so valuable trade goods aren't ranked as junk; soulbound items stay at vendor price).

- Ranked from red to yellow, with rank numbers and sell values.
- Everything else is dimmed; the bags work as normal underneath.
- **Alt+click** an item to leave it out of the ranking; the ignore list is editable in the options.
- **A list beside your bags** (on by default) shows the highlighted slots, least valuable first, with
  what each is worth and the total. Hover a row to light its slot; click it to pick the item up (to
  sell at a merchant). Its **trash button** picks the item up to delete: click outside your bags and
  the game's own dialog asks first (addons can't delete items themselves).

<img width="191" height="483" alt="bagTithe" src=".github/screenshots/bagTithe.png" />
<img width="476" height="675" alt="bagTitheExtraUI" src=".github/screenshots/bagTitheExtraUI.png" />

#### Potential Upgrades

Arrows on bag items and quest rewards, plus a tooltip line, for items that **beat what you have
equipped**.

- **Green:** clear upgrade. Usable now and at least as good on every stat that matters for your class,
  plus armor or weapon DPS.
- **Yellow:** likely upgrade, better by a simple per-class stat priority.
- **Grey:** an upgrade once you reach the required level.
- Green "Equip:" bonuses count too: attack power, spell power and healing, mana per 5, and chance to
  hit or crit, each at a rough worth for your class. Other effects (on use, procs, set bonuses) can't
  be judged, so items with them are never called clear.
- It's a clue while leveling, to help you decide, not an exact calculation.

<img width="283" height="254" alt="potentialUpgrade" src=".github/screenshots/potentialUpgrade.png" />

#### Inventory Tracker

Item tooltips list **how many of the item each of your characters has, and where**, e.g.
"Bob 12 (Bags 5, Bank 7)", with a total.

- Bags and equipment are tracked as they change. The bank and mailbox are read while open, so visit
  them once per character.
- Items you mail to your own characters show up in their mail right away.
- **Known recipes:** it remembers which recipes each character knows. A recipe (in your bags, at a
  vendor, or a link in chat) says **"Known by: Angry Nra"**, so your bank alt can see your main
  already has it (an option).
- **Hover your gold** at the bottom of your bags to see the gold of each of your characters, and the
  total (an option).
- `/nra inv` (or a key binding) opens the **inventory browser**:
  - every character in a sidebar with level and gold;
  - their bags, bank, mail and equipped items, as a bag-style grid or a list;
  - search, category filters, how fresh each location is, and the vendor value of what's shown;
  - "All characters" lists who has what. Right-click a character to forget it.

#### Open Clams

A button at the bottom left of your bags (next to your money) **opens the next clam** one per click,
showing its icon and how many are left.

- Works for any "Right Click to Open" container, except locked boxes.
- Bindable under Key Bindings → NraKit.
- Openable items get a green border.

<img width="230" height="315" alt="clamOpening" src=".github/screenshots/clamOpening.png" />

#### Wishlist

A **list of gear you want**, by slot, ticked off when you get it.

- Add items with `/nra wishlist <item> [note]` (shift-click the item in; anything after it becomes its
  note; shift-click several to add them all at once), by **right-clicking an item link in chat** or an item in Item Lookup, or by **dropping an
  item** on the window.
  `/nra wish` is short for it.
- The Wishlist tab lists them in a section per slot, with the **level to wear** each one (grey while
  it's above yours). Filter by **Ready** (you can wear it), **Not yet** or **Got**, or search names
  and notes.
- Click an item to write a **note** on where it comes from (NraKit has no database of sources).
  Right-click for got / not got, a Wowhead link, or remove.
- Items you have (bags, bank or worn) are **ticked off**, with a message when one lands in your bags.
  An option takes them off the list instead.
- A **star** marks wishlist items in your bags, at vendors, in quest rewards, the loot window, loot
  rolls and Item Lookup: gold while you want it, grey once you have it.
- Item tooltips say when an item is on your wishlist, with your note.
- `/nra preview wishlist` shows the message.

<img width="782" height="551" alt="wishlistUI" src=".github/screenshots/wishlistUI.png" />
<img width="163" height="93" alt="wishlistFromItemLink" src=".github/screenshots/wishlistFromItemLink.png" />
<img width="302" height="248" alt="wishlistFromLookupAndStarOnWishedItem" src=".github/screenshots/wishlistFromLookupAndStarOnWishedItem.png" />

[Back to the overview](#features-at-a-glance)

### Professions

#### Known Recipes

Recipes you **already know get a green check** at vendors (with a greyed-out icon) and in your bags,
so you don't have to mouse over each one.

- Works for anything the game calls "Already known".
- Optionally marks recipes for your professions you can learn now (green +) or once your skill is high
  enough (yellow +).
- Can make Bag Tithe rank known recipes as junk.

#### Sous Chef

In the cooking window, recipes where you have the **main ingredient** (the meat, fish...) but are
missing **vendor-bought extras** (spices, water, flour...) get an icon of what to buy, and the row
tooltip says how much.

- **Ingredient List**, a button at the top of the cooking window, opens a panel beside it: what to buy
  for every recipe the window lists (your filters apply, like skill-ups only), with how many you
  have, then those recipes. **Untick a recipe** (or **Alt+click** its row in the cooking window) to
  leave it out, e.g. one needing something you can't buy here; its row shows it's left out.
  Recipes that share a meat don't both count it. **Print to Chat** gives one line per ingredient:
  "2x Skin of Dwarven Stout".
- **Shopping:** close the cooking window and the panel stays as a shopping list: what you buy ticks
  off, and when it's all bought it says so and closes.
- Item tooltips on a main ingredient list what it cooks into and what's missing.
- Vendor items are recognised from a built-in list plus what you see at merchants.
- Open cooking once per character so it knows your recipes.
- Optionally for all professions.

<img width="600" height="499" alt="sousChef" src=".github/screenshots/sousChef.png" />

#### Double-Click Fishing

With a fishing pole in your main hand, **double right-click the world to cast Fishing** (your highest
rank).

- Right-clicking NPCs and players, and holding right-click to turn the camera, work as normal.
- The double-click time is adjustable.

[Back to the overview](#features-at-a-glance)

### Auction House

#### Sell List

**What in your bags is worth selling**, the most valuable first, so you don't have to hover every
item. A tab in the NraKit window (`/nra sell`).

- **Vendor and auction house prices side by side** (auction prices from Auctionator), for each item
  and the whole stack. The better of the two is bright. Short tags under the name (In Mail, 6 Days Old, Disenchant) are spelled out when you hover the item.
- A **Gain** column: how much more the auction house pays than a vendor. The auction house group is
  ranked by it, so 20s that a vendor pays 1c for comes before 40s that a vendor pays 39s for.
- An auction price **more than 3 days old** is marked, so you don't undercut yourself on old data.
- It **opens by itself** beside the auction house when you open it. Pick where in the **Automatically
  Open At** menu at the top of the list (or its settings): the auction house (on by default),
  merchants, the bank and the mailbox. **Per character**: your bank alt can open it at the bank,
  your main not. A **button on the auction house** opens it too. NraKit's
  window sits **right beside it**, whichever tab you go
  to, until the auction house closes. There, **Alt+click** an item to put it in **Auctionator's
  Selling tab** (Auctionator's own shortcut), or click it to pick it up and drop it in the sell
  slot. Also a **What can I sell?** button in the Inventory tab (on your own character).
- After a fresh scan it says **"Prices have changed"** by the **refresh** button, rather than
  reshuffling the list under your mouse.
- Split by where each item sells best: **To Sell: Auction House** and **To Sell: Vendor**
  (soulbound items too). At the auction house the vendor group starts folded. Right-click an item
  for **Keep, don't list** on potions, food and reagents you use.
- Optionally it also **opens at merchants**, docked beside them with the vendor group first: click an
  item, then the merchant's window, to sell it.
- **Bank** and **Mail** switches at the top list what's in your bank and mailbox too (as Inventory
  Tracker last saw them), mixed in by value but **marked**: a bank or mailbox badge on the icon, a
  row tint of their own (warm for the bank, blue for mail), and a note on what to do. The footer
  counts them apart: "+120g in bank & mail". Cash-on-delivery mail isn't listed: it isn't yours yet.
- A **Bags** switch next to them. At the bank or mailbox the list shows **just what's there** (you're
  there to take things out): clicking Bags, Bank or Mail there changes it for that visit only, and
  your own settings come back when you leave.
- **At the bank or mailbox** a **NraKit Sell List** button by the window's close button opens the
  list beside it, with that place always listed. **Click one to take it** into your bags. With more than one stack it asks
  how many (starting at what fits in your bags; **Take All**), Shift-click takes all that fits.
  From the bank it can take part of a stack; a mail's attachments come one at a time.
- Items you're still farming for a **Farm Goal** stay in their own folded group until the goal is done.
- Leaves out items worth less than a **minimum** (5 silver) and sorts by **any column**. The footer
  says what it's all worth.
- Without Auctionator it still works, on vendor prices.

<img width="1558" height="592" alt="sellListAH" src=".github/screenshots/sellListAH.png" />

#### Auctionator Prices

Needs **[Auctionator](https://www.curseforge.com/wow/addons/auctionator)**. What things cost at
the auction house, from Auctionator's last scan.

- **Waylaid Crates:** a crate's tooltip shows **what each bundle it takes costs**, with the
  **cheapest in green**. An Auctionator shopping list, **"Waylaid Crates"**, holds every bundle of
  the crates in your bags, in the amounts they need (two crates, twice the amount). It's rewritten
  when your crates change, but not while the auction house is open. `/nra crates check` compares
  NraKit's crate list with the game's own tooltips (after a patch, say).
- **Recipes:** a recipe's tooltip (click a recipe link in chat) shows **what one craft costs**:
  each reagent and the total.
- **How many you have** of each reagent, on recipes and crates: on all your characters (with
  Inventory Tracker; else your bags and bank), **green** when your bags hold enough, **yellow** when
  you have enough elsewhere (bank, other characters), grey if not. When they aren't all in your
  bags, a line under it says **where**: "You 3 (Bags 2, Bank 1), Bankalt 12". A recipe also says
  what's left **to buy**.
- **Shopping lists:** right-click a recipe link in chat or a recipe in your profession window (or
  use the **Shopping List** button by its reagents) for:
  - **Create shopping list for this recipe**: an Auctionator list named after the recipe, with one
    craft's reagents.
  - **Add to NraKit Shopping List**: adds one craft's reagents to your big list.
- **The NraKit Shopping List** (`/nra shop`, a tab in the NraKit window): everything you're
  crafting, with what it's for, the **amount** (type it, or - and +), the price of one and of them
  all, and **how many you have** on all your characters (hover for who; needs Inventory Tracker,
  else your bags and bank). Remove items, or **Clear list** (it asks first). Auctionator gets a
  copy, **"NraKit Shopping List"**, kept up to date while you're away from the auction house; at
  it, **Search at AH** searches for everything.
- **Vendor items** (thread, dye, vials...) show the **vendor's price**, tagged "vendor": NraKit
  remembers what merchants you visit sell (Auctionator's vendor prices fill the gaps). They're left
  out of Auctionator lists (an option).
- **Inventory value:** the Inventory tab shows what each character's bags, bank and mail are worth
  at the auction house, and everyone's in all.
- Optionally shows the price per item too.

<img width="779" height="546" alt="auctionatorNraKitShoppingList" src=".github/screenshots/auctionatorNraKitShoppingList.png" />
<img width="328" height="354" alt="auctionatorRecipeCost" src=".github/screenshots/auctionatorRecipeCost.png" />
<img width="327" height="189" alt="auctionatorWaylaid" src=".github/screenshots/auctionatorWaylaid.png" />
<img width="217" height="233" alt="sellValuePerCharacterInventory" src=".github/screenshots/sellValuePerCharacterInventory.png" />

[Back to the overview](#features-at-a-glance)

### Mail

Helpers for the mailbox. Each one is an option, and all are on once you turn Mail on.

- **Open selected mail:** a checkbox on each mail in your inbox. Tick some and the Open All button
  turns into "Open Selected (N)" and only opens those. **Shift-click** a checkbox to tick every mail
  from the one you clicked before. The selection is cleared when you close the mailbox.
- **Open All menu:** an arrow next to Open All with more ways to open, each showing how many mails and
  how much gold first:
  - **Collect auction gold** (sales and outbid refunds);
  - **Collect auction purchases**;
  - **Collect expired auctions** (unsold and cancelled);
  - **Take money only** (the gold from every mail, items left in).

  Gold works with full bags; C.O.D. and GM mail are never touched.
- **Fill in mail subject:** the subject of a mail you're sending is written from what you attach, like
  "Linen Cloth (40)", "Linen Cloth (40), Wool Cloth (20)", "25g", "Linen Cloth (20) + 5g" or
  "Linen Cloth (20) (C.O.D. 5g)". A subject you typed yourself is never replaced.
- **Remember mail recipient:** the To box keeps the name after you send a mail, so you can send several
  to the same player (like your bank alt) without typing it again. The name is selected, so typing
  replaces it. Optionally the last player you mailed is filled in when you open Send Mail.
- **Alt+click to attach all:** with Send Mail open, Alt+click an item in your bags to attach every stack
  of it you have (all your Silk Cloth, all 4 Small Red Pouches), as many as fit in the mail.

<img width="486" height="545" alt="mailInboxFeatures" src=".github/screenshots/mailInboxFeatures.png" />

[Back to the overview](#features-at-a-glance)

### Trackers & Reminders

#### Unspent Talent Points

A reminder in the middle of the screen while you have **talent points to spend**.

- Hidden while dead, while the talents window is open and, optionally, in combat. Open windows
  cover it.
- Size and position are adjustable.

<img width="307" height="82" alt="unspentTalentPoints" src=".github/screenshots/unspentTalentPoints.png" />

#### Unlearned Abilities

After a respec, abilities you don't know anymore stay on your bars, only greyed out like anything
you can't use right now. This makes them stand out.

- A **red cross** in the corner of their button, and a tooltip line saying it's not learned.
- When your spells change, a message lists the abilities on your bars you lost (after you close the
  talents window). **Click it to take them off**: it asks first, naming them, and waits for combat to
  end if you're fighting.
- It also lists new abilities that aren't on your bars yet.
- `/nra unlearned` lists them, `/nra unlearned remove` takes them off.

#### Reminders & To-Dos

Notes to yourself that come back when they're due. `/nra remind Go to Darkshore and hand in quests`
pops up the next time you log in; `/nra todo respec` just goes on your **to-do list** on screen.

- **Later instead:** put a trigger in front (the same for to-dos).
  - A time: `/nra remind 30m check the auction house` (s, m, h, d: `2d`, `1h30m`).
  - A zone or subzone: `/nra remind in Darkshore: turtle quest` (straight away if you're there).
  - A level: `/nra remind at 30: train`.
  - **Another character's next login:** `/nra remind @Bankalt: mail the bags`. This also goes with the
    others (`@Bankalt at 20: ...`).
- Shift-clicked items and quests work in the text.
- **Reminders** show on a **card that stays until you close it**, led by **why** each came due ("You
  entered Darkshore", "Time's up", "From Bankalt"). One reminder gets **Done** and **Later**; at login the
  card also lists the reminders still open from before, under a line. They wait for combat to end, and
  play a sound (pick it in the settings).
- **To-dos** skip the card and the sound: they go straight on the list when they come due.
- **Zone to-dos** are on the list while you're there. Leave and a little countdown starts (10 s, a
  setting); then they go back to waiting, and come back in their place when you return. The header
  says how many are elsewhere. Right-click one to keep it on the list anyway.
- Arriving in a zone with reminders or to-dos says so in a small message (no sound), shared with
  Quests to Turn In: how many, the zone, then a section for each (**QUESTS**, **REMINDERS & TO-DO**)
  listing them. Click a line to open what it's about.
- **The list on screen** ("Reminders & To-Do") holds both until you tick them (reminders after their
  card, an option), in two parts: **REMINDERS** first, then **TO DO**.
  - A coloured tag says where, when or who from (`Ironforge:`, `21:30:`, `Bankalt:`). Zone tags turn
    **green** while you're there.
  - **In your order:** drag a row, or use the arrows on the row under the mouse (shift-click: to the
    top or bottom).
  - Ticked ones fade out after a moment (untick in time to keep one).
  - Reminders and to-dos each under their own title, with how many: **click a title** to fold that part.
    Their dark band shows only while the mouse is on the list (**Section title background**: how much at rest).
  - A **cog** on its header: tags, the tab, hide until next login and quick settings (lock, header,
    combat, grow, attach); right-click it for all of them.
  - Its header: **click** to fold it, **shift-click** to hide it until your next login, **right-click**
    for the Reminders & To-Do tab, **shift-right-click** for the settings. `/nra todo show`, a key (Key
    Bindings > NraKit) or **Show list** in the tab brings it back.
  - Settings for it: size, background opacity (down to just the text; for the header and the items
    together or apart; and a stronger one while the mouse is over it), overall opacity (text too), width and height (with more items than fit, it scrolls), which way it
    grows (down, or up with the header at the bottom), hide the header (it shows while the mouse is
    over the list, and stays as long as you set after it leaves), tags on or off, lock in place, **in combat** as usual, faded (back on hover) or hidden (attached lists stay put). A **resize grip** at its corner (gone
    while it's locked), and **Grow with its items**: as tall as its items, up to the screen's edge.
  - **Attach it** (drag it near another list's edge, which lights up, and let go; Shift-drag or the **link** on its header takes it out) to the Quest Tracker or the Farm Goals tracker (below, above or beside it): it follows
    that one, takes its place while that one is hidden, and they move and fade together. Resizing it
    snaps to the other's width when it's close.
- Right-click an item to make a to-do a reminder (or the other way), move it, be reminded again in 15
  minutes, an hour or next login, edit or delete it.
- The **Reminders & To-Do tab** (`/nra remind`) lists them: reminders and to-dos due now, waiting (and
  when they'll come, and whether they pop up), the ones you left your other characters, and done.
  Click one to edit its text; the **gear** on the row (or right-click, **Edit...**) opens it in the form to
  change everything else. **Show list** and **Settings** are at the bottom.
- Write new ones in the tab's box in the same words as `/nra remind`, with the **Reminder | To-do**
  switch next to it, or click **Add** with the box empty for a **form**: reminder or to-do, the text,
  when (next login or now, after a time, a zone you pick from a list or type, a level), and which of
  your characters it's for.
- `/nra preview reminder` shows the card for one reminder, `/nra preview reminders` the one at login.

<img width="774" height="549" alt="remindersUI" src=".github/screenshots/remindersUI.png" />
<img width="319" height="291" alt="remindersTracker" src=".github/screenshots/remindersTracker.png" />
<img width="441" height="209" alt="remindersLoginSummary" src=".github/screenshots/remindersLoginSummary.png" />
<img width="682" height="204" alt="remindHelpText" src=".github/screenshots/remindHelpText.png" />

#### Campfire Timer

A progress bar in the middle of the screen while you **rest at a Welcoming Campfire**, with the time
left. It turns green (with a sound) when Camp Benefits is ready.

- **Sleeping bags too:** it counts your Well-Rested stacks up to 3, with the time left once it has
  seen how long a stack takes.
- Width and position are adjustable.
- `/nra campfire` shows a 10-second preview, `/nra preview sleepingbag` the sleeping bag.

<img width="261" height="57" alt="welcomingCampfire" src=".github/screenshots/welcomingCampfire.png" />

#### Farm Goals

Set goals and track them in a small movable window: progress bar, amount gained, **rate per hour** and
**time left**. Item goals also show what they're **worth** and your **gold per hour** ("18/h · 38g/h"),
at the auction house with Auctionator, else at a vendor.

**Goals you can set:** "loot 4000 Silk Cloth", "reach level 40", "gain 50,000 XP", "have 300 gold",
"reach Revered with Timbermaw Hold", "Swords to 300 (or to its cap)", or a currency amount (reach a
level or gain an amount).

**Progress and finishing**

- The bars are marked at 25/50/75%, optionally with a chime and a small message there.
- A fanfare and a big message in the middle of the screen when a goal is done (shown again after the
  fight if it happened in combat). The finished goal glows in the tracker until you hover it.
- A finished goal shows its **target, reached** ("90g / 90g"); hover it for when, what you had then
  and what you have now.
- Click a finished goal to clear it to the history (Restore brings it back), or right-click it to
  **go again** (another run of the same amount) or set a new target.
- Item goals count **what you loot**, so banking, mailing or selling never changes them. They can start
  from what you already have in your bags, bank, mail or on other characters.
- Gold goals **count the characters you pick, together** (saving for a mount on your main and your bank
  alt): a tick per character in the goal's form, with their gold and how fresh it is, and the total
  right under it. Yours counts as it changes, the others' as of their last login; moving gold between
  them changes nothing. The goal shows "+1" for each other character, and hovering it lists everyone's
  gold (an old number says to log in on that character). Needs Inventory Tracker for other characters.

**The tracker**

- Three views, picked from the **cog** on its header (with the goals window and quick settings: lock, header, combat, grow, attach; right-click it for all of them):
  - **Full**;
  - **Compact**: one line per goal;
  - **Icons**: a tile per goal with a bar and the amount. The box is just the tiles, growing sideways
    up to 3 per row, with the buttons appearing above it on hover.
- Set up like the Reminders & To-Dos list, with the same settings: size, background opacity (header
  and items together or apart, and on hover), overall opacity, height (it scrolls past that), which
  way it grows (down, or up with the header at the bottom, in every view), hide the header (it shows
  while the mouse is near, and stays as long as you set after), lock in place, **in combat** as usual, faded (back on hover) or hidden (attached lists stay put). A **resize grip** at
  its corner (the width of the view you're in; gone while it's locked), and **Grow with its items**.
  **Attach it** (drag it near another list's edge, which lights up, and let go; Shift-drag or the **link** on its header takes it out) to another list (below, above or beside it): it follows that one, takes its place
  while that one is hidden, and they move and fade together.
- Right-click a goal to pause, edit, **shelve** (hide it from the tracker, paused, until you bring it
  back from the goals window), reset or remove it.
- **Edit** fixes a goal's target, item, starting count or sounds without starting over.
- Each goal can have its own milestone and finish sounds.
- Icons follow what a goal tracks (an axe for Axes, a pick for Mining, coins for gold, the level's
  badge). Or pick your own like a macro icon: click the icon in the goal form and choose one, or drop
  an item or spell on it to use its icon.

**Commands**

- `/nra goal` opens the goals window (new goal, active and shelved goals, history).
- Add goals from chat: `/nra goal 4000 [item]`, `/nra goal level 40`, `/nra goal gold 1g 50s`,
  `/nra goal rep revered timbermaw`, `/nra goal skill swords`, `/nra goal currency 2000 honor`, ...
  (`/nra goal help` lists them all).

<img width="801" height="571" alt="newGoal" src=".github/screenshots/newGoal.png" />
<img width="795" height="554" alt="activeGoals" src=".github/screenshots/activeGoals.png" />
<img width="211" height="63" alt="goalTrackerCompact" src=".github/screenshots/goalTrackerCompact.png" />
<img width="54" height="67" alt="goalTrackerIconOnly" src=".github/screenshots/goalTrackerIconOnly.png" />
<img width="270" height="151" alt="goalCompletionToast" src=".github/screenshots/goalCompletionToast.png" />

#### Unit Scanner

Alerts you when a **mob or player from your list** shows up.

- **How it alerts:** sound, on-screen text, chat line and taskbar flash.
- **Where it looks:** nameplate range, mouseover, your target, focus or a group member's target,
  minimap markers (rares), and NPCs that yell, say or emote. Optionally raises the nameplate range
  while scanning.
- **Found units** get a raid marker (Moon by default) and a button with the marker and their name:
  click it (or its keybind) to target them, right-click to dismiss, Shift-drag to move.
- **Your list:** target a unit and type `/nra scan` to add or remove it, or use
  `/nra scan <name or NPC ID>`, `/nra scan list`, `/nra scan remove <# or name>` and `/nra scan clear`.
- Addons can only see units the game already shows you, so enemy nameplates should be on. With
  Engaged-Only Nameplates, the scanner keeps them on while the list isn't empty.
- With Player Notes, it also alerts for players labelled Kill on sight (optional, on by default).

[Back to the overview](#features-at-a-glance)

#### Notifications

Alerts you when **something happens** that you asked about: an NPC speaks, your bags are nearly full,
your health and mana are back, Well Fed runs out, you land, something attacks you while you're AFK.

- **Triggers:**
  - **Chat Message:** who it's from (an NPC or a player), what it contains, both, or neither ("any
    whisper"), in the chat you pick: NPCs, whispers, say, yell and emotes, party and raid, guild, channels
    (Trade, LookingForGroup...) and the game's own System lines. Ready-made: Auction Sold, Outbid,
    Friend Online.
  - **Value:** a number about you is **at least** or **at most** an amount: health %, mana or power %,
    free bag slots, lowest durability %, gold, a count of an item, level, XP %, rested XP %, a
    reputation's standing (suggested as you type), a profession's skill. Up to three lines that must all be true: health at
    least 100% **and** mana at least 100% is "rested up".
  - **Buff or Debuff:** one on you (by name), or your weapon's enchant (a fishing lure), is **gained**,
    **gone** or **running out** (under 30 seconds to 5 minutes left; the card counts down). Works in
    combat too: the buff is followed from before the fight, so it isn't "gone" just because the game
    hides it then. The name **suggests as you type**: what's on you, what you've had before, then
    every spell.
  - **Event:** you **landed** (a flight path ended), **entered combat**, **died**, **looted** an item (by
    name, or a quality and up), a **quest objective** is done, a **quest is ready** to turn in, you
    **entered a zone**, or a spell or item's **cooldown is ready** (Hearthstone, a profession's).
- **Only when** you want: while AFK (or not), in or out of combat, resting, in a group or solo,
  mounted, on a flight path. Also **only in a zone** (or subzone) and **only on one character**.
- **How it fires:** **once** (it then moves to **Done** with when and what fired it; **Re-arm** it to
  wait again), or **every time** with a wait you pick (10 seconds to an hour). Something that's true
  (a value, a buff) fires when it **becomes** true, again only once it's been false, and optionally
  only after it has stayed true **for at least** a few seconds. What's already true when you log in
  or save it doesn't fire.
- **The alert:** a **card** at the top of the screen (move it with Move Alerts): an NPC's face,
  talking, a player's class icon or what it's about (the buff, the item), the title, where it's from,
  what was said or happened, **meters** for values, and your **note** ("follow him to the farm").
  Right-click it or click its X to dismiss it. It shows for 8 seconds (an option), or a time the
  notification picks. Also **its own sound** (or the default one), a chat line and a taskbar
  flash, each optional.
- `/nra notify` opens the list. Quick adds: target an NPC and type `/nra notify from` (or
  `/nra notify from <name>`), or `/nra notify text <words>`; also `/nra notify list` and
  `/nra notify remove <#>`.
- Names and text match in any case and spacing. An NPC's say only reaches players close to it; a
  yell reaches the whole zone. Some things are hidden from addons in combat or in instances (chat
  there, health and buffs in combat): those wait until they can be read.

[Back to the overview](#features-at-a-glance)

### Social

#### Player Notes

Give players a **label** (Kill on sight, Avoid, Neutral or Liked), **tags** of your own and a **dated
log of notes** (each saves the date, zone and your character).

<img width="796" height="561" alt="playerNoteInterface" src=".github/screenshots/playerNoteInterface.png" />

- **Tags** group players your way: Ninjalooter, Good tank, Guildie. A player can have any number.
  - The notebook's list has a section per tag, then the players without tags. Filter chips under the
    search (KoS, Avoid, Neutral, Liked) narrow it to those labels. Click a section to
    fold it, shift-click to fold all the others, or use Fold all.
  - On a player's page, **+ Tag** lists your tags to tick, or makes a new one. From chat, use `#`.
  - The Tags page adds tags, renames them (renaming into an existing tag merges them) and deletes them.
- Their label, tags and latest note show in their tooltip.
- **Right-click a player** (portrait, party frame, chat name, guild and friends lists) → **Player note**
  to label them in one click, or to open their notes.
- **Warnings** (chat, on screen, sound) when a player labelled Avoid or Kill on sight joins your group,
  invites, whispers or trades you.
- **Rate** the players you like, 1 to 5 stars in halves: the stars next to Liked on their page, or
  right-click → Player note → **Like and rate**, which then opens their notes to add a note or tags
  (an option). The stars show in their tooltip and your notes.
- What the label does:
  - Kill on sight: warnings and Unit Scanner alerts;
  - Avoid: warnings;
  - Neutral or Liked: tooltip only.
- `/nra note` opens the notebook, or your target's notes. In the notebook, **+ Add player** adds anyone
  by first name and surname, and you can search by name, label, tag or note text.
- From chat:
  - `/nra note Bob Stone kos #ninjalooter stole my node`;
  - with a player targeted, just `/nra note ninja'd the loot` (or `/nra note avoid ninja'd the loot`
    to label them too);
  - `/nra note !remove` takes your target out of your notes (`!undo` brings them back).
- **Share a note in chat:** shift-click a player in your notebook (or **Link in chat** on their page) to
  put `[NraKit note: Name]` in your chat box.
  - Others with NraKit see it as a link. Clicking it shows the player's label, tags and notes, with
    **Add** and **Cancel**.
  - Added notes keep who wrote them. Notes you already have are skipped, their tags can be left out,
    and your own label (and rating) stays unless you pick theirs.
  - Only players you've linked can be fetched, and only while you're online.

<img width="746" height="725" alt="playerNoteQuickRate" src=".github/screenshots/playerNoteQuickRate.png" />

<img width="447" height="27" alt="playerNoteWarning" src=".github/screenshots/playerNoteWarning.png" />

#### Inspect Anything

One key (Key Bindings → NraKit) **inspects your target** (or what's under the mouse when you have
none), in a window like the inspect window (same frame and place). It **stays open until you close
it**, even when they run off or you change target.

- **Players:** their gear around the model (tooltips, Shift-click to link), spec and item level.
  - Inspected in combat, the gear fills in after combat.
  - "Blizzard's inspect" opens the game's window (talents, PvP, guild) while they're near.
  - "Dressing room" tries their outfit on.
- **NPCs:** the 3D model (drag to turn, right-drag to move, wheel to zoom), level, type, health and
  attack speed (the game hides most NPC stats from addons).
  - "Abilities on Wowhead" gives the NPC's Wowhead link.
- Optionally adds "View 3D model" to the right-click menu of NPCs and enemy players.

<img width="343" height="430" alt="inspectAnything" src=".github/screenshots/inspectAnything.png" />

#### Leave Group with /leave

Type `/leave` (with nothing after it) or `/leavegroup` to leave your party, raid or instance group.
`/leave <channel>` still leaves a chat channel.

[Back to the overview](#features-at-a-glance)

### Tools

#### Lookup

**Look up every item, spell and profession recipe in the game by name**, in the **Lookup** tab, with
**[ Items ][ Spells ][ Recipes ]** at its top. `/nra item nightbl`, `/nra spell charge` and
`/nra recipe bracers` open it in that mode (`/nra lookup` where you left it).

- **Spells:** every spell by name or **ID** (a number lists that spell first), yours first and marked **Known**, with its rank and its **class** in its
  colour, so your Charge stands apart from mobs' Charges. Buttons under the search box pick **Mine**,
  a **class** or **Other**. Classes are learned from your characters' spellbooks as you log in on
  them. Hover for its tooltip, **Shift+click** to link it in chat.
- **Recipes:** every profession recipe with its profession, what it makes and its reagents. Buttons
  under the search box pick a **profession** (yours first). With
  prices (Auctionator, else vendors): what one craft **costs**, what it **sells for** and the
  **profit**; sort by **Profit** to see what's worth crafting. Hover for the recipe's tooltip with
  what you have and where; right-click for the shopping-list menu. Found once per game version.

**Items:** `/nra item nightbl` lists the matching items (icon, type, required level, how many your
characters have, item ID). A number finds items by **ID** (`/nra item 2589`), that one first.

- Hover for the tooltip, **Shift+click** to link, **Ctrl+click** to preview, **right-click** to add it
  to your Wishlist (while that's on).
- The game can't search items by name, so the names are learned in the background: a few dozen a
  second, paused in combat, a few minutes once per game version.
- A progress bar in the Items mode has Pause / Resume, and Check again once it's done.
- Undiscovered items are also checked for again daily.

<img width="1301" height="759" alt="itemLookup" src=".github/screenshots/itemLookup.png" />
<img width="791" height="554" alt="itemLookup2" src=".github/screenshots/itemLookup2.png" />

#### Copy Wowhead Link

Hover an item, spell, NPC, quest, achievement or currency and press **Ctrl+C**. A box opens in the
middle of the screen with its wowhead.com/forever link selected; copy it with Ctrl+C (Cmd+C on a Mac)
and the box closes.

- Addons can't reach the clipboard directly, hence the box.
- Works in bags, chat links, the quest log, achievements and the objective tracker, and in NraKit's own
  lists: the Quest Tracker, Farm Goals (items, currencies, reputations, professions), the Wishlist, Sell
  List, Inventory, Lookup, Sous Chef's recipes and the Unit Scanner's button.
- With **Questie**: over its icons on the world map and minimap, the quest (a quest giver, a turn-in,
  an objective), or the NPC or object for a note of Questie's own.
- Ctrl+C is bound on first use if it's free; change it under Key Bindings → NraKit.

<img width="483" height="133" alt="wowheadlink" src=".github/screenshots/wowheadlink.png" />

#### Shortcuts

Short commands for NraKit's everyday ones, each the same as its `/nra` command: **`/remind`, `/todo`, `/item`, `/spell`, `/recipe`,
`/dps`, `/shop`, `/bank`, `/goal`, `/note`, `/wish`, `/scan` and `/done`**.

- NraKit **only takes ones nobody else uses**: a command another addon, the game or an emote already has is left
  alone, and an addon that takes one later gets it. `/nra` always works.
- `/nra shortcuts` lists them, and which are in use elsewhere (and by what).
- Each can be turned off, and one whose feature is off isn't taken.

#### NraKit Button

NraKit's icon on screen, wherever you drag it, looking like a minimap button.

- A **badge counts what you may have missed**: reminders you haven't ticked off (not to-dos) and, if
  you want, what's new. The tooltip
  says what.
- **Pick what clicking and shift-clicking it do:** what's waiting (else the NraKit window), the NraKit
  window, a tab, your reminders, quests to turn in, What's New, the menu, or nothing.
- **Right-click** for NraKit's menu, the same as the addon button's (windows, Show due reminders,
  What's New, Settings), with a lock.
- Lock it, size it, or hide it in combat.

[Back to the overview](#features-at-a-glance)

## Development

Requires [just](https://github.com/casey/just), [cocogitto](https://github.com/cocogitto/cocogitto) and
Lua (`luac` for the syntax check; LuaJIT for the tests, since it runs Lua 5.1 like the game).
Commits follow [Conventional Commits](https://www.conventionalcommits.org/).

To run it from the repo, clone or symlink it into `World of Warcraft/_<flavor>_/Interface/AddOns/NraKit`
(the folder must be named `NraKit`).

- `just check` syntax-checks the Lua files.
- `just test` runs the tests: the addon is loaded into a stand-in WoW client (`tests/wow.lua`) and its
  windows are clicked through (`tests/*_test.lua`). They also run on every push (GitHub Actions).
- `Changelog.lua` is the player-facing changelog (in game under What's New, and the release notes): add
  a line under `Unreleased` with every change players will notice.
- `just next` shows the next version, the commits going into it and whether the changelog has them.
- `just release` turns `Unreleased` into the next version, writes `CHANGELOG.md`, tags and pushes; CI
  packages it and uploads to CurseForge and GitHub.
- `just release-pre alpha.1` does the same as an alpha/beta pre-release.

## License

[MIT](LICENSE)
