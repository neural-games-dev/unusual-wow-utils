-- Core.lua
-- Module registry & enable/disable settings for the utils bundled into Unusual WoW Utils.
--
-- Each module's files call `UWU:AddModuleChunk(key, fn)` instead of running at load time.
-- Once our SavedVariables are available (ADDON_LOADED), the chunks of every enabled module
-- are run in TOC order. Toggling a module takes effect after a UI reload.

local addonName, UWU = ...

UWU.modules = {}
UWU.moduleOrder = {}

-- Our category in Options > AddOns. Each loaded util with options (`mod.options`) gets
-- a page under it, added by ShowAvailableModules in the same order as the /uwu settings page.
UWU.SETTINGS_CATEGORY = "Unusual WoW Utils"
UWU.MAIN_GROUP_KEY = "modules"
UWU.BLIZ_MAIN_APP = addonName .. "Bliz"
UWU.SUPER_WIDTH = 720
UWU.SUPER_HEIGHT = 670
UWU.TREE_WIDTH = 215

-- WoW Forever runs the retail client & API with its own interface numbers (16000+), so it's told apart by those.
-- Its WOW_PROJECT_CAMELOT is checked too, in case a later build changes the numbering.
local INTERFACE_VERSION = select(4, GetBuildInfo())
UWU.IS_FOREVER = (INTERFACE_VERSION >= 16000 and INTERFACE_VERSION < 20000)
   or (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)

local function Print(msg)
   print("|cFF33ff99Unusual WoW Utils:|r " .. msg)
end

-- `key` is also the name of the standalone addon the module originally came from
function UWU:RegisterModule(key, info)
   info.key = key
   info.chunks = {}
   info.status = "pending"
   self.modules[key] = info
   table.insert(self.moduleOrder, key)
end

function UWU:AddModuleChunk(key, chunk)
   table.insert(self.modules[key].chunks, chunk)
end

-- A `retailOnly` module needs something WoW Forever doesn't have, so there it never loads & is left out of
-- every list, as if it didn't exist. Fixed for the session, so it's safe to check before login.
function UWU:IsModuleSupported(key)
   return not (self.IS_FOREVER and self.modules[key].retailOnly)
end

-- A supported module can also have an `isAvailable` function, for things only known once the character has
-- logged in (e.g. its spells). Hidden while it returns false. Only check this after PLAYER_LOGIN.
function UWU:IsModuleAvailable(key)
   local mod = self.modules[key]
   return self:IsModuleSupported(key) and (not mod.isAvailable or mod.isAvailable())
end

-- supported module keys sorted alphabetically by title (independent of the load order)
function UWU:GetSortedModuleKeys()
   local sortedKeys = {}
   for _, key in ipairs(self.moduleOrder) do
      if self:IsModuleSupported(key) then
         table.insert(sortedKeys, key)
      end
   end
   table.sort(sortedKeys, function(a, b)
      return self.modules[a].title < self.modules[b].title
   end)
   return sortedKeys
end

function UWU:IsModuleEnabled(key)
   return self.db.modules[key] ~= false -- every module is enabled by default
end

function UWU:LoadModule(key)
   local mod = self.modules[key]

   if not self:IsModuleEnabled(key) then
      mod.status = "disabled"
      return
   end

   -- running both copies would clash (same Ace addon names, globals & frames)
   if C_AddOns.IsAddOnLoaded(key) then
      mod.status = "standalone"
      Print(mod.title .. ' was skipped because the standalone "' .. key .. '" addon is loaded. Disable one of them.')
      return
   end

   for _, chunk in ipairs(mod.chunks) do
      if not xpcall(chunk, geterrorhandler()) then
         mod.status = "error"
         return
      end
   end

   mod.status = "loaded"
end

--## ==========================================================================
--## MODULES (keep these in the same order as the TOC)
--## ==========================================================================
UWU:RegisterModule("CombatInterfaceManager", {
   title = "Combat Interface Manager",
   desc = "Hides & restores UI elements (chat, minimap, quest tracker) and can switch your saved camera view when you enter & leave combat or mount & dismount.",
   slashCommands = { "/cim" },
   commandHelp = { -- listed by /uwu help
      { "/cim", "Open or close the options window" },
      { "/cim debug", "Toggle debug logging" },
   },
})

