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
   local UWU = {
      modules = { FavoriteColorsManager = {} },
      AddModuleChunk = function(_, _, chunk)
         chunk()
      end,
   }

   local profile = { openWithPicker = true }
   local database = { profile = profile }
   function database.RegisterCallback() end
   local libs = {
      ["AceDB-3.0"] = { New = function() return database end },
      ["AceDBOptions-3.0"] = { GetOptionsTable = function() return {} end },
      ["AceConfigRegistry-3.0"] = { NotifyChange = function() end },
      ["AceConfig-3.0"] = { RegisterOptionsTable = function() end },
      ["AceConfigDialog-3.0"] = { SetDefaultSize = function() end, OpenFrames = {} },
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
   function Window.ResetFilter() end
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
