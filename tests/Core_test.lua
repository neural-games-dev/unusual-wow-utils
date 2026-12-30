-- Tests for Core.lua + SuperFrame.lua: custom Material Goth-Punk shell, nav rail,
-- smart-toggle slash routing, and scoped reversible AceGUI skinning (pure Lua, no WoW API).
-- Run from the repo root: lua tests/Core_test.lua

local function MakeRegion(initialTex, objType)
   local r = {
      objType = objType or "Texture",
      shown = true,
      alpha = 1,
      tex = initialTex,
      color = { 1, 1, 1, 1 },
      text = "",
      points = {},
      fontPath = "Fonts\\FRIZQT__.TTF",
      fontSize = 12,
      fontFlags = "",
   }
   function r:GetObjectType() return self.objType end
   function r:GetFont() return self.fontPath, self.fontSize, self.fontFlags end
   function r:SetFont(p, s, fl) self.fontPath, self.fontSize, self.fontFlags = p, s, fl end
   function r:Show() self.shown = true end
   function r:Hide() self.shown = false end
   function r:SetShown(v) self.shown = v and true or false end
   function r:IsShown() return self.shown end
   function r:SetAlpha(a) self.alpha = a end
   function r:GetAlpha() return self.alpha end
   function r:SetPoint(...) table.insert(self.points, { ... }) end
   function r:SetAllPoints() end
   function r:ClearAllPoints() self.points = {} end
   function r:GetNumPoints() return #self.points end
   function r:GetPoint(i) local p = self.points[i]; return p[1], p[2], p[3], p[4], p[5] end
   function r:SetSize() end
   function r:SetWidth() end
   function r:SetHeight() end
   function r:SetJustifyH() end
   function r:SetWordWrap() end
   function r:SetText(t) self.text = t or "" end
   function r:GetText() return self.text end
   function r:SetTexture(t) self.tex = t end
   function r:GetTexture() return self.tex end
   function r:SetTexCoord() end
   function r:SetColorTexture(cr, cg, cb, ca) self.color = { cr, cg, cb, ca or 1 } end
   function r:SetVertexColor(cr, cg, cb, ca) self.color = { cr, cg, cb, ca or 1 } end
   function r:SetTextColor(cr, cg, cb, ca) self.color = { cr, cg, cb, ca or 1 } end
   function r:GetTextColor() return self.color[1], self.color[2], self.color[3], self.color[4] end
   return r
end

local function MakeFrame(kind, name, parent)
   local f = {
      kind = kind,
      name = name,
      parent = parent,
      shown = false,
      width = 100,
      height = 100,
      level = 1,
      strata = "MEDIUM",
      scripts = {},
      hooks = {},
      regions = {},
      children = {},
      fontPath = "Fonts\\FRIZQT__.TTF",
      fontSize = 12,
      fontFlags = "",
   }
   if parent and parent.children then
      table.insert(parent.children, f)
   end
   function f:GetObjectType() return self.kind end
   function f:GetFont() return self.fontPath, self.fontSize, self.fontFlags end
   function f:SetFont(p, s, fl) self.fontPath, self.fontSize, self.fontFlags = p, s, fl end
   function f:GetRegions() return table.unpack(self.regions) end
   function f:GetChildren() return table.unpack(self.children) end
   function f:Show() self.shown = true end
   function f:Hide()
      self.shown = false
      if self.scripts.OnHide then self.scripts.OnHide(self) end
   end
   function f:IsShown() return self.shown end
   function f:GetName() return self.name end
   function f:SetTextColor() end
   function f:SetParent(p) self.parent = p end
   function f:SetPoint() end
   function f:ClearAllPoints() end
   function f:SetAllPoints() end
   function f:SetSize(w, h) self.width, self.height = w, h end
   function f:SetWidth(w) self.width = w end
   function f:SetHeight(h) self.height = h end
   function f:GetWidth() return self.width end
   function f:GetHeight() return self.height end
   function f:SetFrameStrata(s) self.strata = s end
   function f:GetFrameStrata() return self.strata end
   function f:SetFrameLevel(l) self.level = l end
   function f:GetFrameLevel() return self.level end
   function f:SetToplevel(v) self.toplevel = v end
   function f:SetClampedToScreen(v) self.clamped = v end
   function f:SetMovable(v) self.movable = v end
   function f:SetResizable(v) self.resizable = v end
   function f:SetResizeBounds(mw, mh, xw, xh) self.minW, self.minH, self.maxW, self.maxH = mw, mh, xw, xh end
   function f:EnableMouse() end
   function f:EnableMouseWheel() end
   function f:RegisterForDrag() end
   function f:Raise() self.raised = true end
   function f:SetScrollChild(c) self.scrollChild = c end
   function f:SetVerticalScroll(v) self.vScroll = v end
   function f:GetVerticalScroll() return self.vScroll or 0 end
   function f:SetBackdrop(b) self.backdrop = b end
   function f:GetBackdrop() return self.backdrop end
   function f:SetBackdropColor(r, g, b, a) self.backdropColor = { r, g, b, a } end
   function f:GetBackdropColor() local c = self.backdropColor or { 0, 0, 0, 1 }; return c[1], c[2], c[3], c[4] end
   function f:SetBackdropBorderColor(r, g, b, a) self.borderColor = { r, g, b, a } end
   function f:GetBackdropBorderColor() local c = self.borderColor or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] end
   function f:RegisterEvent() end
   function f:UnregisterEvent() end
   function f:SetScript(ev, fn) self.scripts[ev] = fn end
   function f:HookScript(ev, fn)
      self.hooks[ev] = self.hooks[ev] or {}
      table.insert(self.hooks[ev], fn)
   end
   function f:CreateTexture()
      local t = MakeRegion(nil, "Texture")
      table.insert(self.regions, t)
      return t
   end
   function f:CreateFontString()
      local fs = MakeRegion(nil, "FontString")
      table.insert(self.regions, fs)
      return fs
   end
   return f