UWU:RegisterModule("Compass", {
   title = "Compass",
   desc = "A flight HUD that rotates to show the direction you're facing.",
   slashCommands = { "/compass" },
   commandHelp = {
      { "/compass", "Open or close the options window" },
      { "/compass toggle", "Show or hide the compass" },
      { "/compass show", "Show the compass" },
      { "/compass hide", "Hide the compass" },
      { "/compass reset", "Move the compass back to the center of the screen" },
   },
})

UWU:RegisterModule("CooldownBarGlobal", {
   title = "Cooldown Bar Global",
   desc = "A customizable bar to visually track the global cooldown.",
   slashCommands = { "/cbg" },
   commandHelp = {
      { "/cbg", "Open or close the options window" },
      { "/cbg move", "Toggle 'Move' mode (keeps the bar visible so you can drag it)" },
   },
})

UWU:RegisterModule("MobileBankingTimer", {
   title = "Mobile Banking Timer",
   desc = "A countdown of how long your Mobile Banking guild chest has left, shown from when the cast finishes.",
   slashCommands = { "/mbt" },
   commandHelp = {
      { "/mbt", "Open or close the options window" },
      { "/mbt move", "Toggle the preview (keeps the timer visible so you can drag it)" },
      { "/mbt test", "Run the timer for 10 seconds" },
      { "/mbt reset", "Move the timer back to its default spot" },
   },
   -- it's unknown whether WoW Forever has the Mobile Banking guild perk, so there it's only shown to characters
   -- who know the spell
   isAvailable = function()
      return not UWU.IS_FOREVER or IsPlayerSpell(83958)
   end,
})

UWU:RegisterModule("ObviousStatuses", {
   title = "Obvious Statuses",
   desc = UWU.IS_FOREVER -- WoW Forever has no flying or Zidormi, so only the combat & location statuses are shown there
      and "Shows whether you're in combat and whether you're inside or outside, plus whether your target is in range of a spell."
      or "Shows your flight, combat, Zidormi phase (past or present) and inside/outside states as a stack of rectangles, plus whether your target is in range of a spell.",
   slashCommands = { "/os" },
   commandHelp = {
      { "/os", "Open or close the options window" },
      { "/os debug", "List this zone's map IDs and your buffs (for setting up the phase status)" },
   },
})

UWU:RegisterModule("QuestLogCounter", {
   title = "Quest Log Counter",
   desc = "Displays a draggable counter showing how many quests you have in your log.",
   slashCommands = { "/qlc" },
   commandHelp = {
      { "/qlc", "Open or close the options window" },
      { "/qlc show", "Show the counter" },
      { "/qlc hide", "Hide the counter" },
      { "/qlc reset", "Move the counter back to its location after dragging it" },
   },
})

-- Display names for the bindings in Bindings.xml. They're defined here, not in the modules, so
-- they show in Key Bindings even while a module is disabled. Each util's prefix doubles as the
-- Key Bindings search term for its /uwu key button.
BINDING_HEADER_UNUSUALWOWUTILS = "Unusual WoW Utils" -- the Key Bindings category for all of our bindings
local AUTO_DUNGEON_QUEUE_BINDING_PREFIX = "AutoDungeonQueue"
-- WoW Forever has no Dungeon Finder queue, so there ADQ lists you in Looking for Group instead.
-- One binding joins & leaves the queue (or lists & delists you).
BINDING_NAME_AUTODUNGEONQUEUE_QUEUE = AUTO_DUNGEON_QUEUE_BINDING_PREFIX
   .. (UWU.IS_FOREVER and ": List/Delist" or ": Join/Leave Queue")
BINDING_NAME_AUTODUNGEONQUEUE_CLEAR = AUTO_DUNGEON_QUEUE_BINDING_PREFIX .. ": Clear Saved Roles"
local CHAT_TAB_CYCLER_BINDING_PREFIX = "ChatTabCycler"
BINDING_NAME_CHATTABCYCLER_NEXT = CHAT_TAB_CYCLER_BINDING_PREFIX .. ": Go To Next"
BINDING_NAME_CHATTABCYCLER_PREV = CHAT_TAB_CYCLER_BINDING_PREFIX .. ": Go To Prev"
for index = 1, 10 do -- CHATTABCYCLER_TAB1-10, the docked tabs from left to right
   _G["BINDING_NAME_CHATTABCYCLER_TAB" .. index] = CHAT_TAB_CYCLER_BINDING_PREFIX .. ": Go To Tab " .. index
