# Favorite Colors Manager Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a "Favorite Colors Manager" module to Unusual WoW Utils: a resizable, movable window of up to 100 favorite colors (per profile) that docks beside the game's color picker and opens on its own with `/fcm`.

**Architecture:** Three files in `Modules/FavoriteColorsManager/`, each wrapped in `UWU:AddModuleChunk("FavoriteColorsManager", ...)` and sharing one namespace table `UWU.FCM`. `Store.lua` is pure Lua (no WoW API) holding all data rules and is unit-tested with a standalone Lua interpreter. `Window.lua` builds the frame (folder sidebar + ScrollBox list). `FavoriteColorsManager.lua` owns the AceDB database, class-color seeding, color picker integration (docked vs standalone), the options window and `/fcm`.

**Tech Stack:** WoW Lua 5.1 (modern retail client API: ScrollBox/ScrollUtil, MenuUtil, StaticPopup, `ColorPickerFrame:SetupColorPickerAndShow`), Ace3 (AceDB, AceDBOptions, AceConfig, AceConfigDialog). Tests: plain Lua run with the local `lua` (5.5) interpreter.

**Spec:** `docs/superpowers/specs/2026-12-06-favorite-colors-manager-design.md`

## Global Constraints

- Module key `FavoriteColorsManager`; title "Favorite Colors Manager"; window title "Favorite Colors"; SavedVariables `FavoriteColorsManagerDB`; slash `/fcm` (manager) and `/fcm options` (options window); AceConfig app name `FavoriteColorsManager`.
- Max 100 favorites per profile (`Store.MAX_FAVORITES = 100`). Folders don't count.
- Hex codes: 6 uppercase hex digits, stored without `#`. No opacity anywhere.
- AceDB with `true` as the default profile (shared "Default"). Classes folder seeded via a `seeded` flag, never via AceDB defaults.
- Window position & size are never saved: docked opens at the picker's right, standalone opens centered, both at default size. Call `frame:SetDontSavePosition(true)`.
- Blizzard's `ColorPickerFrame` is never moved or re-anchored.
- Code must run on WoW's Lua 5.1 and parse under Lua 5.5 for tests: no `goto`, `//`, `<const>`, integer-only syntax; don't name anything `global`.
- Style: 3-space indent, lowercase-first comments matching the other modules, startup line `print("  - |cFF00FF00Favorite Colors Manager|r loaded. Type /fcm to open it.")`.
- Commit messages: plain sentence style like the repo's history (e.g. "Add the Favorite Colors Manager data store"); no Co-Authored-By trailer. Don't push.

## Review Focus

1. **Corrupt or hand-edited SavedVariables** (missing tables, non-string hex, dangling folder ids) must load without a Lua error, with bad entries dropped or repaired. Pinned by `test_validate_repairs_bad_data` (Task 1).
2. **Search text with Lua pattern characters** (`%`, `(`, `[`, `.`) must match literally, never error. Pinned by `test_filter_query_is_plain_text` (Task 1).
3. **Hitting the cap**: Add/Save Current at 100 must refuse cleanly (button disabled, store returns `nil, "full"`), and seeding a profile must never push it past 100. Pinned by `test_add_refuses_when_full` and `test_seed_respects_cap` (Task 1), plus the disabled-button check (Task 3).
4. **Deleting the folder that's selected in the sidebar** must fall back to "All" instead of showing an empty/stale list. Pinned by the in-game check in Task 4.
5. **Another addon re-calling `SetupColorPickerAndShow` while the picker is already shown** (no new OnShow) must still be detected as "someone else's picker", including while the manager's own picker is open. Pinned by the owner-tracking algorithm and in-game check in Task 5.

## Testing note

Only `Store.lua` has automated tests (`lua tests/FavoriteColorsManager/Store_test.lua` from the repo root). Window and picker code can only be verified in-game, so those tasks end with a syntax check (`lua -e "assert(loadfile('<file>'))"`) and an **in-game checklist** the user runs after `/reload`. An executor without the game runs the syntax check, then lists the in-game checks for the user instead of claiming them.

---

### Task 1: Data store (pure Lua) + tests

**Files:**
- Create: `Modules/FavoriteColorsManager/Store.lua`
- Create: `tests/FavoriteColorsManager/Store_test.lua`

