-- Tests for the Favorite Colors Manager's color picker handling (FavoriteColorsManager.lua), run against a
-- fake ColorPickerFrame, a fake manager window & stubbed Ace libraries.
-- Run from the repo root: lua tests/FavoriteColorsManager/Picker_test.lua

-- a frame-like table whose hooked scripts can be fired
local function FakeScripts(object)
   object.scripts = {}
   function object:HookScript(name, fn)
      local old = self.scripts[name]
      self.scripts[name] = old and function(...)
         old(...)
         fn(...)
      end or fn
   end
   function object:Fire(name, ...)
      if self.scripts[name] then
         self.scripts[name](self, ...)
      end
   end
   return object
end

local Store, FCM, Window, Picker

local function Setup()
   -- the options window: Open shows it (reusing its frame), its frame hides when it closes
   OptionsDialog = { OpenFrames = {}, opened = 0, selectCount = 0 }
   function OptionsDialog.SetDefaultSize() end
   function OptionsDialog:SelectGroup(_, group, subGroup)
      self.selectCount = self.selectCount + 1
      self.selected = group
      self.subSelected = subGroup
   end
   function OptionsDialog:Open(appName)
      self.opened = self.opened + 1
      if not self.optionsFrame then
         self.optionsFrame = FakeScripts({
            shown = true,
            IsShown = function(s) return s.shown end,
            GetFrameLevel = function() return 100 end,
            GetRight = function() return 900 end,
         })
      end
      self.optionsFrame.shown = true
      self.OpenFrames[appName] = { frame = self.optionsFrame }
   end
   function OptionsDialog:Close(appName)
      self.OpenFrames[appName] = nil
      self.optionsFrame.shown = false
      self.optionsFrame:Fire("OnHide")
   end
   function OptionsDialog:CloseOptions()
      for appName in pairs(self.OpenFrames) do
         self.OpenFrames[appName] = nil
      end
      self.optionsFrame.shown = false
      self.optionsFrame:Fire("OnHide")
   end

   local UWU = {
      modules = { FavoriteColorsManager = {} },
      AddModuleChunk = function(_, _, chunk)
         chunk()
      end,
      RegisterModuleOptions = function(_, _, moduleOptions)
         OptionsDialog.options = moduleOptions
      end,
      NotifyOptionsChange = function() end,
      GetOptionsFrameWidget = function()
         return OptionsDialog.OpenFrames.UnusualWowUtils
      end,
      IsOptionsOpen = function()
         return OptionsDialog.OpenFrames.UnusualWowUtils ~= nil
      end,
      OpenSettings = function(_, moduleKey, ...)
         local isOpen = OptionsDialog.OpenFrames.UnusualWowUtils ~= nil
         OptionsDialog:SelectGroup("UnusualWowUtils", moduleKey, ...)
         if not isOpen then
            OptionsDialog:Open("UnusualWowUtils")
         end
      end,
      ToggleSettings = function(self, moduleKey, subKey)
         if OptionsDialog.OpenFrames.UnusualWowUtils
            and OptionsDialog.selected == moduleKey
            and OptionsDialog.subSelected == subKey
         then
            OptionsDialog:Close("UnusualWowUtils")
         else
            self:OpenSettings(moduleKey, subKey)
         end
      end,
   }

   -- AceDB: switching swaps the profile table, a reset wipes the current one in place; then it fires the event
   local profile = { openWithPicker = true }
   local database = { profile = profile, callbacks = {} }
   Database = database
   function database.GetCurrentProfile()
      return "Default"
   end
   function database.RegisterCallback(_, event, fn)
      database.callbacks[event] = fn
   end
   function database:SwitchTo(newProfile)
      self.profile = newProfile
      self.callbacks.OnProfileChanged("OnProfileChanged", self)
   end
   function database:Reset()
      for key in pairs(self.profile) do
         self.profile[key] = nil
      end
      self.callbacks.OnProfileReset("OnProfileReset", self)
   end
   local libs = {
      ["AceDB-3.0"] = { New = function() return database end },
      ["AceDBOptions-3.0"] = { GetOptionsTable = function() return {} end },
      ["AceConfigRegistry-3.0"] = { NotifyChange = function() end },
      ["AceConfig-3.0"] = {
         RegisterOptionsTable = function(_, _, options)
            OptionsDialog.options = options
         end,
      },
      ["AceConfigDialog-3.0"] = OptionsDialog,
   }
   LibStub = function(name)
      return libs[name]
   end
   GetNumClasses = function()
      return 1
   end
   GetClassInfo = function()
      return "Mage", "MAGE", 8
   end
   RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
   hooksecurefunc = function(object, name, fn)
      local original = object[name]
      object[name] = function(...)
         local results = { original(...) }
         fn(...)
         return (table.unpack or unpack)(results)
      end
   end

   -- the game's picker: hiding UIParent fires OnHide/OnShow while IsShown() stays true
   Picker = FakeScripts({ shown = false, r = 1, g = 1, b = 1 })
   function Picker:IsShown()
      return self.shown
   end
   -- like the real one, it listens for clicks outside itself only while shown (its own OnShow/OnHide run
   -- before hooked scripts)
   UIParent = { GetRight = function() return 1600 end }
   Picker.events = {}
   Picker.strata = "DIALOG"
   Picker.level = 10
   Picker.points = { { "CENTER", UIParent, "CENTER", 0, 0 } }
   function Picker:RegisterEvent(event)
      self.events[event] = true
   end
   function Picker:UnregisterEvent(event)
      self.events[event] = nil
   end
   function Picker:GetFrameStrata()
      return self.strata
   end
   function Picker:SetFrameStrata(strata)
      self.strata = strata
   end
   function Picker:GetFrameLevel()
      return self.level
   end
   function Picker:SetFrameLevel(level)
      self.level = level
   end
   function Picker:GetNumPoints()
      return #self.points
   end
   function Picker:GetPoint(i)
      local pt = self.points[i]
      return pt[1], pt[2], pt[3], pt[4], pt[5]
   end
   function Picker:ClearAllPoints()
      self.points = {}
   end
   function Picker:SetPoint(...)
      table.insert(self.points, { ... })
   end
   function Picker:GetWidth()
      return 360
   end
   function Picker:Show()
      if not self.shown then
         self.shown = true
         self:RegisterEvent("GLOBAL_MOUSE_DOWN")
         self:Fire("OnShow")
      end
   end
   function Picker:Hide()
      if self.shown then
         self.shown = false
         self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
         self:Fire("OnHide")
      end
   end
   -- a mouse-down anywhere outside the picker cancels & closes it
   function Picker:ClickOutside()
      if self.events.GLOBAL_MOUSE_DOWN and self.shown then
         if self.info and self.info.cancelFunc then
            self.info.cancelFunc({ r = self.info.r, g = self.info.g, b = self.info.b })
         end
         self:Hide()
      end
   end
   function Picker:SetupColorPickerAndShow(info)
      self.info = info
      self.r, self.g, self.b = info.r, info.g, info.b
      self:Show()
   end
   function Picker:GetColorRGB()
      return self.r, self.g, self.b
   end
   function Picker:PickColor(r, g, b)
      self.r, self.g, self.b = r, g, b
      self.info.swatchFunc()
   end
   function Picker:ClickCancel()
      self.info.cancelFunc({ r = self.info.r, g = self.info.g, b = self.info.b })
      self:Hide()
   end
   local okayButton = FakeScripts({})
   function okayButton:Click()
      self:Fire("PreClick")
      Picker:Hide()
      self:Fire("OnClick")
   end
   Picker.Footer = { OkayButton = okayButton }
   ColorPickerFrame = Picker

   UWU_TEST = UWU
   assert(loadfile("Modules/FavoriteColorsManager/Store.lua"))("UnusualWowUtils", UWU)

   -- the manager UI, reduced to the embedded Favorites tab + docked floating window state
   Window = { dockedShown = false, embeddedShown = false }
   function Window.OpenDocked(anchor, placeOnLeft)
      Window.dockedShown = true
      Window.dockedPlaceOnLeft = placeOnLeft or false
   end
   function Window.SyncDockedPlacement(_, placeOnLeft)
      Window.dockedPlaceOnLeft = placeOnLeft or false
   end
   function Window.CloseDocked()
      Window.dockedShown = false
   end
   function Window.IsDockedShown()
      return Window.dockedShown
   end
   function Window.IsEmbeddedShown()
      return Window.embeddedShown
   end
   function Window.IsShown()
      return Window.dockedShown or Window.embeddedShown
   end
   function Window.GetMode()
      if Window.dockedShown then
         return "docked"
      elseif Window.embeddedShown then
         return "standalone"
      end
      return nil
   end
   function Window.Refresh() end
   Window.pauses = 0
   function Window.PausePickerClickAway()
      Window.pauses = Window.pauses + 1
   end
   function Window.ResumePickerClickAway()
      Window.pauses = Window.pauses - 1
   end
   function Window.ResetFilter() end
   Window.popupsClosed = 0
   function Window.ClosePopups()
      Window.popupsClosed = Window.popupsClosed + 1
   end
   function Window.ShowFavorite() end
   function Window.StartEdit() end
   UWU.FCM.Window = Window

   assert(loadfile("Modules/FavoriteColorsManager/FavoriteColorsManager.lua"))("UnusualWowUtils", UWU)
   Store, FCM = UWU.FCM.Store, UWU.FCM