end
BINDING_NAME_COMPASS_TOGGLE = "Compass: Toggle Visibility"

local KEY_BINDINGS_ICON = "Interface\\Icons\\INV_Misc_Key_03"

-- Opens the game's Key Bindings with `searchText` prefilled in the Settings search box.
-- Used by the /uwu key buttons, which never grey out since bindings exist even while a module is disabled.
local function OpenKeyBindings(searchText)
   LibStub("AceConfigDialog-3.0"):Close(addonName)
   Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID)

   -- prefill the Settings search (next frame, once the panel has finished opening)
   C_Timer.After(0, function()
      local searchBox = SettingsPanel and SettingsPanel.SearchBox
      if not searchBox then
         return
      end

      searchBox:SetText(searchText)
      -- SetText reports a non-user change; run the handler as if it was typed
      local onTextChanged = searchBox:GetScript("OnTextChanged")
      if onTextChanged then
         onTextChanged(searchBox, true)
      end
   end)
end

local function OpenAutoDungeonQueueKeyBindings()
   OpenKeyBindings(AUTO_DUNGEON_QUEUE_BINDING_PREFIX)
end

-- WoW Forever has no Dungeon Finder queue, so there ADQ lists you in Looking for Group instead, with an options
-- window for which dungeons to list for
if UWU.IS_FOREVER then
   UWU:RegisterModule("AutoDungeonQueue", {
      title = "Auto Dungeon Queue",
      desc = "Lists you in Looking for Group for dungeons with your last selected roles via a keybind or slash command.",
      slashCommands = { "/adq" },
      commandHelp = {
         { "/adq", "Open or close the options window" },
         { "/adq join", "List yourself in Looking for Group with your saved roles" },
         { "/adq leave", "Remove your Looking for Group listing" },
         { "/adq save <tank||healer||DPS>", "Save the given role(s)" },
         { "/adq save", "Save the roles ticked in Looking for Group" },
         { "/adq roles", "Show your saved roles" },
         { "/adq clear", "Clear your saved roles" },
         { "/adq help", "List the ADQ commands" },
      },
      openKeyBindings = OpenAutoDungeonQueueKeyBindings, -- for the Key Bindings button on its options page
   })
else
   UWU:RegisterModule("AutoDungeonQueue", {
      title = "Auto Dungeon Queue",
      desc = "Joins (or leaves) the dungeon queue with your last selected roles via a keybind or slash command.",
      slashCommands = { "/adq" },
      commandHelp = {
         { "/adq", "Open or close the Dungeon Finder" },
         { "/adq join", "Join the dungeon queue with your saved roles (opens the Dungeon Finder if none are saved)" },
         { "/adq leave", "Leave the dungeon queue" },
         { "/adq save <tank||healer||DPS>", "Save the given role(s)" },
         { "/adq save", "Save the roles ticked in the Dungeon Finder" },
         { "/adq roles", "Show your saved roles" },
         { "/adq clear", "Clear your saved roles" },
         { "/adq help", "List the ADQ commands" },
      },
      -- key icon shortcut on the /uwu main tab opens Key Bindings directly
      configIcon = KEY_BINDINGS_ICON,
      configWord = "Keybinds", -- the button's hover tooltip
      openConfig = OpenAutoDungeonQueueKeyBindings,
      openKeyBindings = OpenAutoDungeonQueueKeyBindings,
   })
end

UWU:RegisterModule("ChatTabCycler", {
   title = "Chat Tab Cycler",
   desc = "Keybinds to cycle your chat tabs forward AND backward, or go straight to one.",
   -- key icon shortcut on the /uwu main tab opens Key Bindings directly
   configIcon = KEY_BINDINGS_ICON,
   configWord = "Keybinds",
   openConfig = function()
      OpenKeyBindings(CHAT_TAB_CYCLER_BINDING_PREFIX)
   end,
})

UWU:RegisterModule("FavoriteColorsManager", {
   title = "Favorite Colors Manager",
   desc = "Keeps up to 100 favorite colors, named & foldered, beside the game's color picker so you can copy their hex codes.",
   slashCommands = { "/fcm" },
   commandHelp = {
      { "/fcm", "Open or close the Favorites tab" },
      { "/fcm help", "Show how to use the manager (the Help sub-tab)" },
   },
})