end

local function Setup(isForever)
   local registeredTables = {}
   local blizAdded = {}
   local statusTables = {}
   local notifications = {}
   local registryCallbacks = {}
   local createdFrames = {}
   local contentChildrenFactory
   local eventFrame
   local spellKnown = not isForever

   UISpecialFrames = {}
   _G.UWU_SuperFrame = nil

   local function GetStatus(appName)
      statusTables[appName] = statusTables[appName] or {}
      return statusTables[appName]
   end

   local dialog = {
      OpenFrames = {},
      opened = {},
   }

   function dialog:SelectGroup(appName, key, subKey)
      local s = GetStatus(appName)
      s.groups = s.groups or {}
      s.groups.selected = key
      s.lastSubKey = subKey
      if subKey ~= nil then
         local k = appName .. ":" .. key
         statusTables[k] = statusTables[k] or {}
         statusTables[k].groups = statusTables[k].groups or {}
         statusTables[k].groups.selected = subKey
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

   function dialog:Open(appName, container, key)
      table.insert(self.opened, { appName = appName, container = container, key = key })
      if container and contentChildrenFactory then
         container:ReleaseChildren()
         for _, child in ipairs(contentChildrenFactory()) do
            table.insert(container.children, child)
         end
      end
   end

   function dialog:FeedGroup() end

   function dialog:Close() end

   function dialog:AddToBlizOptions(appName, title, category, pathKey)
      table.insert(blizAdded, { appName = appName, title = title, category = category, pathKey = pathKey })
   end

   local function MakeContentGroup()
      local f = MakeFrame("Frame")
      local grp = {
         type = "SimpleGroup",
         frame = f,
         children = {},
      }
      function grp:SetWidth(w) self.frame:SetWidth(w) end
      function grp:SetHeight(h) self.frame:SetHeight(h) end
      function grp:DoLayout() self.laidOut = (self.laidOut or 0) + 1 end
      function grp:ReleaseChildren()
         for _, child in ipairs(self.children) do
            if child.OnRelease then
               child:OnRelease()
            end
         end
         self.children = {}
      end
      return grp
   end

   local libs = {
      ["AceGUI-3.0"] = {
         WidgetRegistry = {
            Icon = function()
               return { frame = { SetScript = function() end } }
            end,
         },
         RegisterWidgetType = function() end,
         Create = function(_, wtype)
            if wtype == "SimpleGroup" then
               return MakeContentGroup()
            end
         end,
      },
      ["AceConfig-3.0"] = {
         RegisterOptionsTable = function(_, appName, options)
            registeredTables[appName] = options
         end,
      },
      ["AceConfigRegistry-3.0"] = {
         RegisterCallback = function(_, _, fn)
            table.insert(registryCallbacks, fn)
         end,
         NotifyChange = function(_, appName)
            table.insert(notifications, appName)
            for _, fn in ipairs(registryCallbacks) do
               fn("ConfigTableChange", appName)
            end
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
      GetAddOnMetadata = function(_, field)
         return field == "Version" and "1.0" or "Notes"
      end,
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
   CreateFrame = function(kind, name, parent)
      local f = MakeFrame(kind, name, parent)
      if not eventFrame then
         eventFrame = f
      end
      if name then
         _G[name] = f
      end
      table.insert(createdFrames, f)
      return f
   end
   UnusualWowUtilsDB = nil

   local realPrint = print
   print = function() end
   local UWU = {}
   assert(loadfile("Core.lua"))("UnusualWowUtils", UWU)
   assert(loadfile("SuperFrame.lua"))("UnusualWowUtils", UWU)
   eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "UnusualWowUtils")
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
      setContentChildren = function(fn) contentChildrenFactory = fn end,
   }