**Interfaces:**
- Produces (all on `UWU.FCM.Store`; `p` is a profile table):
  - `MAX_FAVORITES = 100`, `CLASSES_FOLDER_NAME = "Classes"`, `CLASS_DESC = "Class color"`
  - `NormalizeHex(text) -> string|nil`: trims spaces, drops one leading `#`, accepts exactly 6 hex digits, returns uppercase.
  - `HexFromRGB(r, g, b) -> string` (0–1 floats, each `floor(x * 255 + 0.5)` clamped to 0–255); `RGBFromHex(hex) -> r, g, b` (0–1 floats).
  - `Validate(p)`: ensures `p.favorites`, `p.folders` are lists, `p.nextId` is a number above every id, `p.openWithPicker` is boolean (default true); drops favorites whose hex fails `NormalizeHex` or whose name isn't a non-empty string; drops folders without a non-empty name; clears `folder` refs to missing folders; `desc` becomes `""` when not a string. Never truncates above 100.
  - `Seed(p, classes)`: `classes` is a list of `{ name = string, hex = string }`. If `p.seeded` is falsy: creates folder "Classes" and one favorite per class (`desc = CLASS_DESC`), stopping at the cap; sets `p.seeded = true`. No-op otherwise.
  - `IsFull(p) -> boolean`
  - `AddFavorite(p, hex, name, desc, folderId) -> fav|nil, err` (`err` is `"full"` or `"badhex"`; name defaults to the hex when empty; `folderId` nil = Unfiled)
  - `GetFavorite(p, id) -> fav|nil`
  - `UpdateFavorite(p, id, fields) -> boolean`: `fields` may hold `name`, `desc`, `hex`. Name/desc are trimmed and newlines replaced by spaces; an empty name or invalid hex rejects the whole update (returns false, nothing changes).
  - `DeleteFavorite(p, id)`; `MoveFavorite(p, id, folderId)` (nil = Unfiled; unknown folder id = no-op)
  - `AddFolder(p, name) -> folder|nil`; `RenameFolder(p, id, name) -> boolean`; both trim and reject empty names and case-insensitive duplicates of another folder.
  - `DeleteFolder(p, id)`: moves its favorites to Unfiled.
  - `GetFolder(p, id) -> folder|nil`; `SortedFolders(p) -> list` (by name, case-insensitive)
  - `CountByFolder(p) -> table` with `all`, `unfiled` and one key per folder id.
  - `Filter(p, filter, query) -> list` of favorites: `filter` is `"all"`, `"unfiled"` or a folder id; `query` (may be nil/empty) matches name, desc or hex case-insensitively as **plain text** (`string.find(s, q, 1, true)`); for hex, a leading `#` in the query is ignored. Sorted by name case-insensitively, then id.
- Favorites and folders draw ids from the same `p.nextId` counter.

- [ ] **Step 1: Write the test file**

`tests/FavoriteColorsManager/Store_test.lua` loads the store with a fake UWU and runs every `test_*` function, printing each failure and exiting non-zero if any failed:

```lua
-- run from the repo root: lua tests/FavoriteColorsManager/Store_test.lua
local UWU = { AddModuleChunk = function(_, _, chunk) chunk() end }
assert(loadfile("Modules/FavoriteColorsManager/Store.lua"))("UnusualWowUtils", UWU)
local Store = UWU.FCM.Store

local function fresh() local p = {}; Store.Validate(p); return p end
local CLASSES = { { name = "Mage", hex = "3FC7EB" }, { name = "Paladin", hex = "F48CBA" } }
local T = {}

function T.test_normalize_hex()
   assert(Store.NormalizeHex(" #3fc7eb ") == "3FC7EB")
   assert(Store.NormalizeHex("3FC7EB") == "3FC7EB")
   assert(Store.NormalizeHex("3FC7E") == nil and Store.NormalizeHex("GGGGGG") == nil)
   assert(Store.NormalizeHex("##3FC7EB") == nil and Store.NormalizeHex(42) == nil)
end

function T.test_hex_rgb_round_trip()
   assert(Store.HexFromRGB(1, 0, 0.5) == "FF0080")
   assert(Store.HexFromRGB(1.2, -0.1, 0) == "FF0000")
   local r, g, b = Store.RGBFromHex("3FC7EB")
   assert(Store.HexFromRGB(r, g, b) == "3FC7EB")
end

function T.test_seed_once_and_after_reset()
   local p = fresh()
   Store.Seed(p, CLASSES)
   assert(#p.folders == 1 and p.folders[1].name == "Classes" and #p.favorites == 2)
   assert(p.favorites[1].folder == p.folders[1].id and p.favorites[1].desc == "Class color")
   Store.DeleteFavorite(p, p.favorites[1].id)
   Store.Seed(p, CLASSES) -- already seeded: deleted class stays deleted
   assert(#p.favorites == 1)
   local reset = fresh() -- AceDB reset wipes the profile, flag included
   Store.Seed(reset, CLASSES)
   assert(#reset.favorites == 2)
end

function T.test_seed_respects_cap()
   local p = fresh()
   for i = 1, 99 do Store.AddFavorite(p, "000000", "c" .. i) end
   Store.Seed(p, CLASSES)
   assert(#p.favorites == 100 and p.seeded == true)
end

function T.test_add_refuses_when_full()
   local p = fresh()
   for i = 1, 100 do assert(Store.AddFavorite(p, "112233", "c" .. i)) end
   assert(Store.IsFull(p))
   local fav, err = Store.AddFavorite(p, "112233", "one more")
   assert(fav == nil and err == "full" and #p.favorites == 100)
end

function T.test_add_defaults_and_bad_hex()
   local p = fresh()
   local fav = Store.AddFavorite(p, "#abcdef", "")
   assert(fav.hex == "ABCDEF" and fav.name == "ABCDEF" and fav.desc == "" and fav.folder == nil)
   local none, err = Store.AddFavorite(p, "xyz", "bad")
   assert(none == nil and err == "badhex")
end

function T.test_update_rejects_empty_name_and_flattens_newlines()
   local p = fresh()
   local fav = Store.AddFavorite(p, "112233", "Ink")
   assert(Store.UpdateFavorite(p, fav.id, { name = "   " }) == false and fav.name == "Ink")
   assert(Store.UpdateFavorite(p, fav.id, { name = " Night ", desc = "a\nb" }))
   assert(fav.name == "Night" and fav.desc == "a b")
   assert(Store.UpdateFavorite(p, fav.id, { hex = "nope" }) == false and fav.hex == "112233")
end

function T.test_folders_unique_names_and_delete_unfiles()
   local p = fresh()
   local f = Store.AddFolder(p, "UI")
   assert(Store.AddFolder(p, "ui") == nil and Store.AddFolder(p, "  ") == nil)
   local fav = Store.AddFavorite(p, "112233", "Ink", "", f.id)
   assert(Store.RenameFolder(p, f.id, "Frames") and Store.GetFolder(p, f.id).name == "Frames")
   Store.DeleteFolder(p, f.id)
   assert(Store.GetFolder(p, f.id) == nil and fav.folder == nil)
end

function T.test_move_and_counts()
   local p = fresh()
   local f = Store.AddFolder(p, "UI")
   local a = Store.AddFavorite(p, "112233", "A")
   Store.AddFavorite(p, "445566", "B")
   Store.MoveFavorite(p, a.id, f.id)
   Store.MoveFavorite(p, a.id, 9999) -- unknown folder: ignored
   local c = Store.CountByFolder(p)
   assert(c.all == 2 and c.unfiled == 1 and c[f.id] == 1)
end

function T.test_filter_by_folder_query_and_sort()
   local p = fresh()
   local f = Store.AddFolder(p, "UI")
   Store.AddFavorite(p, "3FC7EB", "mage blue", "", f.id)
   Store.AddFavorite(p, "F48CBA", "Paladin", "pink-ish")
   Store.AddFavorite(p, "C69B6D", "Brown")
   local all = Store.Filter(p, "all", "")
   assert(#all == 3 and all[1].name == "Brown" and all[2].name == "mage blue")
   assert(#Store.Filter(p, "unfiled") == 2 and #Store.Filter(p, f.id) == 1)
   assert(#Store.Filter(p, "all", "PINK") == 1)      -- description
   assert(#Store.Filter(p, "all", "#3fc7") == 1)     -- hex, leading # ignored
   assert(#Store.Filter(p, f.id, "paladin") == 0)    -- folder + query combine
end

function T.test_filter_query_is_plain_text()
   local p = fresh()
   Store.AddFavorite(p, "112233", "50% (gray) [x].")
   for _, q in ipairs({ "%", "(", "[", ".", "% (g" }) do
      assert(#Store.Filter(p, "all", q) == 1, q)
   end
   assert(#Store.Filter(p, "all", "%a") == 0)
end

function T.test_validate_repairs_bad_data()
   local p = {
      favorites = {
         { id = 1, hex = "3fc7eb", name = "ok", folder = 77 },
         { id = 2, hex = 12, name = "bad hex" },
         { id = 3, hex = "112233", name = "" },
         "junk",
         { id = 9, hex = "445566", name = "no desc", desc = false },
      },
      folders = { { id = 4, name = "" }, "junk" },
      nextId = 2,
      openWithPicker = "yes",
   }
   Store.Validate(p)
   assert(#p.favorites == 2 and p.favorites[1].hex == "3FC7EB" and p.favorites[1].folder == nil)
   assert(p.favorites[2].desc == "" and #p.folders == 0)
   assert(p.nextId > 9 and p.openWithPicker == true)
   Store.Validate({ favorites = "nope", folders = 5 }) -- must not error
end

local failed, names = 0, {}
for name in pairs(T) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
   local ok, err = pcall(T[name])
   if not ok then failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
print(("%d passed, %d failed"):format(#names - failed, failed))
os.exit(failed == 0 and 0 or 1)
```