--## ==========================================================================
--## SETTINGS WINDOW & SLASH COMMAND
--## ==========================================================================
local STATUS_TEXT = {
   loaded = "|cFF00FF00Running|r",
   disabled = "|cFFfd4a4aDisabled|r",
   standalone = "|cFFfa8200Skipped (standalone addon is loaded)|r",
   error = "|cFFff0000Failed to load (see Lua errors)|r",
   pending = "|cFFb0b0b0Not loaded|r",
}

-- An Ace "Icon" button that, on hover, shows its option's `arg` (one word) as a small tooltip to
-- its right, vertically centered on the icon, instead of Ace's usual tooltip above it.
local ICON_BUTTON_WIDGET = "UWU-IconButton"

do
   local AceGUI = LibStub("AceGUI-3.0")

   local function IconButton_OnEnter(frame)
      local option = frame.obj:GetUserData("option")
      local word = option and option.arg

      if word then
         GameTooltip:SetOwner(frame, "ANCHOR_NONE")
         GameTooltip:ClearAllPoints()
         GameTooltip:SetPoint("LEFT", frame.obj.image, "RIGHT", 4, 0)
         GameTooltip:SetText(word, 1, 1, 1)
         GameTooltip:Show()
      end
   end

   AceGUI:RegisterWidgetType(ICON_BUTTON_WIDGET, function()
      local widget = AceGUI.WidgetRegistry["Icon"]() -- a regular Ace Icon button...
      widget.type = ICON_BUTTON_WIDGET -- ...pooled under our own type when released
      widget.frame:SetScript("OnEnter", IconButton_OnEnter)
      widget.frame:SetScript("OnLeave", GameTooltip_Hide)
      return widget
   end, 1)
end

function UWU:RegisterSettings()
   local args = {
      tagline = {
         type = "description",
         name = C_AddOns.GetAddOnMetadata(addonName, "Notes") .. "\n\n", -- the TOC's "Notes"
         fontSize = "medium",
         order = 0,
      },
      intro = {
         type = "description",
         name = "Toggle individual items on or off.\n\n",
         order = 1,
      },
      reloadNote = {
         type = "description",
         name = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:0|t Reload the UI for your toggle changes to take effect.\n\n\n", -- extra spacing before the toggles
         order = 2,
      },
      reloadSpacer = {
         type = "description",
         name = " ",
         order = 999,
      },
      reload = {
         type = "execute",
         name = "Reload UI",
         func = ReloadUI,
         order = 1000,
      },
   }

   for i, key in ipairs(self:GetSortedModuleKeys()) do
      local mod = self.modules[key]
      mod.treeOrder = 10 + i

      -- only drawn after login, so it's safe to check here
      local function IsUnavailable()
         return not self:IsModuleAvailable(key)
      end

      args[key] = {
         type = "toggle",
         name = mod.title,
         hidden = IsUnavailable,
         desc = function()
            local text = mod.desc .. "\n\nCurrent session: " .. STATUS_TEXT[mod.status]

            if mod.slashCommands then
               local label = #mod.slashCommands > 1 and "Slash commands: " or "Slash command: "
               text = text .. "\n" .. label .. "|cFFbada55" .. table.concat(mod.slashCommands, ", ") .. "|r"
            end

            return text
         end,
         get = function()
            return self:IsModuleEnabled(key)
         end,
         set = function(_, value)
            self.db.modules[key] = value
            Print(mod.title .. " will be " .. (value and "enabled" or "disabled") .. " after you /reload.")
         end,
         width = 2, -- leaves room for the cog on the same row
         order = 10 + i * 2,
      }

      -- button to the right of the toggle: switches to the module's vertical tab,
      -- or runs a module-specific icon & action (`configIcon` / `openConfig`, e.g. Keybinds)
      args[key .. "Config"] = {
         type = "execute",
         name = "",
         dialogControl = ICON_BUTTON_WIDGET, -- shows `arg` as a one-word tooltip to its right
         arg = mod.configWord or "Options",
         image = mod.configIcon or "Interface\\Buttons\\UI-OptionsButton",
         imageWidth = 16,
         imageHeight = 16,
         func = function()
            if mod.openConfig then
               mod.openConfig()
            else
               self:OpenSettings(key)
            end
         end,
         disabled = function()
            -- an options page only exists once its module has loaded
            return not mod.openConfig and mod.status ~= "loaded"
         end,
         hidden = IsUnavailable,
         width = 0.2,
         order = 10 + i * 2 + 1,
      }
   end

   local mainGroup = {
      type = "group",
      name = "Unusual WoW Utils",
      order = 0,
      args = args,
   }

   self.rootOptions = {
      type = "group",
      name = "Unusual WoW Utils",
      childGroups = "tree",
      args = {
         [self.MAIN_GROUP_KEY] = mainGroup,
      },
   }

   local aceConfig = LibStub("AceConfig-3.0")
   local dialog = LibStub("AceConfigDialog-3.0")

   aceConfig:RegisterOptionsTable(addonName, self.rootOptions)
   dialog:SetDefaultSize(addonName, self.SUPER_WIDTH, self.SUPER_HEIGHT)

   local status = dialog:GetStatusTable(addonName)
   status.groups = status.groups or {}
   status.groups.treewidth = self.TREE_WIDTH
   status.groups.treesizable = false

   -- Options > AddOns keeps its single-page main entry without nesting a second tree inside Blizzard's panel
   aceConfig:RegisterOptionsTable(self.BLIZ_MAIN_APP, mainGroup)
   dialog:AddToBlizOptions(self.BLIZ_MAIN_APP, UWU.SETTINGS_CATEGORY)