end

local T = {}

function T.test_super_frame_shell_and_bliz_options()
   local env = Setup(false)
   assert(env.UWU.THEME and env.UWU.THEME.accent)
   assert(env.registeredTables.UnusualWowUtils.args[env.UWU.MAIN_GROUP_KEY].order == 0)

   -- Blizzard Options gets the standalone main page without wrapping a second tree
   assert(#env.blizAdded == 1)
   assert(env.blizAdded[1].appName == env.UWU.BLIZ_MAIN_APP and env.blizAdded[1].pathKey == nil)

   -- Opening creates UWU_SuperFrame on HIGH strata with resize bounds & UISpecialFrames
   env.UWU:OpenSettings()
   local shell = _G.UWU_SuperFrame
   assert(shell and shell:IsShown())
   assert(shell:GetFrameStrata() == "HIGH" and shell.resizable == true)
   assert(shell.minW == 620 and shell.minH == 520)
   assert(UISpecialFrames[#UISpecialFrames] == "UWU_SuperFrame")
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

   env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")
   assert(#env.blizAdded == 4)
   assert(env.blizAdded[2].pathKey == "ChatTabCycler")
   assert(env.blizAdded[3].pathKey == "Compass")
   assert(env.blizAdded[4].pathKey == "ObviousStatuses")
end

function T.test_smart_toggle_and_slash_uwu()
   local env = Setup(false)
   env.UWU:RegisterModuleOptions("ObviousStatuses", { type = "group", args = {} })
   env.UWU.modules.ObviousStatuses.status = "loaded"

   -- /uwu when closed opens the super frame on the main tab
   SlashCmdList.UNUSUALWOWUTILS("")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedKey() == env.UWU.MAIN_GROUP_KEY)

   -- /os while on main tab switches to ObviousStatuses without closing
   env.UWU:ToggleSettings("ObviousStatuses")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedKey() == "ObviousStatuses")

   -- /os again while focused on ObviousStatuses closes the super frame
   env.UWU:ToggleSettings("ObviousStatuses")
   assert(not env.UWU:IsOptionsOpen())

   -- /os when closed opens directly to ObviousStatuses
   env.UWU:ToggleSettings("ObviousStatuses")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedKey() == "ObviousStatuses")

   -- /uwu while on ObviousStatuses switches back to main tab
   SlashCmdList.UNUSUALWOWUTILS("")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedKey() == env.UWU.MAIN_GROUP_KEY)

   -- /uwu again while on main tab closes it
   SlashCmdList.UNUSUALWOWUTILS("")
   assert(not env.UWU:IsOptionsOpen())
end