- [ ] **Step 2: Run it and see it fail**

Run: `lua tests/FavoriteColorsManager/Store_test.lua`
Expected: error `cannot open Modules/FavoriteColorsManager/Store.lua`.

- [ ] **Step 3: Implement `Store.lua`**

File shape: `local _, UWU = ...` then `UWU:AddModuleChunk("FavoriteColorsManager", function() UWU.FCM = UWU.FCM or {}; local Store = {}; ...; UWU.FCM.Store = Store end)`. No WoW globals (`strtrim`, `CopyTable`, `Clamp`, `wipe`) — use string patterns and plain Lua. Use `unpack`-free code so it runs on 5.1 and 5.5.

- [ ] **Step 4: Run the tests and see them pass**

Run: `lua tests/FavoriteColorsManager/Store_test.lua`
Expected: `12 passed, 0 failed`, exit code 0.

- [ ] **Step 5: Commit**

```bash
git add Modules/FavoriteColorsManager/Store.lua tests/FavoriteColorsManager/Store_test.lua
git commit -m "Add the Favorite Colors Manager data store"
```

---

### Task 2: Module wiring, database, seeding, options & `/fcm options`

**Files:**
- Create: `Modules/FavoriteColorsManager/FavoriteColorsManager.lua`
- Modify: `UnusualWowUtils.toc` (SavedVariables line; new section at the end)
- Modify: `Core.lua` (new `RegisterModule` after ChatTabCycler, ~line 276; `FIXED_SIZE_WINDOWS`, ~line 502)

**Interfaces:**
- Consumes: `UWU.FCM.Store` (Task 1).
- Produces on `UWU.FCM`:
  - `FCM.database` (the AceDB object), `FCM.GetProfile() -> table` (always `FCM.database.profile`, validated & seeded)
  - `FCM.OnDataChanged` — a function slot (nil until Task 3) the main file calls after any profile switch/copy/reset, so the window can reset its filter to "all" and refresh.
  - `FCM.Print(msg)` — prints with prefix `|cFF00FF00Favorite Colors Manager:|r `.
  - `FCM.ToggleManager` — a function slot (nil until Task 3) that bare `/fcm` calls; until then `/fcm` prints "The manager isn't available yet."

- [ ] **Step 1: TOC & Core wiring**

TOC: append `FavoriteColorsManagerDB` to `## SavedVariables` after `CooldownBarGlobalDB`; add at the end:
```
# Favorite Colors Manager
Modules\FavoriteColorsManager\Store.lua
Modules\FavoriteColorsManager\Window.lua
Modules\FavoriteColorsManager\FavoriteColorsManager.lua
```
(`Window.lua` is created in Task 3; create it now as a file with only `local _, UWU = ...` so the TOC loads cleanly.)