end

-- Attaches a module's AceConfig group table into the unified super frame's left tree.
-- Safe to call at chunk load time or later inside AceAddon OnInitialize.
function UWU:RegisterModuleOptions(key, moduleOptions)
   local mod = self.modules[key]
   moduleOptions.name = mod.title
   moduleOptions.order = mod.treeOrder
   if mod.isAvailable then
      moduleOptions.hidden = function()
         return not self:IsModuleAvailable(key)
      end
   end

   mod.options = moduleOptions
   if self.rootOptions then
      self.rootOptions.args[key] = moduleOptions
      self:NotifyOptionsChange()
   end
end

function UWU:NotifyOptionsChange()
   local registry = LibStub("AceConfigRegistry-3.0")
   registry:NotifyChange(addonName)
   registry:NotifyChange(self.BLIZ_MAIN_APP)
end

function UWU:GetOptionsFrameWidget()
   return LibStub("AceConfigDialog-3.0").OpenFrames[addonName]
end

function UWU:IsOptionsOpen()
   return self:GetOptionsFrameWidget() ~= nil
end

function UWU:OpenSettings(moduleKey, ...)
   local dialog = LibStub("AceConfigDialog-3.0")
   local targetKey = moduleKey or self.MAIN_GROUP_KEY
   local isOpen = dialog.OpenFrames[addonName] ~= nil

   dialog:SelectGroup(addonName, targetKey, ...)
   if not isOpen then
      dialog:Open(addonName)
   end
end

function UWU:ToggleSettings(moduleKey, ...)
   local dialog = LibStub("AceConfigDialog-3.0")
   local targetKey = moduleKey or self.MAIN_GROUP_KEY
   local status = dialog:GetStatusTable(addonName)
   local currentKey = status.groups and status.groups.selected
   local subKey = select(1, ...)
   local matchesSub = true

   if subKey ~= nil then
      local subStatus = dialog:GetStatusTable(addonName, { targetKey })
      matchesSub = (subStatus.groups and subStatus.groups.selected) == subKey
   end

   if dialog.OpenFrames[addonName] and currentKey == targetKey and matchesSub and select("#", ...) <= 1 then
      dialog:Close(addonName)
   else
      self:OpenSettings(targetKey, ...)
   end
end

-- Once a loaded util is available (see IsModuleAvailable), this adds its page under our category
-- in Options > AddOns, if it registered options, and runs its `OnAvailable` (set by the util).
-- The pages are added in the /uwu page's order, since the game lists them in the order they're
-- added. A util may register its options table later (e.g. in its Ace OnInitialize); Ace only
-- needs it once the page is shown. Runs at login & whenever spells change, so a util that only
-- becomes available later (e.g. a perk being learned) shows up then, at the end of the list.
-- A page can't be removed again, so one that stops being available keeps its page until a reload.
function UWU:ShowAvailableModules()
   local changed = false

   for _, key in ipairs(self:GetSortedModuleKeys()) do
      local mod = self.modules[key]

      if mod.status == "loaded" and not mod.shown and self:IsModuleAvailable(key) then
         -- a failed page is reported without stopping the other utils, and is tried again next time
         local registered = not mod.options or xpcall(function()
            LibStub("AceConfigDialog-3.0"):AddToBlizOptions(addonName, mod.title, UWU.SETTINGS_CATEGORY, key)
         end, geterrorhandler())

         if registered then
            mod.shown = true
            changed = true

            if mod.OnAvailable then
               xpcall(mod.OnAvailable, geterrorhandler())
            end
         end
      end
   end

   if changed and self.rootOptions then
      self:NotifyOptionsChange()
   end