function T.test_toggle_settings_with_subtab_switches_then_closes()
   local env = Setup(false)
   env.UWU:RegisterModuleOptions("FavoriteColorsManager", { type = "group", childGroups = "tab", args = {} })
   env.UWU.modules.FavoriteColorsManager.status = "loaded"

   -- /fcm opens FavoriteColorsManager -> favorites
   env.UWU:ToggleSettings("FavoriteColorsManager", "favorites")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedKey() == "FavoriteColorsManager")
   assert(env.UWU.SuperFrame:GetSelectedSubKey() == "favorites")

   -- /fcm help switches to help and never closes
   env.UWU:OpenSettings("FavoriteColorsManager", "help")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedSubKey() == "help")
   env.UWU:OpenSettings("FavoriteColorsManager", "help")
   assert(env.UWU:IsOptionsOpen())

   -- /fcm while on help switches back to favorites instead of closing
   env.UWU:ToggleSettings("FavoriteColorsManager", "favorites")
   assert(env.UWU:IsOptionsOpen())
   assert(env.UWU.SuperFrame:GetSelectedSubKey() == "favorites")

   -- /fcm again while already on favorites closes the super frame
   env.UWU:ToggleSettings("FavoriteColorsManager", "favorites")
   assert(not env.UWU:IsOptionsOpen())
end