Core.lua: register after ChatTabCycler:
```lua
UWU:RegisterModule("FavoriteColorsManager", {
   title = "Favorite Colors Manager",
   desc = "Keeps up to 100 favorite colors, named & foldered, beside the game's color picker so you can copy their hex codes.",
   slashCommands = { "/fcm" },
   commandHelp = {
      { "/fcm", "Open or close the manager" },
      { "/fcm options", "Open or close the options window" },
   },
   configApp = "FavoriteColorsManager",
})
```
and add `FavoriteColorsManager = true, -- /fcm options` to `FIXED_SIZE_WINDOWS`.

- [ ] **Step 2: Database & seeding in `FavoriteColorsManager.lua`**

`LibStub("AceDB-3.0"):New("FavoriteColorsManagerDB", { profile = { openWithPicker = true } }, true)`.
`BuildClassList() -> list of { name, hex }`: loop `for i = 1, GetNumClasses()` over `GetClassInfo(i)` (returns localized name, classFile); skip entries without a name or without `RAID_CLASS_COLORS[classFile]`; hex from `Store.HexFromRGB(color.r, color.g, color.b)`.
`EnsureProfile()`: `Store.Validate(profile)`, then `Store.Seed(profile, BuildClassList())`. Run once at load and on `OnProfileChanged`, `OnProfileCopied`, `OnProfileReset` (then call `FCM.OnDataChanged` if set, and `AceConfigRegistry:NotifyChange(APP_NAME)`).

- [ ] **Step 3: Options window & slash command**

Options table shaped like Mobile Banking Timer's: `childGroups = "tab"`, a "General" tab with an intro description and the toggle **Open with the color picker** (`desc`: "Open the manager beside the game's color picker whenever another addon or setting opens it."), bound to `profile.openWithPicker`; Profiles tab from `AceDBOptions-3.0` at `order = -2`. `SetDefaultSize(APP_NAME, 440, 360)`.
In `UWU.modules.FavoriteColorsManager.OnAvailable`: `SLASH_UWUFAVORITECOLORSMANAGER1 = "/fcm"`; `""` → `FCM.ToggleManager()`; `"options"` → open/close the Ace window; anything else → `FCM.Print('Use /fcm to open the manager, or /fcm options.')`. Then the startup line.

- [ ] **Step 4: Verify**

Run: `lua tests/FavoriteColorsManager/Store_test.lua` → `12 passed, 0 failed`.
Run: `lua -e "assert(loadfile('Modules/FavoriteColorsManager/FavoriteColorsManager.lua')); assert(loadfile('Core.lua'))"` → no output.
In-game (user): `/reload` → the startup line prints; `/uwu` lists Favorite Colors Manager and its cog opens the options window; `/fcm options` toggles it; Profiles tab: create profile "Test", then `/dump FavoriteColorsManagerDB.profiles.Test.folders[1].name` shows `"Classes"`; delete one class with `/run tremove(FavoriteColorsManagerDB.profiles.Test.favorites, 1)` and `/reload`: it stays deleted; Reset Profile brings it back.

- [ ] **Step 5: Commit**

```bash
git add UnusualWowUtils.toc Core.lua Modules/FavoriteColorsManager/FavoriteColorsManager.lua Modules/FavoriteColorsManager/Window.lua
git commit -m "Register the Favorite Colors Manager with its profiles & options"
```

---

### Task 3: The window — sidebar, list, search, copy, drag & resize (standalone `/fcm`)

**Files:**
- Modify: `Modules/FavoriteColorsManager/Window.lua` (fill it in)
- Modify: `Modules/FavoriteColorsManager/FavoriteColorsManager.lua` (set `FCM.ToggleManager`, `FCM.OnDataChanged`)

**Interfaces:**
- Consumes: `FCM.Store`, `FCM.GetProfile()` (Tasks 1–2).
- Produces on `UWU.FCM.Window`:
  - `Open(mode, anchor)`: `mode` is `"standalone"` or `"docked"`; resets size to default; standalone → centered on `UIParent`; docked → `TOPLEFT` on `anchor`'s `TOPRIGHT` (+4, 0). Shows the frame.
  - `Close()`; `IsShown() -> boolean`; `GetMode() -> string|nil`
  - `SetMode(mode)`: changes mode without moving (updates the primary button label: "Add" standalone, "Save Current" docked).
  - `Refresh()`: rebuilds sidebar counts and the list from `GetProfile()`; if the selected folder no longer exists, selects "all".
  - `ResetFilter()`: selects "all", clears the search box, then `Refresh()`.
  - `ShowFavorite(id)`: if not visible under the current filter/search, selects the favorite's folder ("unfiled" when it has none) and clears the search; then scrolls to it.
  - `GetFrame() -> Frame`
  - Callback slots set by the main file (Task 5): `Window.onPrimaryClick()`, `Window.onSwatchClick(fav)`, `Window.onClose()`.