end

local COMMAND_COLOR = "|cFFbada55"
local UTIL_TITLE_COLOR = "|cFF00ffff"

local function PrintCommand(command, description)
   print("  " .. COMMAND_COLOR .. command .. "|r - " .. description)
end

function UWU:PrintHelp()
   Print("Commands")
   PrintCommand("/uwu", "Open or close the settings window")
   PrintCommand("/uwu help", "List the commands for UwU and all of its utils")

   for _, key in ipairs(self:GetSortedModuleKeys()) do
      local mod = self.modules[key]
      local status = mod.status == "loaded" and "" or " (" .. STATUS_TEXT[mod.status] .. ")"

      if self:IsModuleAvailable(key) then
         print(UTIL_TITLE_COLOR .. mod.title .. "|r" .. status)

         if mod.commandHelp then
            for _, entry in ipairs(mod.commandHelp) do
               PrintCommand(entry[1], entry[2])
            end
         else
            print("  |cFFb0b0b0No slash commands (keybinds only)|r")
         end
      end
   end
end

SLASH_UNUSUALWOWUTILS1 = "/uwu"
SlashCmdList["UNUSUALWOWUTILS"] = function(msg)
   local command = string.lower(strtrim(msg or ""))

   if command == "help" then
      UWU:PrintHelp()
      return
   elseif command ~= "" then
      Print('"' .. command .. '" is an unknown command. Type /uwu help for the list.')
      return
   end

   UWU:ToggleSettings()
end

-- Windows that can't be resized, however they're opened (/uwu or any module slash command).
-- Ace turns resizing back on whenever it reuses this pooled window for anything else.
local FIXED_SIZE_WINDOWS = {
   [addonName] = true,
}