end

local function OpenEmbeddedManager()
   OptionsDialog:Open("UnusualWowUtils")
   OptionsDialog:SelectGroup("UnusualWowUtils", "FavoriteColorsManager", "favorites")
   Window.embeddedShown = true
end

local function Favorites()
   return FCM.GetProfile().favorites
end

-- an Ace color option: AceGUI hides the picker before setting it up again
local function OpenAceColorOption()
   Picker:Hide()
   Picker:SetupColorPickerAndShow({ r = 1, g = 0, b = 0, swatchFunc = function() end, cancelFunc = function() end })
end

local T = {}

function T.test_okay_adds_the_picked_color()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   Picker.Footer.OkayButton:Click()
   assert(#Favorites() == 2 and Favorites()[2].hex == "000000")
end

function T.test_cancel_adds_nothing()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   Picker:ClickCancel()
   assert(#Favorites() == 1)
end

function T.test_ace_style_hide_then_setup_drops_a_pending_add()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   OpenAceColorOption()
   assert(#Favorites() == 1, "the unfinished Add was saved")
   assert(Window.IsDockedShown() and Window.GetMode() == "docked")
end

function T.test_ace_style_hide_then_setup_undoes_a_pending_recolor()
   Setup()
   OpenEmbeddedManager()
   local mage = Favorites()[1]
   local original = mage.hex
   Window.onSwatchClick(mage)
   Picker:PickColor(0, 0, 0)
   assert(mage.hex == "000000")
   OpenAceColorOption()
   assert(mage.hex == original, "the unfinished recolor was kept")
end

function T.test_hiding_the_ui_keeps_the_own_picker_action()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   Picker:Fire("OnHide") -- Alt+Z: UIParent hides, the picker is still "shown"
   Picker:Fire("OnShow")
   assert(#Favorites() == 1 and Window.GetMode() == "standalone", "the UI hide was treated as a close")
   Picker.Footer.OkayButton:Click()
   assert(#Favorites() == 2)
end

function T.test_hiding_the_ui_keeps_a_docked_manager_open()
   Setup()
   OpenAceColorOption()
   assert(Window.IsDockedShown() and Window.GetMode() == "docked")
   Picker:Fire("OnHide")
   Picker:Fire("OnShow")
   assert(Window.IsDockedShown() and Window.GetMode() == "docked")
   Picker:Hide()
   assert(not Window.IsDockedShown(), "closing the other picker should close the docked window")
end

function T.test_own_picker_stays_open_on_outside_clicks_and_docks_beside_super_frame()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   assert(Picker:GetFrameStrata() == "FULLSCREEN_DIALOG")
   assert(Picker.points[1][1] == "TOPLEFT" and Picker.points[1][3] == "TOPRIGHT")
   Picker:PickColor(0, 0, 0)
   Picker:ClickOutside() -- e.g. on the manager, or the world
   assert(Picker:IsShown(), "an outside click closed the manager's own picker")
   Picker.Footer.OkayButton:Click()
   assert(#Favorites() == 2)
   assert(Picker:GetFrameStrata() == "DIALOG")
   assert(Picker.points[1][1] == "CENTER")
end

function T.test_other_picker_still_closes_on_outside_clicks()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   Picker.Footer.OkayButton:Click()
   OpenAceColorOption() -- after the manager's own picker was used
   Picker:ClickOutside()
   assert(not Picker:IsShown())
end

function T.test_another_addon_taking_the_own_picker_restores_outside_clicks()
   Setup()
   OpenEmbeddedManager()
   Window.onPrimaryClick()
   -- another addon re-sets up the picker while it's shown (no hide, no new OnShow)
   Picker:SetupColorPickerAndShow({ r = 1, g = 0, b = 0, swatchFunc = function() end, cancelFunc = function() end })
   assert(Picker:GetFrameStrata() == "DIALOG")
   Picker:ClickOutside()
   assert(not Picker:IsShown())
end

function T.test_options_button_opens_options_and_pauses_click_away_until_closed()
   Setup()
   local sentinel = { r = 1, g = 0, b = 0 }
   local orig = { sentinel.r, sentinel.g, sentinel.b }
   Picker:SetupColorPickerAndShow({
      r = sentinel.r,
      g = sentinel.g,
      b = sentinel.b,
      swatchFunc = function()
         sentinel.r, sentinel.g, sentinel.b = Picker:GetColorRGB()
      end,
      cancelFunc = function()
         sentinel.r, sentinel.g, sentinel.b = orig[1], orig[2], orig[3]
      end,
   })
   Window.onOptionsClick()
   Window.onOptionsClick() -- a second click while it's open pauses only once
   assert(OptionsDialog.opened == 1 and OptionsDialog.selectCount == 2 and Window.pauses == 1)
   assert(OptionsDialog.selected == "FavoriteColorsManager")
   assert(Picker:IsShown() and Window.IsShown())

   -- Changing color and clicking Cancel after the cog click still reaches the source setting
   Picker:PickColor(0, 0.5, 1)
   assert(sentinel.r == 0 and sentinel.g == 0.5 and sentinel.b == 1)
   Picker:ClickCancel()
   assert(sentinel.r == 1 and sentinel.g == 0 and sentinel.b == 0)

   OptionsDialog:CloseOptions()
   assert(Window.pauses == 0)
   Window.onOptionsClick() -- the reused options frame is only hooked once
   OptionsDialog:CloseOptions()
   assert(Window.pauses == 0)
end

function T.test_module_picker_from_super_frame_docks_beside_shell_and_pauses_click_away()
   Setup()
   OptionsDialog:Open("UnusualWowUtils")
   OptionsDialog:SelectGroup("UnusualWowUtils", "CooldownBarGlobal")

   -- Opening a module's color picker while the super frame is open docks beside it & pauses click-away
   UWU_TEST.openingModulePicker = true
   OpenAceColorOption()
   UWU_TEST.openingModulePicker = false
   assert(Picker:GetFrameStrata() == "FULLSCREEN_DIALOG")
   assert(Picker.points[1][1] == "TOPLEFT" and Picker.points[1][3] == "TOPRIGHT")
   assert(Window.IsDockedShown() and Window.pauses == 1 and not Window.dockedPlaceOnLeft)

   -- Closing the super frame while the picker is still open restores picker placement & resumes click-away
   OptionsDialog:CloseOptions()
   assert(Window.pauses == 0)
   assert(Picker:GetFrameStrata() == "DIALOG")
   assert(Picker.points[1][1] == "CENTER")
   assert(Window.IsDockedShown())
   Picker:Hide()
   assert(not Window.IsDockedShown())

   -- Opening a module's color picker near the right edge docks both picker & FCM on the left side
   OptionsDialog:Open("UnusualWowUtils")
   OptionsDialog.optionsFrame.GetRight = function() return 1500 end
   UWU_TEST.openingModulePicker = true
   OpenAceColorOption()
   UWU_TEST.openingModulePicker = false
   assert(Picker.points[1][1] == "TOPRIGHT" and Picker.points[1][3] == "TOPLEFT")
   assert(Window.dockedPlaceOnLeft == true and Window.pauses == 1)

   -- Closing the picker before closing the super frame balances pauseCount back to 0
   Picker:Hide()
   assert(Window.pauses == 0 and not Window.IsDockedShown())
end

function T.test_slash_commands_and_tab_order()
   Setup()
   local tabs = OptionsDialog.options.args
   assert(tabs.general.order == 1 and tabs.favorites.order == 2 and tabs.help.order == 3 and tabs.profile.order == -2)
   assert(tabs.favorites.args.manager.dialogControl == "UWU-FCMManager")

   SlashCmdList = {}
   strtrim = function(text)
      return (text:gsub("^%s+", ""):gsub("%s+$", ""))
   end
   local printed = {}
   local realPrint = print
   print = function(msg) table.insert(printed, msg) end
   UWU_TEST.modules.FavoriteColorsManager.OnAvailable()

   -- /fcm opens FavoriteColorsManager -> favorites, and toggles closed on repeat
   SlashCmdList.UWUFAVORITECOLORSMANAGER("")
   assert(OptionsDialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(OptionsDialog.selected == "FavoriteColorsManager" and OptionsDialog.subSelected == "favorites")
   SlashCmdList.UWUFAVORITECOLORSMANAGER("")
   assert(OptionsDialog.OpenFrames.UnusualWowUtils == nil)

   -- /fcm options is removed and prints the usage hint
   SlashCmdList.UWUFAVORITECOLORSMANAGER("options")
   assert(OptionsDialog.OpenFrames.UnusualWowUtils == nil)
   assert(printed[#printed]:find("Use /fcm to open the manager, or /fcm help.", 1, true))

   -- /fcm help always opens on Help, never toggles closed
   SlashCmdList.UWUFAVORITECOLORSMANAGER(" HELP ")
   assert(OptionsDialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(OptionsDialog.selected == "FavoriteColorsManager" and OptionsDialog.subSelected == "help")
   SlashCmdList.UWUFAVORITECOLORSMANAGER("help")
   assert(OptionsDialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(OptionsDialog.selected == "FavoriteColorsManager" and OptionsDialog.subSelected == "help")
   print = realPrint
end

function T.test_profile_name_for_the_title()
   Setup()
   assert(FCM.GetProfileName() == "Default")
end

function T.test_recoloring_another_favorite_undoes_the_unfinished_recolor()
   Setup()
   OpenEmbeddedManager()
   local mage = Favorites()[1]
   local original = mage.hex
   local other = Store.AddFavorite(FCM.GetProfile(), "112233", "Other")
   Window.onSwatchClick(mage)
   Picker:PickColor(0, 0, 0)
   Window.onSwatchClick(other) -- the picker stays open, now on the other favorite
   assert(mage.hex == original, "the first recolor was kept without Okay")
   Picker:PickColor(1, 1, 1)
   Picker:ClickCancel()
   assert(other.hex == "112233" and mage.hex == original)
end

function T.test_recoloring_the_same_favorite_again_keeps_its_real_original()
   Setup()
   OpenEmbeddedManager()
   local mage = Favorites()[1]
   local original = mage.hex
   Window.onSwatchClick(mage)
   Picker:PickColor(0, 0, 0)
   Window.onSwatchClick(mage)
   Picker:PickColor(1, 1, 1)
   Picker:ClickCancel()
   assert(mage.hex == original, "Cancel put back the half-picked color")
end

function T.test_profile_switch_undoes_the_recolor_in_its_own_profile()
   Setup()
   OpenEmbeddedManager()
   local profileA = FCM.GetProfile()
   local mageA = profileA.favorites[1]
   local original = mageA.hex
   Window.onSwatchClick(mageA)
   Picker:PickColor(0, 0, 0)
   Database:SwitchTo({}) -- a new profile, seeded with the same Classes (same ids)
   local mageB = FCM.GetProfile().favorites[1]
   assert(mageA.hex == original, "the old profile kept the unfinished recolor")
   assert(mageB.hex == original, "the new profile was recolored")
   assert(not Picker:IsShown(), "the picker stayed open on a favorite that isn't shown any more")
   Picker:SetupColorPickerAndShow({ r = 1, g = 1, b = 1, swatchFunc = function() end, cancelFunc = function() end })
   Picker:ClickCancel()
   assert(mageB.hex == original and mageA.hex == original)
end

function T.test_profile_reset_drops_the_recolor_without_writing_it_back()
   Setup()
   OpenEmbeddedManager()
   local mage = Favorites()[1]
   local classColor = mage.hex
   Store.UpdateFavorite(FCM.GetProfile(), mage.id, { hex = "ABCDEF" })
   Window.onSwatchClick(mage)
   Picker:PickColor(0, 0, 0)
   Database:Reset() -- wiped and seeded again: the same ids, back to the class colors
   local stillShown = Picker:IsShown()
   if stillShown then
      Picker:ClickCancel() -- would write the old color back
   end
   assert(Favorites()[1].hex == classColor, "the old color was written into the reset profile")
   assert(not stillShown, "the picker stayed open")
end

function T.test_profile_changes_close_the_managers_popups()
   Setup()
   OpenEmbeddedManager()
   Database:SwitchTo({})
   assert(Window.popupsClosed == 1, "a delete or folder popup stayed open across a profile switch")
   Database:Reset()
   assert(Window.popupsClosed == 2)
end

function T.test_picker_closing_closes_docked_window_while_embedded_stays_open()
   Setup()
   OpenEmbeddedManager()
   OpenAceColorOption() -- opens the separate docked window beside the picker
   assert(Window.IsDockedShown() and Window.IsEmbeddedShown())
   Picker:ClickCancel()
   assert(not Window.IsDockedShown() and Window.IsEmbeddedShown() and Window.GetMode() == "standalone")
end

local failed, names = 0, {}
for name in pairs(T) do
   names[#names + 1] = name
end
table.sort(names)
for _, name in ipairs(names) do
   local ok, err = pcall(T[name])
   if not ok then
      failed = failed + 1
      print("FAIL " .. name .. ": " .. tostring(err))
   end
end
print(("%d passed, %d failed"):format(#names - failed, failed))
os.exit(failed == 0 and 0 or 1)