- Layout values: default size 420×360, resize bounds min 340×220 / max 800×700, sidebar width 110, row height 34, `BasicFrameTemplateWithInset`, global name `UWU_FavoriteColorsManagerFrame` (added to `UISpecialFrames` so Escape closes it), `SetDontSavePosition(true)`, `SetClampedToScreen(true)`, frame strata `DIALOG` so it sits beside the picker.

- [ ] **Step 1: Frame shell**

Title "Favorite Colors". Drag by the title bar (`RegisterForDrag("LeftButton")`, `StartMoving`/`StopMovingOrSizing`). Resize grip bottom-right using the `Interface\ChatFrame\UI-ChatIM-SizeGrabber-{Up,Highlight,Down}` textures, `StartSizing("BOTTOMRIGHT")` on mouse down. Top bar: search `EditBox` (`SearchBoxTemplate`) and primary button. Bottom-right: counter fontstring `"%d / 100"`.

- [ ] **Step 2: Sidebar & list**

Both are `WowScrollBoxList` + `MinimalScrollBar` with `CreateScrollBoxListLinearView()` and `ScrollUtil.InitScrollBoxListWithScrollBar`; data swapped with `SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)`. Sidebar entries: `All`, `Unfiled`, each `Store.SortedFolders` entry (each with its count from `CountByFolder`), then `+ New folder` (wired in Task 4). Selected entry highlighted. List rows (built lazily on first init, since rows are pooled): swatch texture (`SetColorTexture`), name fontstring, muted description below it (name vertically centered when desc is empty), read-only hex `EditBox`, `Copy` button. Search box `OnTextChanged` → `Refresh()`.

- [ ] **Step 3: Copy & cap**

Hex box: `SetAutoFocus(false)`; reverts any user edit in `OnTextChanged(self, userInput)`; `OnEscapePressed` clears focus; on focus lost, un-highlight. Copy button: `SetFocus()` + `HighlightText()` and a `GameTooltip` "Press Ctrl+C to copy" on the button; after Ctrl+C (`OnKeyDown` with `IsControlKeyDown()` and key `"C"`), clear focus on the next frame. Primary button disabled when `Store.IsFull(GetProfile())`, with tooltip "You have 100 favorites, the most you can keep. Delete one to add another."

- [ ] **Step 4: Hook up `/fcm`**

In the main file: `FCM.ToggleManager = function()` closes if shown, else `Window.Open("standalone")` (Task 5 extends this to open docked when another addon's picker is shown). `FCM.OnDataChanged = Window.ResetFilter` (guarded so it only refreshes when the frame exists).

- [ ] **Step 5: Verify**

Run: `lua -e "assert(loadfile('Modules/FavoriteColorsManager/Window.lua'))"` and the Store tests.
In-game (user): `/fcm` opens centered with the Classes folder; All/Unfiled/Classes counts right; search "pal" filters, "#3fc" finds Mage; Copy highlights the hex and Ctrl+C pastes it into chat; drag & resize work, the list scrolls when short; Escape and ✕ close; `/fcm` reopens centered at default size; on the "Test" profile, fill it to 100 with `/run local p=FavoriteColorsManagerDB.profiles.Test for i=#p.favorites+1,100 do p.favorites[i]={id=1000+i,hex="000000",name="Filler "..i} end` and `/reload`: the primary button is disabled with its tooltip and the counter reads `100 / 100`.

- [ ] **Step 6: Commit**

```bash
git add Modules/FavoriteColorsManager/Window.lua Modules/FavoriteColorsManager/FavoriteColorsManager.lua
git commit -m "Add the Favorite Colors Manager window"
```

---

### Task 4: Editing — in-place name/description, menus, folders, deletes

**Files:**
- Modify: `Modules/FavoriteColorsManager/Window.lua`

**Interfaces:**
- Consumes: `Store.UpdateFavorite`, `MoveFavorite`, `DeleteFavorite`, `AddFolder`, `RenameFolder`, `DeleteFolder`, `SortedFolders`.
- Produces: `Window.StartEdit(favId, field)` (`field` is `"name"` or `"desc"`) — Task 5 calls it to rename a just-added favorite.

- [ ] **Step 1: In-place editor**

One shared `EditBox` overlay (rows are pooled, so never per row), placed over the clicked row's name or description fontstring. Enter or focus lost → `Store.UpdateFavorite` then `Refresh()` (a rejected empty name just reverts); Escape → cancel. Committed before any `Refresh()`, filter change or scroll (hook the list ScrollBox's scroll callback) so it never floats over a different row. Clicking the name starts a name edit; clicking the description starts a desc edit.

