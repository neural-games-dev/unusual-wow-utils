# Favorite Colors Manager — Design

A new Unusual WoW Utils module: a manager for up to 100 favorite colors. It opens beside the game's color picker so a favorite's hex code can be copied and pasted into the picker's hex box, and it can be opened on its own (`/fcm`) to add and organize favorites.

## Intent

Players who set colors in several addons (bars, frames, statuses, text) want to reuse the same exact colors without remembering hex codes. The manager keeps those colors in one place, named and grouped, and puts them next to whichever color picker is open.

The player gets a color into another addon's picker by copying the hex code (a Copy button selects it; the player presses Ctrl+C, since addons have no clipboard access) and pasting it into the picker's hex box. The manager never pushes a color into another addon's picker itself; that's deliberate.

## Goals

- Store up to 100 favorites per profile: color (6-digit RGB hex), name, optional one-line description, optional folder.
- Open automatically beside the game's color picker, whoever opened it.
- Open on its own with `/fcm` to add, recolor, rename, describe, move and delete favorites.
- Search, filter by folder, and user-made folders.
- Profiles (AceDB), so players can keep different sets.
- Every profile starts with a "Classes" folder of the game's class colors.

## Non-goals

- Opacity / alpha. Hex codes are 6-digit RGB only.
- Applying a color to another addon's picker directly (no "apply" button). Copy & paste only.
- Nested folders.
- Remembering the window's position or size between openings (see Window behavior).
- Import/export or sharing of favorite sets.

## Anti-goals

- Opening a second picker on top of another addon's picker. When the manager is docked to another addon's picker, clicking a swatch never opens a picker.
- Deleted class colors silently coming back after a reload. They only come back when the profile is reset.
- The manager getting in the way: it must be easy to close, and auto-open can be turned off.

## Constraints