function T.test_forever_availability_hides_and_reveals_mbt()
   local env = Setup(true)
   env.UWU:RegisterModuleOptions("MobileBankingTimer", { type = "group", args = {} })
   env.UWU.modules.MobileBankingTimer.status = "loaded"

   env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")
   assert(#env.blizAdded == 1)
   assert(env.UWU.rootOptions.args.MobileBankingTimer.hidden() == true)

   env.setSpellKnown(true)
   env.eventFrame.scripts.OnEvent(env.eventFrame, "SPELLS_CHANGED")
   assert(#env.blizAdded == 2 and env.blizAdded[2].pathKey == "MobileBankingTimer")
   assert(env.UWU.rootOptions.args.MobileBankingTimer.hidden() == false)
end

function T.test_scoped_acegui_skinning_restores_on_release()
   local env = Setup(false)
   local btnFrame = MakeFrame("Button")
   local normalTex = MakeRegion("BlizNormal")
   btnFrame.Left, btnFrame.Middle, btnFrame.Right = MakeRegion(), MakeRegion(), MakeRegion()
   function btnFrame:GetNormalTexture() return normalTex end
   local btnText = btnFrame:CreateFontString()
   btnText:SetText("Reload UI")
   local buttonWidget = { type = "Button", frame = btnFrame, text = btnText }

   local cbFrame = MakeFrame("Button")
   local checkWidget = {
      type = "CheckBox",
      frame = cbFrame,
      checkbg = MakeRegion(),
      check = MakeRegion(),
      highlight = MakeRegion(),
      text = MakeRegion(),
      checked = true,
   }

   local dropHost = MakeFrame("Frame")
   local dropFrame = MakeFrame("Frame", nil, dropHost)
   dropFrame.Left, dropFrame.Middle, dropFrame.Right = MakeRegion(), MakeRegion(), MakeRegion()
   local dropWidget = {
      type = "Dropdown",
      frame = dropHost,
      dropdown = dropFrame,
      label = MakeRegion(),
      text = MakeRegion(),
   }

   local editFrame = MakeFrame("EditBox")
   editFrame.Left, editFrame.Mid, editFrame.Right = MakeRegion(), MakeRegion(), MakeRegion()
   local editHost = MakeFrame("Frame")
   local editLabel = editHost:CreateFontString()
   editFrame:SetParent(editHost)
   table.insert(editHost.children, editFrame)
   local editWidget = {
      type = "EditBox",
      frame = editHost,
      editbox = editFrame,
      label = editLabel,
   }

   -- Custom ObviousStatuses widget types + TabGroup highlight texture clearing
   local osCheck = {
      type = "UWU-FifthWidth-CheckBox",
      frame = MakeFrame("Button"),
      checkbg = MakeRegion(),
      check = MakeRegion(),
      highlight = MakeRegion(),
      text = MakeRegion(nil, "FontString"),
      checked = false,
   }
   local osNudgeFrame = MakeFrame("Button")
   osNudgeFrame.Left, osNudgeFrame.Middle, osNudgeFrame.Right = MakeRegion(), MakeRegion(), MakeRegion()
   local osNudgeBtn = { type = "UWU-LargeTextButton", frame = osNudgeFrame, text = osNudgeFrame:CreateFontString() }

   local tabBtn = MakeFrame("Button")
   tabBtn:Show()
   local tabHl = MakeRegion("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
   local tabFs = tabBtn:CreateFontString()
   function tabBtn:GetHighlightTexture() return tabHl end
   function tabBtn:SetHighlightTexture(tex) tabHl:SetTexture(tex) end
   function tabBtn:GetFontString() return tabFs end
   local tabGroupFrame = MakeFrame("Frame")
   table.insert(tabGroupFrame.children, tabBtn)
   local tabGroup = {
      type = "TabGroup",
      frame = tabGroupFrame,
      border = MakeFrame("Frame"),
      tabs = { tabBtn },
      SelectTab = function() end,
      BuildTabs = function() end,
   }

   env.setContentChildren(function()
      return { buttonWidget, checkWidget, dropWidget, editWidget, osCheck, osNudgeBtn, tabGroup }
   end)

   env.UWU:OpenSettings()
   assert(buttonWidget.uwuSkinned == true and buttonWidget.uwuPrimary == true)
   assert(btnFrame.Left:GetAlpha() == 0 and normalTex:GetAlpha() == 0)
   assert(btnFrame.uwuSurface and btnFrame.uwuSurface.fill:IsShown() == true)
   assert(btnFrame.uwuButtonBg == nil)
   assert(select(2, btnText:GetFont()) == 13)

   -- Re-opening while shown does not double-bump font sizes
   env.UWU:OpenSettings()
   assert(select(2, btnText:GetFont()) == 13)
   assert(select(2, editFrame:GetFont()) == 13)
   assert(select(2, editLabel:GetFont()) == 13)
   assert(select(2, tabFs:GetFont()) == 13)

   assert(checkWidget.uwuSkinned == true)
   assert(checkWidget.checkbg:GetAlpha() == 0 and checkWidget.uwuCheckBox:IsShown() == true)

   assert(dropWidget.uwuSkinned == true and dropFrame.Left:IsShown() == false)
   assert(dropFrame.uwuSurface and dropFrame.uwuSurface.fill:IsShown() == true)
   assert(dropHost.uwuDropBg == nil)

   assert(editWidget.uwuSkinned == true and editFrame.Left:IsShown() == false)
   assert(editFrame.uwuSurface and editFrame.uwuSurface.fill:IsShown() == true)
   assert(editFrame.uwuBg == nil)

   assert(osCheck.uwuSkinned == true and osCheck.uwuCheckBox:IsShown() == true)
   assert(osNudgeBtn.uwuSkinned == true and osNudgeFrame.uwuSurface.fill:IsShown() == true)
   assert(tabGroup.uwuSkinned == true and tabHl:GetTexture() == nil and tabHl:IsShown() == false)

   -- Closing UWU_SuperFrame releases children and restores pooled AceGUI state & font sizes cleanly
   env.UWU.SuperFrame:Close()
   assert(buttonWidget.uwuSkinned == nil and btnFrame.Left:GetAlpha() == 1 and normalTex:GetAlpha() == 1)
   assert(btnFrame.uwuSurface.fill:IsShown() == false)
   assert(select(2, btnText:GetFont()) == 12)
   assert(select(2, editFrame:GetFont()) == 12)
   assert(select(2, editLabel:GetFont()) == 12)
   assert(select(2, tabFs:GetFont()) == 12)
   assert(checkWidget.uwuSkinned == nil and checkWidget.checkbg:GetAlpha() == 1)
   assert(checkWidget.uwuCheckBox:IsShown() == false)
   assert(dropWidget.uwuSkinned == nil and dropFrame.Left:IsShown() == true)
   assert(dropFrame.uwuSurface.fill:IsShown() == false)
   assert(editWidget.uwuSkinned == nil and editFrame.Left:IsShown() == true)
   assert(editFrame.uwuSurface.fill:IsShown() == false)
   assert(osCheck.uwuSkinned == nil and osCheck.uwuCheckBox:IsShown() == false)
   assert(osNudgeBtn.uwuSkinned == nil and osNudgeFrame.uwuSurface.fill:IsShown() == false)
   assert(tabGroup.uwuSkinned == nil and tabHl:GetTexture() == "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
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