- [ ] **Step 2: Context menus**

Row right-click: `MenuUtil.CreateContextMenu(row, function(_, root) ... end)` with Rename, Edit Description (both `StartEdit`), a "Move to Folder" submenu of radios (Unfiled + `SortedFolders`, current one checked), and Delete. Folder right-click (user folders only): Rename, Delete.

- [ ] **Step 3: Popups**

`StaticPopupDialogs.UWU_FCM_FOLDER_NAME` (`hasEditBox`, Accept/Cancel, Enter accepts, Escape cancels) for "+ New folder" and folder Rename; get the box with `self.GetEditBox and self:GetEditBox() or self.editBox`. When the store rejects the name, show `FCM.Print("A folder needs a name that isn't already used.")`. `StaticPopupDialogs.UWU_FCM_CONFIRM_DELETE` for deleting a favorite ("Delete %s?") and a folder ("Delete the %s folder? Its colors move to Unfiled."). All popups set `hideOnEscape = true`, `whileDead = true`.

- [ ] **Step 4: Verify**

Run: syntax check of `Window.lua` and the Store tests.
In-game (user): rename a favorite by clicking its name (Enter saves, Escape cancels, empty reverts); add a description via right-click > Edit Description; move a favorite to a new folder; rename the folder, a duplicate name is refused with the message; **select a folder in the sidebar, then delete it**: its colors show under Unfiled and the sidebar falls back to All; scroll while editing commits the edit and the box doesn't stay behind.

- [ ] **Step 5: Commit**

```bash
git add Modules/FavoriteColorsManager/Window.lua
git commit -m "Edit, file & delete favorite colors in place"
```

---

### Task 5: Color picker integration — standalone picker, docking, Save Current

**Files:**
- Modify: `Modules/FavoriteColorsManager/FavoriteColorsManager.lua`

**Interfaces:**
- Consumes: `Window.Open/Close/SetMode/GetMode/IsShown/ShowFavorite/StartEdit/GetFrame`, the `Window.on*` slots, `Store.AddFavorite/UpdateFavorite/RGBFromHex/HexFromRGB`, `FCM.GetProfile()`.
- Produces: final `FCM.ToggleManager`.

- [ ] **Step 1: Picker ownership tracking**

This decides docked vs standalone; implement it as written:

```lua
local openingOwn = false -- set just before the manager calls SetupColorPickerAndShow
local pickerOwner = nil  -- "self" | "other" | nil while the picker is hidden

local function OpenOwnPicker(info)
   openingOwn = true
   ColorPickerFrame:SetupColorPickerAndShow(info)
   openingOwn = false
end

-- every Setup call (including a re-call while the picker is already shown) re-decides the owner
hooksecurefunc(ColorPickerFrame, "SetupColorPickerAndShow", function()
   pickerOwner = openingOwn and "self" or "other"
   OnPickerOwnerChanged()
end)
-- legacy callers that just show the frame never hit Setup, so an unowned show counts as "other"
ColorPickerFrame:HookScript("OnShow", function()
   if not pickerOwner then pickerOwner = "other"; OnPickerOwnerChanged() end
end)
ColorPickerFrame:HookScript("OnHide", function() OnPickerHidden() end)
```

