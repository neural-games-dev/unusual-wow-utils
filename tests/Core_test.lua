-- Tests for Core.lua's consolidated super frame, vertical tabs & slash routing (pure Lua, no WoW API).
-- Run from the repo root: lua tests/Core_test.lua

local function Setup(isForever)
   local registeredTables = {}
   local blizAdded = {}
   local statusTables = {}
   local notifications = {}
   local openFrames = {}
   local eventFrame
   local spellKnown = not isForever

   local function GetStatus(appName)
      statusTables[appName] = statusTables[appName] or {}
      return statusTables[appName]
   end

   local dialog = {
      OpenFrames = openFrames,
      openedCount = 0,
      closedCount = 0,
   }

   function dialog:SetDefaultSize(appName, w, h)
      local s = GetStatus(appName)
      s.width, s.height = w, h
   end

   function dialog:SelectGroup(appName, key, subKey)
      local s = GetStatus(appName)
      s.groups = s.groups or {}
      s.groups.selected = key
      s.lastSubKey = subKey
      if subKey ~= nil then
         statusTables[appName .. ":" .. key] = statusTables[appName .. ":" .. key] or {}
         local sub = statusTables[appName .. ":" .. key]
         sub.groups = sub.groups or {}
         sub.groups.selected = subKey
      end
   end

   function dialog:GetStatusTable(appName, path)
      if path and path[1] then
         local k = appName .. ":" .. path[1]
         statusTables[k] = statusTables[k] or {}
         return statusTables[k]
      end
      return GetStatus(appName)
   end

   function dialog:Open(appName)
      self.openedCount = self.openedCount + 1
      local widget = {
         frame = {
            strata = "FULLSCREEN_DIALOG",
            hooks = {},
            GetRegions = function() return {} end,
            GetFrameLevel = function() return 100 end,
            GetFrameStrata = function(self) return self.strata end,
            SetFrameStrata = function(self, s) self.strata = s end,
            SetBackdropColor = function() end,
            SetBackdropBorderColor = function() end,
            HookScript = function(self, name, fn)
               self.hooks[name] = self.hooks[name] or {}
               table.insert(self.hooks[name], fn)
            end,
         },
         titletext = {
            GetText = function() return "Unusual WoW Utils" end,
            SetAlpha = function() end,
         },
         EnableResize = function(self, enabled)
            self.resizable = enabled
         end,
      }
      openFrames[appName] = widget
   end

   function dialog:FeedGroup() end

   function dialog:Close(appName)
      self.closedCount = self.closedCount + 1
      local widget = openFrames[appName]
      openFrames[appName] = nil
      if widget and widget.frame.hooks.OnHide then
         for _, fn in ipairs(widget.frame.hooks.OnHide) do
            fn(widget.frame)
         end
      end
   end

   function dialog:AddToBlizOptions(appName, title, category, pathKey)
      table.insert(blizAdded, { appName = appName, title = title, category = category, pathKey = pathKey })
   end

   local libs = {
      ["AceGUI-3.0"] = {
         WidgetRegistry = {
            Icon = function()
               return { frame = { SetScript = function() end } }
            end,
         },
         RegisterWidgetType = function() end,
      },
      ["AceConfig-3.0"] = {
         RegisterOptionsTable = function(_, appName, options)
            registeredTables[appName] = options
         end,
      },
      ["AceConfigRegistry-3.0"] = {
         NotifyChange = function(_, appName)
            table.insert(notifications, appName)
         end,
      },
      ["AceConfigDialog-3.0"] = dialog,
   }

   LibStub = function(name)
      return libs[name]
   end

   GetBuildInfo = function()
      return "12.0.1", "0", "date", isForever and 16001 or 120100
   end
   WOW_PROJECT_ID = 1
   WOW_PROJECT_CAMELOT = nil
   C_AddOns = {
      GetAddOnMetadata = function() return "Notes" end,
      IsAddOnLoaded = function() return false end,
   }
   IsPlayerSpell = function(id)
      return id == 83958 and spellKnown
   end
   ReloadUI = function() end
   SlashCmdList = {}
   strtrim = function(text)
      return (text:gsub("^%s+", ""):gsub("%s+$", ""))
   end
   geterrorhandler = function()
      return error
   end
   xpcall = function(fn)
      return true, fn()
   end
   hooksecurefunc = function(tbl, name, hookFn)
      local orig = tbl[name]
      tbl[name] = function(...)
         local res = { orig(...) }
         hookFn(...)
         return table.unpack(res)
      end
   end
   CreateFrame = function()
      eventFrame = {
         events = {},
         RegisterEvent = function(self, ev) self.events[ev] = true end,
         UnregisterEvent = function(self, ev) self.events[ev] = nil end,
         SetScript = function(self, name, fn) self[name] = fn end,
      }
      return eventFrame
   end
   UnusualWowUtilsDB = nil

   local realPrint = print
   print = function() end
   local UWU = {}
   assert(loadfile("Core.lua"))("UnusualWowUtils", UWU)
   eventFrame:OnEvent("ADDON_LOADED", "UnusualWowUtils")
   print = realPrint

   return {
      UWU = UWU,
      dialog = dialog,
      registeredTables = registeredTables,
      blizAdded = blizAdded,
      statusTables = statusTables,
      notifications = notifications,
      eventFrame = eventFrame,
      setSpellKnown = function(known) spellKnown = known end,
   }
