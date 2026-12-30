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
      self.optionsFrame = self.optionsFrame or FakeScripts({})
      self.OpenFrames[appName] = { frame = self.optionsFrame }
   end
   function OptionsDialog:Close(appName)
      self.OpenFrames[appName] = nil
      self.optionsFrame:Fire("OnHide")
   end
   function OptionsDialog:CloseOptions()
      for appName in pairs(self.OpenFrames) do
         self.OpenFrames[appName] = nil
      end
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
      ToggleSettings = function(self, moduleKey, ...)
         if OptionsDialog.OpenFrames.UnusualWowUtils and OptionsDialog.selected == moduleKey and select("#", ...) == 0 then
            OptionsDialog:Close("UnusualWowUtils")
         else
            self:OpenSettings(moduleKey, ...)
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
   Picker.events = {}
   function Picker:RegisterEvent(event)
      self.events[event] = true
   end
   function Picker:UnregisterEvent(event)
      self.events[event] = nil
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

   -- the manager window, reduced to the state FavoriteColorsManager.lua drives
   Window = { shown = false }
   function Window.Open(mode)
      Window.shown, Window.mode = true, mode
   end
   function Window.Close()
      Window.shown, Window.mode = false, nil
   end
   function Window.IsShown()
      return Window.shown
   end
   function Window.GetMode()
      return Window.mode
   end
   function Window.SetMode(mode)
      Window.mode = mode
   end
   function Window.Undock()
      Window.undocked = true
      if Window.shown then
         Window.mode = "standalone"
      end
   end
   function Window.GetFrame() end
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
   FCM.ToggleManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   Picker.Footer.OkayButton:Click()
   assert(#Favorites() == 2 and Favorites()[2].hex == "000000")
end

function T.test_cancel_adds_nothing()
   Setup()
   FCM.ToggleManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   Picker:ClickCancel()
   assert(#Favorites() == 1)
end

function T.test_ace_style_hide_then_setup_drops_a_pending_add()
   Setup()
   FCM.ToggleManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   OpenAceColorOption()
   assert(#Favorites() == 1, "the unfinished Add was saved")
   assert(Window.GetMode() == "docked")
end

function T.test_ace_style_hide_then_setup_undoes_a_pending_recolor()
   Setup()
   FCM.ToggleManager()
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
   FCM.ToggleManager()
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
   assert(Window.IsShown() and Window.GetMode() == "docked")
   Picker:Fire("OnHide")
   Picker:Fire("OnShow")
   assert(Window.IsShown() and Window.GetMode() == "docked")
end

function T.test_own_picker_stays_open_on_outside_clicks()
   Setup()
   FCM.ToggleManager()
   Window.onPrimaryClick()
   Picker:PickColor(0, 0, 0)
   Picker:ClickOutside() -- e.g. on the manager, or the world
   assert(Picker:IsShown(), "an outside click closed the manager's own picker")
   Picker.Footer.OkayButton:Click()
   assert(#Favorites() == 2)
end

function T.test_other_picker_still_closes_on_outside_clicks()
   Setup()
   FCM.ToggleManager()
   Window.onPrimaryClick()
   Picker.Footer.OkayButton:Click()
   OpenAceColorOption() -- after the manager's own picker was used
   Picker:ClickOutside()
   assert(not Picker:IsShown())
end

function T.test_another_addon_taking_the_own_picker_restores_outside_clicks()
   Setup()
   FCM.ToggleManager()
   Window.onPrimaryClick()
   -- another addon re-sets up the picker while it's shown (no hide, no new OnShow)
   Picker:SetupColorPickerAndShow({ r = 1, g = 0, b = 0, swatchFunc = function() end, cancelFunc = function() end })
   Picker:ClickOutside()
   assert(not Picker:IsShown())
end

function T.test_options_button_opens_options_and_pauses_click_away_until_closed()
   Setup()
   OpenAceColorOption() -- docked
   Window.onOptionsClick()
   Window.onOptionsClick() -- a second click while it's open pauses only once
   assert(OptionsDialog.opened == 1 and OptionsDialog.selectCount == 2 and Window.pauses == 1)
   assert(OptionsDialog.selected == "FavoriteColorsManager")
   assert(Picker:IsShown() and Window.IsShown())
   OptionsDialog:CloseOptions()
   assert(Window.pauses == 0)
   Window.onOptionsClick() -- the reused options frame is only hooked once
   OptionsDialog:CloseOptions()
   assert(Window.pauses == 0)
end

function T.test_help_command_opens_the_help_tab()
   Setup()
   SlashCmdList = {}
   strtrim = function(text)
      return (text:gsub("^%s+", ""):gsub("%s+$", ""))
   end
   local realPrint = print
   print = function() end -- the startup line
   UWU_TEST.modules.FavoriteColorsManager.OnAvailable()
   print = realPrint
   SlashCmdList.UWUFAVORITECOLORSMANAGER(" HELP ")
   assert(OptionsDialog.options.args.help.type == "group")
   assert(OptionsDialog.opened == 1 and OptionsDialog.selected == "FavoriteColorsManager" and OptionsDialog.subSelected == "help")
   SlashCmdList.UWUFAVORITECOLORSMANAGER("help") -- opens it again, never toggles it closed
   assert(OptionsDialog.selectCount == 2 and OptionsDialog.OpenFrames.UnusualWowUtils ~= nil)
   assert(OptionsDialog.selected == "FavoriteColorsManager" and OptionsDialog.subSelected == "help")
end

function T.test_profile_name_for_the_title()
   Setup()
   assert(FCM.GetProfileName() == "Default")
end

function T.test_recoloring_another_favorite_undoes_the_unfinished_recolor()
   Setup()
   FCM.ToggleManager()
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
   FCM.ToggleManager()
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
   FCM.ToggleManager()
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
   FCM.ToggleManager()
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
   FCM.ToggleManager()
   Database:SwitchTo({})
   assert(Window.popupsClosed == 1, "a delete or folder popup stayed open across a profile switch")
   Database:Reset()
   assert(Window.popupsClosed == 2)
end

function T.test_picker_closing_undocks_a_manager_the_player_opened()
   Setup()
   FCM.ToggleManager() -- opened by the player
   OpenAceColorOption() -- docks it
   Picker:ClickCancel()
   assert(Window.IsShown() and Window.undocked and Window.GetMode() == "standalone")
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