-- WoW Forever's own windows (e.g. the color picker) have a bronze dialog border, but Ace draws its windows
-- with older textures that stay grey there. So on Forever, our window gets the game's border & title plate
-- (the color picker's templates & border layout) while it's open. Ace reuses its windows for other
-- options (and other addons), so its own look is put back when it closes.
local ACE_HEADER_TEXTURE = 131080 -- Interface\DialogFrame\UI-DialogBox-Header, Ace's title plate

local function IsOurWindow(appName)
   return appName == addonName
end

local function UsesForeverDialogLook()
   local GetTemplateInfo = C_XMLUtil and C_XMLUtil.GetTemplateInfo
   return UWU.IS_FOREVER and GetTemplateInfo ~= nil
      and GetTemplateInfo("DialogBorderTemplate") ~= nil and GetTemplateInfo("DialogHeaderTemplate") ~= nil
end

-- shows or hides Ace's own border, background & title plate (the window itself stays)
local function SetAceLookShown(widget, shown)
   local frame = widget.frame
   local alpha = shown and 1 or 0
   frame:SetBackdropColor(0, 0, 0, alpha) -- Ace's colors
   frame:SetBackdropBorderColor(1, 1, 1, alpha)
   for _, region in ipairs({ frame:GetRegions() }) do
      if region:IsObjectType("Texture") and region:GetTexture() == ACE_HEADER_TEXTURE then
         region:SetAlpha(alpha)
      end
   end
   widget.titletext:SetAlpha(alpha)
end

local function RestoreAceLook(frame)
   local look = frame.uwuForeverLook
   if look and look:IsShown() then
      look:Hide()
      SetAceLookShown(frame.obj, true)
   end
end

local function ApplyForeverDialogLook(widget)
   local frame = widget.frame
   local look = frame.uwuForeverLook

   -- made once per Ace window, then reused whenever that window shows one of ours
   if not look then
      look = CreateFrame("Frame", nil, frame)
      look:SetAllPoints()
      look.layoutType = ColorPickerFrame.layoutType -- read by the border as it's made, as the picker's is
      look.Border = CreateFrame("Frame", nil, look, "DialogBorderTemplate")
      if look.Border:GetNumPoints() == 0 then
         look.Border:SetAllPoints()
      end
      look.Header = CreateFrame("Frame", nil, look, "DialogHeaderTemplate")
      if look.Header:GetNumPoints() == 0 then
         look.Header:SetPoint("TOP", 0, 12)
      end
      frame.uwuForeverLook = look
      frame:HookScript("OnHide", RestoreAceLook)
   end

   -- under the window's contents (which sit a level above the window), with the title plate on top
   local level = frame:GetFrameLevel()
   look:SetFrameLevel(level)
   look.Border:SetFrameLevel(level)
   look.Header:SetFrameLevel(level + 5)

   local title = widget.titletext:GetText() or ""
   if look.Header.Setup then
      look.Header:Setup(title)
   else
      look.Header.Text:SetText(title)
   end

   look:Show()
   SetAceLookShown(widget, false)
end

local function SetWidgetStrata(widget, strata)
   if widget.frame and widget.frame.SetFrameStrata then
      widget.frame:SetFrameStrata(strata)
   end
   if widget.children then
      for _, child in ipairs(widget.children) do
         SetWidgetStrata(child, strata)
      end
   end
end

local function RestoreFrameStrata(frame)
   if frame.uwuPrevStrata then
      if frame.obj then
         SetWidgetStrata(frame.obj, frame.uwuPrevStrata)
      else
         frame:SetFrameStrata(frame.uwuPrevStrata)
      end
      frame.uwuPrevStrata = nil
   end
end

local aceConfigDialog = LibStub("AceConfigDialog-3.0")

hooksecurefunc(aceConfigDialog, "Open", function(dialog, appName, container)
   local widget = not container and dialog.OpenFrames[appName]
   if not widget then
      return
   end

   if FIXED_SIZE_WINDOWS[appName] then
      widget:EnableResize(false)
   end

   if IsOurWindow(appName) then
      if UsesForeverDialogLook() then
         ApplyForeverDialogLook(widget)
      end

      -- Lower our super frame from Ace's FULLSCREEN_DIALOG to HIGH so Blizzard context menus
      -- (MenuUtil), StaticPopups, ColorPickerFrame, and Ace dropdowns render above it.
      local frame = widget.frame
      if frame.SetFrameStrata and frame:GetFrameStrata() ~= "HIGH" then
         frame.uwuPrevStrata = frame:GetFrameStrata()
         SetWidgetStrata(widget, "HIGH")
         if not frame.uwuStrataHooked then
            frame.uwuStrataHooked = true
            frame:HookScript("OnHide", RestoreFrameStrata)
         end
      end
   end
end)

-- Switching tree tabs or sub-tabs creates/acquires AceGUI containers that default to FULLSCREEN_DIALOG;
-- re-apply HIGH across the fed container subtree so all children inherit HIGH too.
if aceConfigDialog.FeedGroup then
   hooksecurefunc(aceConfigDialog, "FeedGroup", function(dialog, appName, _, container, rootframe)
      if appName == addonName and rootframe and rootframe == dialog.OpenFrames[addonName] and container then
         SetWidgetStrata(container, "HIGH")
      end
   end)
end

--## ==========================================================================
--## START UP
--## ==========================================================================
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, loadedAddonName)
   -- the character's spells are known from login on, so each util's availability can be checked
   if event == "PLAYER_LOGIN" then
      self:UnregisterEvent("PLAYER_LOGIN")
      self:RegisterEvent("SPELLS_CHANGED")
      UWU:ShowAvailableModules()
      return
   elseif event == "SPELLS_CHANGED" then
      UWU:ShowAvailableModules()
      return
   end

   if loadedAddonName ~= addonName then
      return
   end

   self:UnregisterEvent("ADDON_LOADED")
   self:RegisterEvent("PLAYER_LOGIN")

   UnusualWowUtilsDB = UnusualWowUtilsDB or {}
   UnusualWowUtilsDB.modules = UnusualWowUtilsDB.modules or {}
   UWU.db = UnusualWowUtilsDB

   -- printed before the modules load, so their own startup lines show as sub-items under it
   Print("Loaded! Type |cFFbada55/uwu help|r for more info.")

   UWU:RegisterSettings() -- its module statuses are only read when the window is drawn

   for _, key in ipairs(UWU.moduleOrder) do
      if UWU:IsModuleSupported(key) then
         UWU:LoadModule(key)
      end
   end
   -- the running utils get their settings pages at login (ShowAvailableModules)
end)