end

local T = {}

function T.test_super_frame_tree_and_bliz_options()
   local env = Setup(false)
   local root = env.registeredTables.UnusualWowUtils
   assert(root and root.childGroups == "tree")
   assert(root.args[env.UWU.MAIN_GROUP_KEY].order == 0)

   local status = env.statusTables.UnusualWowUtils
   assert(status.width == env.UWU.SUPER_WIDTH and status.height == env.UWU.SUPER_HEIGHT)
   assert(status.groups.treewidth == env.UWU.TREE_WIDTH)
   assert(status.groups.treesizable == false)

   -- Blizzard Options gets the standalone main page without wrapping a second tree
   assert(#env.blizAdded == 1)
   assert(env.blizAdded[1].appName == env.UWU.BLIZ_MAIN_APP and env.blizAdded[1].pathKey == nil)
end

function T.test_module_registration_order_and_bliz_subcategories()
   local env = Setup(false)
   env.UWU:RegisterModuleOptions("ObviousStatuses", { type = "group", name = "UwU: OS", args = {} })
   env.UWU:RegisterModuleOptions("Compass", { type = "group", name = "UwU: Compass", args = {} })
   env.UWU:RegisterModuleOptions("ChatTabCycler", { type = "group", name = "UwU: Chat", args = {} })

   local args = env.UWU.rootOptions.args
   assert(args.ObviousStatuses.name == "Obvious Statuses")
   assert(args.Compass.name == "Compass")
   assert(args.ChatTabCycler.name == "Chat Tab Cycler")
   assert(args.modules.order < args.ChatTabCycler.order)
   assert(args.ChatTabCycler.order < args.Compass.order)
   assert(args.Compass.order < args.ObviousStatuses.order)

   env.eventFrame:OnEvent("PLAYER_LOGIN")
   -- 1 main Bliz entry + 3 loaded modules with options
   assert(#env.blizAdded == 4)
   assert(env.blizAdded[2].pathKey == "ChatTabCycler")
   assert(env.blizAdded[3].pathKey == "Compass")
   assert(env.blizAdded[4].pathKey == "ObviousStatuses")
end

function T.test_smart_toggle_and_slash_uwu()
   local env = Setup(false)
   env.UWU:RegisterModuleOptions("ObviousStatuses", { type = "group", args = {} })
   env.UWU:RegisterModuleOptions("Compass", { type = "group", args = {} })

   -- /uwu when closed opens the super frame on the main tab at HIGH strata
   SlashCmdList.UNUSUALWOWUTILS("")
   local openWidget = env.dialog.OpenFrames.UnusualWowUtils
   assert(openWidget ~= nil)
   assert(openWidget.resizable == false)
   assert(openWidget.frame:GetFrameStrata() == "HIGH")
   assert(env.statusTables.UnusualWowUtils.groups.selected == env.UWU.MAIN_GROUP_KEY)

   -- /os while on main tab switches to ObviousStatuses without closing
   env.UWU:ToggleSettings("ObviousStatuses")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(env.statusTables.UnusualWowUtils.groups.selected == "ObviousStatuses")
   assert(env.dialog.closedCount == 0)

   -- /os again while already focused on ObviousStatuses closes the super frame and restores strata
   env.UWU:ToggleSettings("ObviousStatuses")
   assert(env.dialog.OpenFrames.UnusualWowUtils == nil)
   assert(openWidget.frame:GetFrameStrata() == "FULLSCREEN_DIALOG")
   assert(env.dialog.closedCount == 1)

   -- /os when closed opens directly to ObviousStatuses
   env.UWU:ToggleSettings("ObviousStatuses")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(env.statusTables.UnusualWowUtils.groups.selected == "ObviousStatuses")

   -- /uwu while on ObviousStatuses switches back to main tab
   SlashCmdList.UNUSUALWOWUTILS("")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(env.statusTables.UnusualWowUtils.groups.selected == env.UWU.MAIN_GROUP_KEY)

   -- /uwu again while on main tab closes it
   SlashCmdList.UNUSUALWOWUTILS("")
   assert(env.dialog.OpenFrames.UnusualWowUtils == nil)
   assert(env.dialog.closedCount == 2)
end

function T.test_open_settings_forwards_subtabs_and_never_closes()
   local env = Setup(false)
   env.UWU:RegisterModuleOptions("FavoriteColorsManager", { type = "group", childGroups = "tab", args = {} })

   env.UWU:OpenSettings("FavoriteColorsManager", "help")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(env.statusTables.UnusualWowUtils.groups.selected == "FavoriteColorsManager")
   assert(env.statusTables.UnusualWowUtils.lastSubKey == "help")

   -- Repeat OpenSettings keeps it open
   env.UWU:OpenSettings("FavoriteColorsManager", "help")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil and env.dialog.closedCount == 0)
end

function T.test_toggle_settings_with_subtab_switches_then_closes()
   local env = Setup(false)
   env.UWU:RegisterModuleOptions("FavoriteColorsManager", { type = "group", childGroups = "tab", args = {} })

   -- Opening via /fcm focuses FavoriteColorsManager -> favorites
   env.UWU:ToggleSettings("FavoriteColorsManager", "favorites")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(env.statusTables.UnusualWowUtils.groups.selected == "FavoriteColorsManager")
   assert(env.statusTables["UnusualWowUtils:FavoriteColorsManager"].groups.selected == "favorites")

   -- If another sub-tab is active, ToggleSettings switches to favorites instead of closing
   env.UWU:OpenSettings("FavoriteColorsManager", "general")
   env.UWU:ToggleSettings("FavoriteColorsManager", "favorites")
   assert(env.dialog.OpenFrames.UnusualWowUtils ~= nil and env.dialog.closedCount == 0)
   assert(env.statusTables["UnusualWowUtils:FavoriteColorsManager"].groups.selected == "favorites")

   -- Calling ToggleSettings again while already on favorites closes the super frame
   env.UWU:ToggleSettings("FavoriteColorsManager", "favorites")
   assert(env.dialog.OpenFrames.UnusualWowUtils == nil and env.dialog.closedCount == 1)
end

function T.test_forever_availability_hides_and_reveals_mbt()
   local env = Setup(true)
   env.UWU:RegisterModuleOptions("MobileBankingTimer", { type = "group", args = {} })

   env.eventFrame:OnEvent("PLAYER_LOGIN")
   assert(#env.blizAdded == 1) -- only main page, spell 83958 not known yet
   assert(env.UWU.rootOptions.args.MobileBankingTimer.hidden() == true)

   env.setSpellKnown(true)
   env.eventFrame:OnEvent("SPELLS_CHANGED")
   assert(#env.blizAdded == 2 and env.blizAdded[2].pathKey == "MobileBankingTimer")
   assert(env.UWU.rootOptions.args.MobileBankingTimer.hidden() == false)
end

local passed, failed = 0, 0
for name, fn in pairs(T) do
   local ok, err = pcall(fn)
   if ok then
      passed = passed + 1
   else
      failed = failed + 1
      print("FAIL: " .. name .. ": " .. tostring(err))
   end
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
   os.exit(1)
end
