# Programmatic Chat Tabs (Create, Save & Restore)

## Overview & Module Placement

This feature will be implemented into the existing **`ChatTabCycler`** module (`Modules/ChatTabCycler/ChatTabCycler.lua`). Because adding programmatic chat tab creation, saving, and restoration expands the module well beyond cycling/jumping between tabs, **`ChatTabCycler` will likely need to be renamed** (e.g., to something like *Chat Tabs Manager* or *Chat Tab Manager*) when this feature is built—along with updating its module key/registration in `Core.lua`, `UnusualWowUtils.toc`, `Bindings.xml` / `Bindings_Camelot.xml`, `SavedVariables`, and `README.md`.

---

## How the WoW Addon API Supports It

The WoW client exposes Blizzard's `FloatingChatFrame` (`FCF_*`) and `GetChatWindow*` / `SetChatWindow*` APIs, allowing an addon to programmatically create, inspect, serialize, and restore chat tabs up to `NUM_CHAT_WINDOWS` (10 total chat frames).

### 1. Creating & Configuring Tabs

- **Create a new docked tab:** `FCF_OpenNewWindow(name)` creates a new chat tab and returns its `ChatFrameN`.
- **Close / reset tabs:**
  - `FCF_Close(chatFrame)` closes a custom tab (`ChatFrame3`–`ChatFrame10`).
  - `FCF_ResetChatWindows()` resets all chat windows back to Blizzard defaults.
- **Docking & tab order:**
  - `FCF_DockFrame(chatFrame, index)` docks a window into `GENERAL_CHAT_DOCK` at the target slot.
  - `FCF_UnDockFrame(chatFrame)` detaches a window into a floating frame.
- **Appearance & state:**
  - `FCF_SetWindowName(chatFrame, name)`
  - `FCF_SetChatWindowFontSize(nil, chatFrame, size)`
  - `FCF_SetWindowColor(chatFrame, r, g, b)` and `FCF_SetWindowAlpha(chatFrame, alpha)`
  - `FCF_SetLocked(chatFrame, locked)` and `FCF_SetUninteractable(chatFrame, uninteractable)`
  - `FCF_SavePositionAndDimensions(chatFrame)` (persists frame placement/size for floating windows)
- **Message groups & channels:**
  - `ChatFrame_RemoveAllMessageGroups(chatFrame)` / `ChatFrame_AddMessageGroup(chatFrame, group)`
  - `ChatFrame_RemoveAllChannels(chatFrame)` / `ChatFrame_AddChannel(chatFrame, channelName)`

---

### 2. Saving a Chat Tab Layout

An addon cannot write directly to `chat-cache.txt`, so layouts are saved into a `SavedVariables` table (account-wide or profile-based, optionally with export/import strings). Calling `FCF_*` / `SetChatWindow*` also updates WoW's built-in cache/server sync automatically.

To snapshot the current layout, iterate `1..NUM_CHAT_WINDOWS` and capture `GENERAL_CHAT_DOCK`:

- **Window metadata & visuals:**
  - `local name, fontSize, r, g, b, alpha, shown, locked, docked, uninteractable = GetChatWindowInfo(index)`
- **Subscribed message types:**
  - `GetChatWindowMessages(index)` returns all message groups enabled on that window.
- **Subscribed channels:**
  - `GetChatWindowChannels(index)` returns channel names/indices enabled on that window.
- **Position & size (for floating/undocked windows):**
  - `GetChatWindowSavedPosition(index)`
  - `GetChatWindowSavedDimensions(index)`
- **Dock order:**
  - `FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)` (or `GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES`) records the left-to-right tab order.

---

### 3. Restoring a Saved Layout

A typical restore flow:

1. Guard against combat (`InCombatLockdown()`).
2. Reset or clear existing custom windows (`FCF_ResetChatWindows()`, or close existing custom tabs `ChatFrame3`–`ChatFrame10` with `FCF_Close`).
3. Recreate each saved tab beyond `ChatFrame1` / `ChatFrame2` using `FCF_OpenNewWindow(tab.name)` (or configure `ChatFrame1` / `ChatFrame2` directly).
4. Reapply name, font size, background color/alpha, locked/uninteractable flags, dock order (`FCF_DockFrame` / `FCF_UnDockFrame`), and saved position/dimensions (`FCF_SavePositionAndDimensions`).
5. Clear and re-add message groups (`ChatFrame_RemoveAllMessageGroups` + `ChatFrame_AddMessageGroup`) and channels (`ChatFrame_RemoveAllChannels` + `ChatFrame_AddChannel`).

---

## Implementation Caveats & Edge Cases

- **10-window cap (`NUM_CHAT_WINDOWS = 10`):** Total chat frames cannot exceed 10 across General, Combat Log, and custom/floating tabs.
- **`ChatFrame1` and `ChatFrame2` are special:** `ChatFrame1` (General) cannot be closed, and `ChatFrame2` (Combat Log) is managed specially by `Blizzard_CombatLog` and shouldn't be closed or recreated via `FCF_OpenNewWindow`.
- **Login / server-sync timing:** On Retail, Blizzard applies server-synced chat settings during startup (`UPDATE_CHAT_WINDOWS`). Restoring too early during login can be overwritten by Blizzard's own load—restores should either wait until after `UPDATE_CHAT_WINDOWS` / `PLAYER_ENTERING_WORLD` settles or run explicitly on user action (e.g., slash command / profile apply button).
- **Asynchronous channel joins:** `ChatFrame_AddChannel(chatFrame, channelName)` only works for channels the character has joined. Zone and custom channels often finish joining asynchronously after login, so channel subscriptions may need a retry/listener on `CHAT_MSG_CHANNEL_NOTICE` (or `CHANNEL_UI_UPDATE`).
- **Combat lockdown:** Creating, docking, or moving Blizzard chat frames should be blocked or deferred while `InCombatLockdown()` is true.
- **Retail vs. WoW Forever:** Both clients provide the core `FCF_*` and `GetChatWindow*`/`SetChatWindow*` APIs, though minor helper signatures (e.g., `FCF_DockFrame`, channel-join timing, and local `chat-cache.txt` vs. Retail server sync) should be tested against both clients if the feature targets both.
