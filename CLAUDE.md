# NraKit

A World of Warcraft **Forever** addon: a collection of small, independent QoL features.

## Working conventions

- Conventional commits (`feat:`, `fix:`, ...). **Never** add a `Co-Authored-By` or any other attribution trailer.
- Work directly in this `main/` worktree, commit, and push to `origin/main`.
- **Every feature is off by default** (module `default = false`). Sub-options inside a feature may default on.
- **Beta:** a bigger new feature can come out as `stage = "beta"` on its module (plus `debugName`): a BETA badge on its
  card, in its window (`UI.CreateBetaBadge`) and on What's New, "(Beta)" on Blizzard's page, one chat line the first time
  it's turned on. Its "new" changelog entry gets `beta = true` (release notes say "(beta)"), and README/CurseForge's
  overview put ` *(beta)*` after its name (tests check all of this). Graduating (removing `stage`, a What's New line,
  the marks off) is the user's call, never done on your own.
- **Changelog:** every `feat:`/`fix:` commit that changes something players can see adds a line to the `Unreleased`
  block at the top of `Changelog.lua`, in the same commit (add the block if it's missing). Write it for players
  ("Player Notes: ..."), not as the commit message; kinds are `new`, `improved`, `fixed`. A new feature's entry is
  `{ "new", "...", module = "<module key>" }` (the window shows its on/off switch there; a test fails if a module
  has none). Only ever add entries, never remove or reorder them (the game counts them to know what's new to someone).
  Tests, refactors and docs need no entry. Write entries to be scanned, not read: a new feature gets
  `title`, a one-sentence summary, up to 5 one-line `points` and a `tip` for "do this first"; small changes are one
  line with a `title`. `**words**` stand out; no bracket-and-semicolon chains (format at the top of Changelog.lua). `just release` turns `Unreleased` into the version and writes `CHANGELOG.md`
  (the CurseForge/GitHub release notes); `just changelog-check` (run by release) fails on feat/fix commits with an
  empty `Unreleased`.
- **Capitalisation:** Title Case for names and labels: feature (module) names, sections and subsections, window and
  tab titles, headings, column titles, buttons, option `header`s ("Sell List", "To Sell: Auction House", "What Can I
  Sell?"; small words like a/the/and/to/of/with stay lower case inside). Sentence case for anything read as a
  sentence: descriptions, tooltips, notes, option names that are phrases ("Open the list at the auction house"),
  messages and What's New text.
- Each feature should be toggleable on the NraKit overview page; anything tunable goes in settings, not code constants.
- Run `just test` before committing (it also syntax-checks). It uses LuaJIT (Lua 5.1, like the game). `tests/run.lua` loads the whole addon in TOC order into a
  stand-in client (`tests/wow.lua`), logs in and runs a `tests/*_test.lua` file; each file is a fresh process. Tests
  click through windows (`wow.click("Create goal")`, `wow.type`, `wow.tick`, `wow.fire(event, ...)`) and assert on
  saved data. Add tests for new logic and windows, and a regression test for each bug found. The stand-in only
  catches Lua errors and logic; looks and real API behaviour still need the user in game (they paste
  errors/screenshots). Unknown WoW functions do nothing there: give the stand-in real data where a test depends on it. That
  also hides a local used above its `local` line (a nil global in game); `tests/locals_before_use_test.lua` catches those.
  Ask them to run `/console scriptErrors 1` when testing. Chat `/run` lines are cut off at 255 characters, so split long diagnostics.

## Target client

- WoW Forever is built on the **Retail (mainline) UI**, not Classic. TOC `## Interface: 16001`
  (build range 16000–19999). Using the Retail number from `version.txt` (120105) shows "incompatible".
- References live outside the repo, in `../tmp/`:
  - `../tmp/wow-ui-source/` – Blizzard UI source, on the **`forever` branch** (Forever's own UI, incl. Forever-only
    systems like `Blizzard_LegacySystem`). Read it before guessing at Forever APIs. `Interface/AddOns/Blizzard_APIDocumentationGenerated/` documents
    APIs, including secret-value rules (`SecretPredicatesDocumentation.lua`).
  - `../tmp/Chattynator/` – a known-working Forever addon (see `Core/Constants.lua` for flavor detection).
  - `../tmp/screenshots/` – in-game screenshots the user provides.

## Layout

- `NraKit.toc` – load order; new modules must be added here.
- `Core.lua` – namespace, module registry, SavedVariables (`NraKitDB`), `/nrakit` and `/nra`. The module table format is documented at the top.
- `Settings.lua` – Blizzard Settings API page (Options > AddOns > NraKit): section headers with an on/off switch per
  module. Modules with `options` get a subpage named after the module; options support `type = "number"` sliders
  (`min/max/step/format`), `header = "..."` subsections, `parent = <option key>` nesting (greyed out unless the
  parent is on) and `requires = <module key>` (greyed out while that other module is off) and `disabledBy = <option key>` (greyed out while
  that other option is on, e.g. a shared setting replaced by separate ones). `ns.sectionOrder` lists the sidebar groups; put new modules in one of them. A module's `subsection` (e.g. "Warrior" in "Classes") gets its own indented sidebar entry in the NraKit window showing just its features; class QoL goes in Classes, one module per class. Change values with
  `ns:SetSetting(key, value)` (both UIs and the module callbacks stay in step).
- `Sounds.lua` – sound choices (`ns.sounds`): values are `"kit:NAME"`, `"lsm:Name"`, `"none"` (or `"default"` per goal).
  Options with `type = "sound"` get a dropdown + Play in both UIs; play them with `ns.sounds.PlayOption(key, default)`.
  `UI.CreateSoundSelect` is the widget; "More sounds..." searches all of SOUNDKIT and LibSharedMedia.
- `UI.lua` – shared look for NraKit's windows (`ns.UI`: window with title bar and sidebar, nav buttons, flat
  tabs/chips, search box, scroll area, widget pools, colours). New windows should use it. NraKit's main windows are
  tabs of one app: `UI.CreateWindow(..., tabKey)` at `UI.WINDOW_WIDTH`x`UI.WINDOW_HEIGHT` plus `UI.RegisterTab{ key, label,
  menuLabel, order, frameName, open, module }` gives the tab strip, one-open-at-a-time, a shared position and an
  entry in the addon button's right-click menu. Only tabs whose `module` is on show; when they don't fit they wrap
  onto a second row (the window grows by that, so content keeps its size). Opening a window whose feature is off
  (`UI.ShowTab(key)`, e.g. from its command) shows a shared "feature is off" page (name, description, turn-on
  button) instead: never open a working-looking window for a feature that's off. A window that isn't a tab can
  show the same with `UI.CreateOffPanel(body)`. Add window OnShow/OnHide handlers with `HookScript`, not `SetScript`.
  Long lists go a page at a time with `UI.CreatePager(footer, pageSize, onPage)`: page buttons, and back on the same
  page and scroll when you return to the same list (another tab or mode) while only the page number is kept (see Lookup).
  Use it for any new paged list. Forms: `UI.CreateTextBox(parent, width, hint)` (flat, the hint inside while empty)
  rather than Blizzard's InputBoxTemplate, and `UI.SetChipChecked(chip, on)` for pick-several chips (a checkmark, so
  they read differently from pick-one chips); see the Notifications form.
  **Every text field where the player names a game thing** (a spell, item, buff, zone, faction, profession, NPC or
  player) gets suggestions as they type: `UI.AttachAutocomplete(box, getItems)`, best sources first (what's on you /
  in your bags / here, then what you've had or seen before, then everything the game knows), with icons. Don't wait
  to be asked; a mistyped name is a feature that silently never works. Notifications has the helpers
  (`notify.Suggest`, `notify.Memory`, `notify.SuggestItem`, `notify.SuggestZone`).
- `ListFrame.lua` – a list on screen (`UI.CreateListFrame{ name, prefix, positionKey, defaultPoint, headerHeight }`
  and `ns.ListOptions(prefix, { noun, header, defaults, after })`): header on top or bottom, hidden header, background
  and overall opacity, height with scrolling, lock, hide in combat, saved place. The Reminders list, the Farm Goals
  tracker and the Quest Tracker use it; a new list on screen should too (the same settings, in the same words).
- `Toast.lua` – NraKit's messages on screen (`ns.toast.Show{ heading/eyebrow, text/title, detail/body, icon/atlas,
  lines, duration, onClick, skipIfBusy, key, mood = "neutral"|"good"|"warning", celebrate, tag, note, meters, countdown,
  card }`). Two looks (the Alerts feature, `Modules/Alerts.lua`, always on): Cards (default: translucent cards in one
  movable stack at the top) or Original (floating text, `style = "big"|"small"`). Give a message its mood (a goal done:
  `mood = "good", celebrate = true`); `card = true` keeps it a card in the Original look (it has a picture, buttons or a
  countdown). A feature's own frame can look and stack like them: `toast.Skin(frame)` then `toast.Dock(frame)` (the
  reminders card). `ns.arrival.Add{...}` adds a feature's part to the one message for entering a zone. Use these for
  any feature's on-screen message.
  A module with `alwaysOn = true` (Alerts) has no on/off switch, just its options. An option of `type = "custom"`
  (`Create(parent) -> frame` with `frame:Refresh()`) puts a frame of the module's own in the NraKit window (Alerts'
  live preview); Blizzard's page skips it. `ns:AddOptionsButton(..., keepOpen)`: true keeps the window open (a
  preview), else the window makes way for what the button opens.
- `Debug.lua` – debug logging for features (`ns:RegisterDebug(name, description)` at load, `ns:Debug(name, format, ...)`;
  cheap when off). `/nra debug <name>` turns one on (saved, so it survives /reload; a chat line after login says so),
  `/nra debug copy` shows the last 200 lines in a box to copy (chat copies badly). **Add debug lines where behaviour
  depends on the game**: moving items, docking, secret-value checks, events Forever may not send, anything that has
  failed silently in game. Then a report starts with "turn on `/nra debug <name>` and paste the copy box" instead of
  rounds of `/run`. Pass format arguments, don't pre-build strings (they'd be built while off).
- `ProcAlerts.lua` – proc alerts for any class (`ns.procAlerts`): spells usable for a moment that the game shows no glow for
  (Overpower, ...). A feature calls `ns.procAlerts.Register{ key, IsEnabled, spells = { { name, option } }, options = { countdown,
  icon, sound, soundChoice } }` and `ns.procAlerts.Refresh()` when its module or options change. Glows action buttons with
  Blizzard's proc-glow animation (in NraKit's own frames), dims while short of power, measures each proc's duration for the
  countdown ring. See the Warrior module.
- `Preview.lua` – `/nra preview <name>` (also `/nra test`): shows a feature's on-screen message or bar with made-up
  content. Anything a feature pops up on screen gets one: `ns:RegisterPreview(name, description, show)`.
- `Changelog.lua` – what's new per version, for players (see the changelog rule above). `WhatsNew.lua` tracks what
  each player has seen, prints one chat line after an update and registers `/nra new`; the page is in `Options.lua`.
  `tools/changelog.lua` is the release tooling (`count`, `release <version> <date>`, `markdown <version>`).
- `VersionCheck.lua` – "a newer NraKit is out" and `/nra who`, over addon messages (prefix `NraKit`) to the guild and
  group. Uses the TOC `## Version`; a git clone (`@project-version@`) counts as `dev` and never compares.
- `Options.lua` – NraKit's own window (`/nra`): sidebar with search, What's New and sections, a card per module with inline
  options. Built entirely from the module definitions, so new modules need no work here. Custom per-module buttons
  go through `ns:AddOptionsButton(moduleKey, label, description, onClick)` and show in both UIs.
- `Bindings.xml` – keybindings (auto-loaded by the game, not listed in the TOC); binding names are set in Lua.
  Use `category="NraKit"`: in Key Bindings each category is a section (a `header` only adds a spacer line).
- `Modules/*.lua` – one feature per file, registered with `ns:RegisterModule(module)`.
  `module:OnSettingsRegistered(root, subcategory, sublayout)` can add custom controls (e.g. buttons) or extra
  pages (canvas subcategories, like the Bag Tithe ignore list).

## Restrictions learned the hard way (Midnight-era client)

- Many unit API results can be **secret values**. Never compare or branch on them; check `issecretvalue()` first.
  FontStrings and textures accept secrets directly (`SetText(UnitName(u))`, `SetTextColor(UnitSelectionColor(u))`).
- `UnitThreatSituation("player"/party/pet, "nameplateN")` is **not** secret, so it's safe for "is this mob fighting me".
- Nameplate regions are **restricted**: `GetPoint()` on them errors ("Can't measure restricted regions"). Don't move or
  restore Blizzard's nameplate elements. Hide the Blizzard `UnitFrame` with `SetAlpha` and draw our own overlay frame parented to the plate.
  `plate:GetScale()` **is** readable (it includes UI scale and the distance/selected scale).
- Addons can't change a nameplate's click area in combat, and can't get distances to non-group enemies.
- Hook Blizzard functions with `hooksecurefunc`. Some are captured by reference (e.g. `QuestInfo_ShowRewards` in
  `QUEST_TEMPLATE_*.elements`), so hook the caller instead (`QuestInfo_Display`).
- Bag item buttons are protected (they use and equip items). Only add non-mouse overlay frames on top, and use
  `HookScript` to observe clicks. Alt+left-click has no default action on bag items. Separate and combined
  ("compact") bags share `BagItemSearchBox`/`BagItemAutoSortButton`, which Blizzard moves between frames.
- **Taint:** never call Blizzard code that lazily caches Lua state from our code. Calling
  `ContainerFrameUtil_EnumerateContainerFrames()`, `frame:EnumerateValidItems()` (via `GetBagSize`) or
  `UpdateSearchBox()` let our code fill Blizzard's caches, and using bag items (e.g. learning a recipe) then
  got blocked as "NraKit". Use `ns:ForEachBagItemButton(fn)` (reads `frame.Items` directly). Reading
  Blizzard state is safe; writing it (or making Blizzard write it on our call stack) is not.
- Using items is protected: it needs a `SecureActionButtonTemplate` button (`type = "item"`), one hardware click
  or key press per use, and its attributes/position/Show/Hide can only change out of combat (defer to
  `PLAYER_REGEN_ENABLED`). Use items by `"item:<id>"`, not bag slot, so a stale button can't use whatever moved in.
  `ContainerItemInfo.hasLoot` marks openable items (lockboxes too; their tooltip shows `LOCKED` until picked).
  Never parent or anchor a secure button to Blizzard's bag frames: doing so (likely) made `ToggleAllBags` fail its
  `assert(IsAnyBagOpen() == false)`. Put it on UIParent and position it absolutely (see OpenClams.lua).
- Profession recipe rows (`ProfessionsRecipeListRecipeMixin`, in the load-on-demand Blizzard_ProfessionsTemplates)
  copy the mixin's `Init` when created: hook the mixin on `ADDON_LOADED`, and hook rows created earlier one by one.
  Blizzard re-runs `SetScript("OnEnter")` on every init, so use the `Professions.RecipeListOnEnter` EventRegistry
  event for row tooltips. Recipe data (`C_TradeSkillUI.*`) is only readable while the profession window is open.
- Addons can't delete items: `DeleteCursorItem` is blocked even from `/run` (ADDON_ACTION_BLOCKED). Pick the item
  up instead (after checking the slot still holds it) and let the player click outside the bags: the game's own
  dialog asks and deletes (see BagTitheList.lua).
- Units can't be probed by name any more (`TargetUnit` is protected), so a unit scanner only sees nameplates,
  mouseover, targets and vignettes (see UnitScanner.lua). `UnitName`/`UnitGUID` can be secret.
- `/nra <subcommand>` is dispatched through `ns:RegisterSlashCommand(name, handler, help)` in Core.lua; plain `/nra` toggles
  the NraKit window. Always pass `help = { summary, usage = { "/nra x <arg> - what it does", ... } }`: `/nra help` lists
  summaries, `/nra x help` / `/nra x ?` print the usage (Core handles both).
- The **damage meter** (`Blizzard_DamageMeter`) shows secret values in combat, which its code only handles while
  untainted. Restyle it with post-hooks and widget calls on its regions only (`SetTexture`, `SetFont`, `SetAlpha`,
  `SetPoint`); never call its Lua methods that change state (reading, e.g. `ScrollBox:ForEachFrame`, is fine) or write its fields, and keep clicks on its own buttons (see DamageMeterLook.lua).
- Chat links of type `addon` are **local only** (the server strips them from sent chat). To share something in chat,
  send plain text and turn it into a link on each client with `ChatFrameUtil.AddMessageEventFilter`; clicks arrive via
  `EventRegistry` `"SetItemRef"`. Addon messages between players can **arrive out of order**: number the pieces
  (see PlayerNotesShare.lua).
- Overhead names (with nameplates off) are drawn by the engine, not Lua. A unit with a nameplate never gets its engine name back.

## Forever quirks

- **No realms.** Player names are "Firstname Surname": `UnitName(unit)` returns the two parts (the realm slot holds
  the surname; Blizzard joins them with `CHARACTERNAME_SURNAME_SEPARATOR`, a space). Unit popup menus give
  `contextData.name`/`surname`. Match names case-insensitively and treat "First-Surname" as the same player
  (`ns.playerNotes.Key`).
  Per-character saved data is keyed by `ns:PlayerName()` ("Firstname Surname"), never the first name alone: two
  of a player's characters can share a first name.
- "Always Show Nameplates" off (`nameplateShowAll = 0`) is **broken in Forever** (known since beta): it doesn't limit
  plates to combat. EngagedNameplates toggles `nameplateShowEnemies` on `PLAYER_REGEN_DISABLED`/`ENABLED` instead.
- `nameplateMinScaleDistance` and `nameplateMaxScaleDistance` are both 10, so plates are either full size or min scale (no gradient).
- Modules that change CVars save the user's originals in `NraKitDB` and restore them when turned off.
- Module and option keys are `NraKitDB` keys too (their on/off values). Data a module stores in `NraKitDB` must use a
  different key (e.g. `farmGoalsData`, not `farmGoals`), or it overwrites the setting and breaks.

## Releasing

- CurseForge project ID `1786796` (in the TOC as `X-Curse-Project-ID`). Repo secret `CF_API_KEY` holds the upload token.
- `.github/workflows/release.yml` runs the BigWigs packager on any pushed tag. It builds the zip, creates a GitHub
  release and uploads to CurseForge (Forever flavor, detected from `## Interface: 16001`). `## Version: @project-version@`
  is replaced with the tag. Tags with `alpha`/`beta` upload as alpha/beta files.
  Release with `just release` (Cocogitto picks the next semver from conventional commits since the last tag, asks
  for confirmation, creates an annotated tag and pushes it). `just release-pre alpha.1` makes a pre-release, `just next`
  previews the next version, `just check` syntax-checks the Lua files, `just test` runs the tests (release runs it first). Only release when the user asks.
- **Features at a Glance:** README.md starts with an overview of every feature: a tree of `- **Section**`, then
  `  - [Feature](#anchor): one-line pitch` under it. A feature that does several distinct things (Warrior, Mail,
  Lookup...) has no pitch but its parts as `    - part` lines under it (2-4); one that does one thing keeps a single
  line. When you add, rename, move or remove a feature (or give one a new part), update it, written for players
  (short, no punctuation chains). `.github/CURSEFORGE.md` has the same tree with `**Feature**` instead of links:
  CurseForge strips heading ids, so links within its page can't work (tested with `<a id>`). Edit the README's
  first, then make CurseForge's match. `tests/readme_overview_test.lua` fails if a feature is missing, in the wrong
  section or links to no heading, or if the two trees differ (it prints what to paste). Each README feature group
  ends with a "Back to the overview" link.
- `.github/CURSEFORGE.md` is the CurseForge project description (Markdown). CurseForge has no API for it, so the
  user pastes it in by hand. Keep it in sync with README.md when features change.
- Screenshots for README.md live in `.github/screenshots/` (left out of the zip with `.github/`); README.md links them
  by relative path, CURSEFORGE.md by `https://raw.githubusercontent.com/repsejnworb/NraKit/main/.github/screenshots/<name>.png`.
- `.pkgmeta` leaves `.github/`, `CLAUDE.md`, `README.md` and `tests/` out of the zip. `.github/logo.png` is the full logo; `Media/Icon.png` is the in-game icon.
- `.github/workflows/interface-version.yml` checks daily (or run it manually) for a new Forever interface number and opens a PR.