`OnPickerOwnerChanged()`: for `"other"`: if the manager is shown, `SetMode("docked")` and re-dock (`Window.Open("docked", ColorPickerFrame)` keeps it open but moves & resizes it), remembering `openedWithPicker = false`; if hidden and `profile.openWithPicker`, `Window.Open("docked", ColorPickerFrame)` with `openedWithPicker = true`. A pending own-picker add/recolor is dropped (the other addon took the picker). For `"self"`: nothing about mode; if the manager's frame overlaps `ColorPickerFrame` (compare `GetLeft/GetRight/GetTop/GetBottom`), move the manager so its `TOPLEFT` sits on the picker's `TOPRIGHT` (+4, 0); never move the picker.
`OnPickerHidden()`: previous owner `"other"` → if `openedWithPicker`, `Window.Close()`; otherwise `SetMode("standalone")` and leave it where it is. Owner `"self"` → finish the pending action (Step 2). Then `pickerOwner = nil`.

- [ ] **Step 2: Own picker actions (standalone only)**

`Window.onSwatchClick(fav)`: ignored unless `GetMode() == "standalone"`. Opens the picker on `RGBFromHex(fav.hex)` with `hasOpacity = false`; `swatchFunc` writes `HexFromRGB(ColorPickerFrame:GetColorRGB())` into the favorite live and `Refresh()`es; `cancelFunc` restores the original hex.
`Window.onPrimaryClick()` in standalone ("Add"): opens the picker on white; `swatchFunc` tracks the pending color; `cancelFunc` marks it cancelled; on hide (Step 1), if not cancelled, `Store.AddFavorite(p, pendingHex)` (Unfiled, name = hex), then `Window.ShowFavorite(id)` and `Window.StartEdit(id, "name")`.
`Window.onPrimaryClick()` in docked ("Save Current"): `Store.AddFavorite(p, HexFromRGB(ColorPickerFrame:GetColorRGB()))`, then `ShowFavorite` + `StartEdit(id, "name")`. Never touches the picker's color or callbacks.
`FCM.ToggleManager`: close if shown; else open `"docked"` on `ColorPickerFrame` when `pickerOwner == "other"`, otherwise `"standalone"`.

- [ ] **Step 3: Verify**

Run: syntax check of the main file and the Store tests.
In-game (user), with Obvious Statuses' color options (`/os`, States tab) as "another addon":
1. Click an OS color swatch → manager opens docked to the picker's right with "Save Current"; drag & resize it; close and reopen the OS picker → it's docked again at default size.
2. Docked: clicking a manager swatch does **not** open anything; Copy + Ctrl+C + paste into the picker's hex box changes the color.
3. Save Current adds the picker's color as a new Unfiled favorite, scrolled into view with its name being edited.
4. Close the OS picker → the manager closes with it. Turn off "Open with the color picker" → the OS picker opens alone.
5. `/fcm` standalone → click a swatch → picker opens (manager slides beside it if overlapping); dragging the color recolors live; Cancel restores. "Add" → Okay adds, Cancel adds nothing.
6. `/fcm` open standalone, then open an OS swatch → manager re-docks as "Save Current"; close the OS picker → manager stays where it is, back to "Add".
7. With the manager's own picker open, click an OS swatch (re-calls Setup while shown) → manager switches to docked; the pending add/recolor is dropped.
8. Repeat 1 and 5 on WoW Forever; if `SetupColorPickerAndShow`, ScrollBox or MenuUtil is missing there, report it (per spec, the module then becomes `retailOnly`).

- [ ] **Step 4: Commit**

```bash
git add Modules/FavoriteColorsManager/FavoriteColorsManager.lua
git commit -m "Dock the Favorite Colors Manager beside the color picker"
```

---

### Task 6: README

**Files:**
- Modify: `README.md` (new section between "Cooldown Bar Global" and "Mobile Banking Timer")

- [ ] **Step 1: Write the section**

`### Favorite Colors Manager`, in the README's voice, covering: up to 100 favorites per profile with name, optional one-line description and folder; opens beside the game's color picker whenever another addon opens it (can be turned off in `/fcm options`), where Copy selects a hex code to Ctrl+C into the picker's hex box and **Save Current** saves the picker's color; `/fcm` on its own, where clicking a swatch recolors it and **Add** creates one; search by name, description or hex; folders via the sidebar (right-click to rename/delete; deleting moves colors to Unfiled); the Classes folder every profile starts with (resetting a profile restores it); the window can be dragged & resized but always reopens docked/centered at its default size; profiles on the options window's Profiles tab.

- [ ] **Step 2: Verify & commit**

Check the section sits alphabetically and mentions `/fcm` and `/fcm options`.

```bash
git add README.md
git commit -m "Document the Favorite Colors Manager"
```