- Lives in this repo as a module like the others: files call `UWU:AddModuleChunk("FavoriteColorsManager", fn)`; registered in `Core.lua` with `UWU:RegisterModule` (in TOC order); loaded through the TOC; documented in the README's "Included Utils" (alphabetical) section.
- Runs on Retail and WoW Forever (Forever runs the retail client, interface 16001). Not `retailOnly`. Uses only APIs present on the modern retail client (`ColorPickerFrame:SetupColorPickerAndShow`, ScrollBox/ScrollUtil, MenuUtil); these must be checked in-game on Forever too. *(Builder's call:)* no legacy fallbacks are built. If one of these APIs turns out to be missing on Forever, the module is marked `retailOnly` until that's revisited.
- Ace3 is available (AceDB, AceDBOptions, AceConfig, AceConfigDialog, AceGUI). Follow the existing modules' conventions: 3-space indent, comment style, the `print("  - |cFF...|r loaded. ...")` startup line, AceDB with `true` as the default profile (one shared "Default" profile for all characters), and a Profiles tab from AceDBOptions.
- Addons cannot write to the system clipboard.

## Approaches considered

1. **Hand-built frame + Blizzard ScrollBox list (picked).** A custom window whose favorites list is a `ScrollBox` with a linear list view and pooled rows (`CreateScrollBoxListLinearView`, `ScrollUtil.InitScrollBoxListWithScrollBar`). Only visible rows exist; search and folder filtering just swap the data provider. Full control over dragging, resizing and docking. Right-click menus via `MenuUtil.CreateContextMenu`. Settings stay in an AceConfig window like the other modules.
2. **AceGUI widgets (Frame + ScrollFrame).** Free drag/resize/close, but AceGUI's ScrollFrame creates widgets for every row (~500 for 100 favorites), relayouts all of them on every search keystroke, and its status table keeps position/size, which fights the re-dock-every-time rule. Rows would need custom widgets anyway. Rejected.
3. **FauxScrollFrame.** Works, but it's the legacy version of approach 1 with no upside here. Rejected.

The builder chose approach 1 (the user left the how to the builder).

## Module wiring

- Module key: `FavoriteColorsManager`. Title: "Favorite Colors Manager". Files: `Modules/FavoriteColorsManager/FavoriteColorsManager.lua` (the builder may split it into more files in the same folder if it grows, loaded in order from the TOC).
- SavedVariables: `FavoriteColorsManagerDB` (AceDB), added to the TOC's `## SavedVariables` line.
- `Core.lua` registration: `slashCommands = { "/fcm" }`; `commandHelp` lists `/fcm` (open or close the manager) and `/fcm options` (open or close the options window); `configApp = "FavoriteColorsManager"` so the `/uwu` cog opens the options window. Add the options window to `FIXED_SIZE_WINDOWS`.
- Unlike the other modules, bare `/fcm` opens/closes the **manager**, not the options window. `/fcm options` and the `/uwu` cog open the options window.
- Slash command registered in the module's `OnAvailable`, with the standard startup line.

## Data (per profile)

- `favorites`: list of `{ id, hex, name, desc, folder }`. `hex` is 6 uppercase hex digits without `#`. `desc` may be empty. `folder` is a folder id or nil (Unfiled).
- `folders`: list of `{ id, name }`.
- A counter for new ids (ids only need to be unique within the profile).
- `openWithPicker` (boolean, default true).
- Cap: 100 favorites per profile. Folders don't count toward it.

### The Classes folder

- Every profile starts with a folder named "Classes" holding one favorite per class: named after the class (the game's localized class name), colored with the game's class color, description "Class color". The list is built at runtime from the client's own class list and class colors (e.g. `CLASS_SORT_ORDER` / `LOCALIZED_CLASS_NAMES_MALE` / `C_ClassColor.GetClassColor` or `RAID_CLASS_COLORS`), so Retail gets all 13 classes and Forever gets whatever classes it has. No hard-coded list.
- These are ordinary favorites and the folder an ordinary folder: rename, recolor, move, delete freely. They count toward the cap.
- Seeding happens when a profile is new (including the first "Default") and when any profile is reset. It must **not** happen through AceDB defaults, because AceDB re-applies defaults to deleted entries on every load. Recommended: a `seeded` flag in the profile, checked on load and on profile change/reset; seed when it's missing (a reset wipes it). A copied profile copies the source's favorites and flag as-is.

## Window behavior

Layout (chosen from mockups as "Option B"): a title bar with a close button; a search box and a primary button ("Save Current" when docked, "Add" when on its own) along the top; a folder sidebar on the left; the favorites list on the right; a "N / 100" counter at the bottom; a resize grip in the bottom-right corner.

```
┌ Favorite Colors ─────────────────────────────── ✕ ┐
│ [🔍 Search…                    ] [Save Current]   │
│ All       16 │ ■ Mage          3FC7EB   [Copy]   ▲│
│ Unfiled    3 │ ■ Paladin       F48CBA   [Copy]   ░│
│▶Classes   13 │ ■ Warrior       C69B6D   [Copy]   ░│
│ + New folder │ …                                 ▼│
│                                        16 / 100  ◢│
└───────────────────────────────────────────────────┘
```

### Two modes

- **Docked mode**: the game's color picker was opened by something other than the manager (another addon, or a game setting). If `openWithPicker` is on, the manager opens docked to the right of `ColorPickerFrame` whenever the picker shows. Clicking a swatch does nothing that opens a picker. The primary button is "Save Current": it adds the picker's current color (`ColorPickerFrame:GetColorRGB()`) as a new Unfiled favorite (name defaults to its hex code, or the builder may prompt for a name). When the picker closes, the manager closes too if it opened with it.
- **Standalone mode**: opened with `/fcm` while no picker is open. Clicking a favorite's swatch opens the game's picker (`ColorPickerFrame:SetupColorPickerAndShow`) on that color; picking a color recolors the favorite live, and Cancel restores the original. The "Add" button opens the picker to create a new Unfiled favorite (added on Okay, discarded on Cancel). The manager tracks that it opened the picker itself (a flag set before showing it, cleared when it hides), so this picker doesn't trigger docked mode, re-docking, or closing the manager.
- If another addon opens the picker while the manager is open in standalone mode, the manager switches to docked mode (and re-docks). When that picker closes, the manager stays open, where it is, and goes back to standalone mode *(builder's call)*. If `/fcm` is used while another addon's picker is open, the manager opens docked.
- *(Builder's call)* When the manager opens its own picker in standalone mode, Blizzard's `ColorPickerFrame` is never moved (other addons rely on its position). If the manager overlaps the picker, the manager moves itself so it sits to the right of the picker; otherwise it stays put.

### Temporary position & size

- Opening docked: always starts docked to the right of the picker, at the default size.
- Opening standalone: always starts centered on the screen, at the default size.
- While open, the player can drag it anywhere (title bar) and resize it (bottom-right grip, with sensible minimum/maximum bounds). Neither is saved: closing and reopening starts over as above.
- The list scrolls when its rows exceed the visible height; a taller window shows more rows.

### Rows

Each row: swatch, name (with the description below it in smaller, muted text when present), the hex code in a read-only edit box, and a Copy button.

- **Copy**: focuses the row's hex box and highlights its text so Ctrl+C copies it. Pressing Escape or clicking elsewhere clears focus. A short hint ("Press Ctrl+C to copy") may be shown.
- **Edit name/description**: click the name or description to edit it in place (Enter saves, Escape cancels). Name is required (an empty name reverts). Description is one line, optional.
- **Right-click** a row: menu with Rename, Edit Description, Move to Folder (Unfiled + each folder) and Delete. *(Builder's call:)* Rename and Edit Description start the same in-place edit as clicking. They're the way to add a description to a favorite that has none, since an empty description draws nothing to click.
- **Swatch click**: recolors via the game's picker in standalone mode only.

### Folders sidebar

- Entries: All, Unfiled, each user folder (each with its count), and "+ New folder" at the bottom. Clicking one filters the list. The selected entry is highlighted.
- Right-click a user folder: Rename, Delete. Deleting moves its favorites to Unfiled.
- New/renamed folder names must be non-empty; duplicate names are allowed or rejected at the builder's call.
- New favorites are Unfiled. When the selected filter is a user folder, new favorites still go to Unfiled (builder may instead file them into the selected folder, if that's clearly better; note the choice).

### Search

- A search box filters the current folder view by name, description, or hex code (case-insensitive substring; a leading `#` is ignored for hex matches).

### Cap

- At 100 favorites, "Add" and "Save Current" are disabled, with a tooltip explaining the limit. The counter shows "100 / 100".

## Options window (`/fcm options`, `/uwu` cog)

- **Open with the color picker** checkbox (`openWithPicker`, default on).
- Profiles tab (AceDBOptions), last.
- Switching, copying or resetting a profile refreshes the manager if it's open.

## README

Add a "Favorite Colors Manager" section in alphabetical order under "Included Utils", describing: the two modes, copy via Ctrl+C, the 100 cap, folders and the Classes folder, search, temporary move/resize, `/fcm` and `/fcm options`, and profiles.

## Left to the builder

- Exact sizes (default window size, row height, sidebar width, min/max resize bounds) and visual styling (in keeping with the game's own frames).
- Sort order of favorites within a view (e.g. alphabetical by name, or insertion order).
- How "Save Current" names the new favorite (hex as default name, or an inline prompt).
- Whether to split the module into several files.
- How to detect the picker showing/hiding (e.g. hooking `ColorPickerFrame`'s OnShow/OnHide) and how to validate saved data on load.
- Gitignore `.superpowers/` (brainstorm mockups).
