-- Wrapped as an Unusual WoW Utils module: this only runs when "FavoriteColorsManager" is enabled.
--
-- The Favorite Colors Manager's database & profiles, the Classes folder, the options window and /fcm.
-- The data rules are in Store.lua; the manager window is in Window.lua.
local _, UWU = ...

UWU:AddModuleChunk("FavoriteColorsManager", function()
   local FCM = UWU.FCM
   local Store = FCM.Store

   function FCM.Print(msg)
      print("|cFF00FF00Favorite Colors Manager:|r " .. msg)
   end

   -- Favorites live in a profile, so players can keep different sets & switch, copy or reset them on
   -- the Profiles tab. Every character starts on the shared "Default" profile. The favorites & folders
   -- aren't AceDB defaults: AceDB would put deleted entries back on every load (see Store.Validate).
   local database = LibStub("AceDB-3.0"):New("FavoriteColorsManagerDB", {
      profile = {
         openWithPicker = true,
      },
   }, true)
   FCM.database = database

   function FCM.GetProfile()
      return database.profile
   end

   -- shown in the manager's title
   function FCM.GetProfileName()
      return database:GetCurrentProfile()
   end

   -- the client's own classes & class colors, so each game version gets the classes it actually has
   local function BuildClassList()
      local classes = {}

      for classIndex = 1, GetNumClasses() do
         local className, classFile = GetClassInfo(classIndex)
         local color = classFile and RAID_CLASS_COLORS[classFile]

         if className and color then
            table.insert(classes, { name = className, hex = Store.HexFromRGB(color.r, color.g, color.b) })
         end
      end

      return classes
   end

   -- fixes up the current profile's saved data & gives a new (or just reset) profile its Classes folder
   local function EnsureProfile()
      local profile = database.profile
      Store.Validate(profile)
      Store.Seed(profile, BuildClassList())
   end

   EnsureProfile()

   --## ======================================================================
   --## OPTIONS WINDOW
   --## ======================================================================
   local options = {
      type = "group",
      name = "UwU: Favorite Colors Manager",
      childGroups = "tab",
      args = {
         general = {
            name = "General",
            type = "group",
            order = 1,
            args = {
               intro = {
                  order = 1,
                  name = "Keeps up to 100 favorite colors beside the game's color picker, so you can copy "
                     .. "their hex codes into it. Type /fcm to open the Favorites tab directly.\n",
                  type = "description",
                  width = "full",
               },
               openWithPicker = {
                  order = 2,
                  name = "Open with the color picker",
                  desc = "Open the manager beside the game's color picker whenever another addon or setting opens it.",
                  type = "toggle",
                  width = "full",
                  get = function()
                     return database.profile.openWithPicker
                  end,
                  set = function(_, value)
                     database.profile.openWithPicker = value
                  end,
               },
            },
         },
      },
   }

   -- the Help tab (also opened by /fcm help): how to use the manager, as headed lists
   local HELP_SECTIONS = {
      {
         "With a color picker",
         "When another addon or a game setting opens the color picker, the manager opens beside it.",
         "Click Copy, press Ctrl+C, then click the picker's hex box and press Ctrl+V.",
         "Save Current saves the picker's color as a new favorite.",
      },
      {
         "Favorites tab (/fcm)",
         "Click a color square to change that color. Cancel puts the old one back.",
         "Add picks a new color. Its picker stays open until you click Okay or Cancel.",
      },
      {
         "Organizing",
         "Click a name or description to edit it (Enter saves, Escape cancels).",
         "Right-click a favorite to rename it, edit its description, move or delete it.",
         "The sidebar filters by folder. Right-click a folder to rename or delete it; its colors move to Unfiled.",
         "Search finds favorites by name, description or hex code.",
      },
      {
         "Good to know",
         "Up to " .. Store.MAX_FAVORITES .. " favorites per profile. Each profile starts with a Classes folder; "
            .. "resetting the profile brings it back.",
         "When docked to the color picker, drag the title bar to move the manager, or its corner to resize it.",
         "/fcm opens the Favorites tab, /fcm help opens this tab.",
      },
   }

   local helpArgs = {}
   for sectionIndex, section in ipairs(HELP_SECTIONS) do
      local order = sectionIndex * 10
      helpArgs["header" .. sectionIndex] = { order = order, name = section[1], type = "header" }
      for line = 2, #section do
         helpArgs["text" .. sectionIndex .. "_" .. line] = {
            order = order + line,
            name = "• " .. section[line],
            type = "description",
            width = "full",
         }
      end
   end

   options.args.favorites = {
      name = "Favorites",
      type = "group",
      order = 2,
      args = {
         manager = {
            order = 1,
            name = "",
            type = "description",
            dialogControl = "UWU-FCMManager",
            width = "full",
         },
      },
   }

   options.args.help = {
      name = "Help",
      type = "group",
      order = 3,
      args = helpArgs,
   }

   -- the Profiles tab (always last)
   options.args.profile = LibStub("AceDBOptions-3.0"):GetOptionsTable(database)
   options.args.profile.order = -2

   -- switching, copying or resetting a profile shows the new profile's favorites
   local function OnProfileChanged(event)
      EnsureProfile()

      if FCM.OnDataChanged then
         FCM.OnDataChanged(event)
      end

      UWU:NotifyOptionsChange()
   end

   database.RegisterCallback(FCM, "OnProfileChanged", OnProfileChanged)
   database.RegisterCallback(FCM, "OnProfileCopied", OnProfileChanged)
   database.RegisterCallback(FCM, "OnProfileReset", OnProfileChanged)

   UWU:RegisterModuleOptions("FavoriteColorsManager", options)

   --## ======================================================================
   --## MANAGER WINDOW
   --## ======================================================================
   local Window = FCM.Window

   --## ======================================================================
   --## COLOR PICKER
   --## ======================================================================
   -- Docked mode: the game's color picker was opened by someone else (another addon or a game setting);
   -- the floating manager sits beside it & never opens a picker of its own. Standalone mode: the embedded
   -- Favorites tab inside the UwU super frame; clicking a swatch (or Add) opens the picker beside it.
   local DOCK_GAP = 4
   local openingOwn = false -- true only while the manager is calling SetupColorPickerAndShow
   local pickerOwner = nil -- "self" | "other" | nil while the picker is hidden
   local ownAction = nil -- what the manager's own picker is doing: { kind = "add" | "recolor", ... }
   local savedPickerState = nil -- prior strata, level & anchors of ColorPickerFrame when raised for own picker
   local okayButton = ColorPickerFrame.Footer and ColorPickerFrame.Footer.OkayButton

   local function SavePickerPlacement()
      if savedPickerState or not ColorPickerFrame.GetFrameStrata then
         return
      end
      local points = {}
      for i = 1, ColorPickerFrame:GetNumPoints() do
         points[i] = { ColorPickerFrame:GetPoint(i) }
      end
      savedPickerState = {
         strata = ColorPickerFrame:GetFrameStrata(),
         level = ColorPickerFrame:GetFrameLevel(),
         points = points,
      }
   end

   local function RestorePickerPlacement()
      if not savedPickerState then
         return
      end
      local state = savedPickerState
      savedPickerState = nil
      ColorPickerFrame:SetFrameStrata(state.strata)
      ColorPickerFrame:SetFrameLevel(state.level)
      if #state.points > 0 then
         local unpackFn = unpack or table.unpack
         ColorPickerFrame:ClearAllPoints()
         for _, pt in ipairs(state.points) do
            ColorPickerFrame:SetPoint(unpackFn(pt))
         end
      end
   end

   local function ShowNewFavorite(fav)
      if Window.IsShown() then
         Window.ShowFavorite(fav.id)
         Window.StartEdit(fav.id, "name")
      end
   end

   local function AddFavorite(profile, hex)
      local fav, err = Store.AddFavorite(profile, hex)
      if fav then
         ShowNewFavorite(fav)
      elseif err == "full" then
         FCM.Print("You have " .. Store.MAX_FAVORITES .. " favorites, the most you can keep. Delete one to add another.")
      end
   end

   local function SetFavoriteHex(profile, favId, hex)
      Store.UpdateFavorite(profile, favId, { hex = hex })
      Window.Refresh()
   end

   local function GetPickerHex()
      return Store.HexFromRGB(ColorPickerFrame:GetColorRGB())
   end

   -- a recolor that never got its Okay or Cancel (another addon took over the picker) is undone
   local function DropOwnAction()
      if ownAction and ownAction.kind == "recolor" then
         SetFavoriteHex(ownAction.profile, ownAction.favId, ownAction.originalHex)
      end
      ownAction = nil
   end

   -- The picker normally cancels & closes on any mouse-down outside it. The manager's own picker stays
   -- open until the player closes it (Okay, Cancel or Escape), so it stops listening for those clicks;
   -- another addon's picker gets the game's usual behavior back.
   local ownPickerStaysOpen = false

   local function KeepOwnPickerOpen()
      ColorPickerFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
      ownPickerStaysOpen = true
   end

   local function RestorePickerClickAway()
      if ownPickerStaysOpen then
         ownPickerStaysOpen = false
         -- a hidden picker listens again by itself when it's next shown
         if ColorPickerFrame:IsShown() then
            ColorPickerFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
         end
      end
   end

   local optionsPaused = false
   local hookedOptionsFrames = {}

   -- Docks the picker beside the super frame (at FULLSCREEN_DIALOG strata so it sits above it).
   -- Returns (dockedBeside, placedOnLeft).
   local function DockPickerBesideSuperFrame()
      local widget = UWU.GetOptionsFrameWidget and UWU:GetOptionsFrameWidget()
      local superFrame = widget and widget.frame
      if not (superFrame and superFrame:IsShown() and ColorPickerFrame.SetFrameStrata) then
         return false, false
      end

      SavePickerPlacement()
      ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
      ColorPickerFrame:SetFrameLevel(superFrame:GetFrameLevel() + 20)

      local right = superFrame:GetRight()
      local width = ColorPickerFrame:GetWidth()
      local uiRight = UIParent and UIParent.GetRight and UIParent:GetRight()
      ColorPickerFrame:ClearAllPoints()
      if right and width and uiRight and right + DOCK_GAP + width <= uiRight then
         ColorPickerFrame:SetPoint("TOPLEFT", superFrame, "TOPRIGHT", DOCK_GAP, 0)
         return true, false
      end

      ColorPickerFrame:SetPoint("TOPRIGHT", superFrame, "TOPLEFT", -DOCK_GAP, 0)
      return true, true
   end

   local function OnOptionsFrameHidden()
      if optionsPaused and not UWU:IsOptionsOpen() then
         optionsPaused = false
         Window.ResumePickerClickAway()
         if pickerOwner == "other" and ColorPickerFrame:IsShown() then
            RestorePickerPlacement()
            if Window.SyncDockedPlacement then
               Window.SyncDockedPlacement(ColorPickerFrame, false)
            end
         end
      end
   end

   local function PauseClickAwayForOptionsFrame()
      local widget = UWU.GetOptionsFrameWidget and UWU:GetOptionsFrameWidget()
      if widget and not optionsPaused then
         optionsPaused = true
         Window.PausePickerClickAway(true)

         if not hookedOptionsFrames[widget.frame] then
            hookedOptionsFrames[widget.frame] = true
            widget.frame:HookScript("OnHide", OnOptionsFrameHidden)
         end
      end
   end

   local function OnOtherPicker()
      DropOwnAction()
      RestorePickerClickAway()
      RestorePickerPlacement()

      local placedLeft = false
      local dockedBeside = false
      if UWU.openingModulePicker then
         dockedBeside, placedLeft = DockPickerBesideSuperFrame()
      end

      if Window.IsDockedShown() or FCM.GetProfile().openWithPicker then
         Window.OpenDocked(ColorPickerFrame, placedLeft)
      end

      if dockedBeside then
         PauseClickAwayForOptionsFrame()
      end
   end

   local function OnOwnPicker()
      KeepOwnPickerOpen()
      DockPickerBesideSuperFrame()
   end

   -- re-decided on every show & every Setup call, since another addon can call Setup while the picker is
   -- already shown (no new OnShow)
   local function SetPickerOwner(owner)
      if owner == pickerOwner then
         return
      end

      pickerOwner = owner
      if owner == "other" then
         OnOtherPicker()
      else
         OnOwnPicker()
      end
   end

   local function OnPickerHidden()
      -- the whole UI was hidden (Alt+Z, a cinematic), not the picker: it comes back as it was
      if ColorPickerFrame:IsShown() then
         return
      end

      if pickerOwner == "other" then
         Window.CloseDocked()
      elseif pickerOwner == "self" and ownAction then
         -- Only Okay keeps the color. Anything else that hides the picker (Cancel, Escape, or an Ace
         -- color option hiding it before setting it up for itself) counts as Cancel. Without an Okay
         -- button to watch (an older picker), a hide without Cancel is an Okay.
         local confirmed = ownAction.confirmed or (not okayButton and not ownAction.cancelled)
         if confirmed and ownAction.kind == "add" then
            AddFavorite(ownAction.profile, ownAction.hex)
            ownAction = nil
         elseif confirmed then
            ownAction = nil
         else
            DropOwnAction()
         end
      end

      if optionsPaused then
         optionsPaused = false
         Window.ResumePickerClickAway()
      end
      RestorePickerClickAway()
      RestorePickerPlacement()
      pickerOwner = nil
   end

   local function CurrentOwner()
      return openingOwn and "self" or "other"
   end

   hooksecurefunc(ColorPickerFrame, "SetupColorPickerAndShow", function()
      SetPickerOwner(CurrentOwner())
   end)
   -- also catches callers that show the picker without Setup. An owner that's already set means the
   -- whole UI is coming back (Alt+Z) with the same picker; a re-Setup is caught by the hook above.
   ColorPickerFrame:HookScript("OnShow", function()
      if not pickerOwner then
         SetPickerOwner(CurrentOwner())
      end
   end)
   ColorPickerFrame:HookScript("OnHide", OnPickerHidden)

   -- PreClick runs before the button hides the picker (and so before OnPickerHidden)
   if okayButton then
      okayButton:HookScript("PreClick", function()
         if pickerOwner == "self" and ownAction then
            ownAction.confirmed = true
         end
      end)
   end

   local function OpenOwnPicker(hex, action)
      local r, g, b = Store.RGBFromHex(hex)
      action.profile = FCM.GetProfile() -- it only ever changes the profile it started in
      ownAction = action

      openingOwn = true
      ColorPickerFrame:SetupColorPickerAndShow({
         r = r,
         g = g,
         b = b,
         hasOpacity = false,
         swatchFunc = function()
            if ownAction ~= action then
               return
            end
            if action.kind == "recolor" then
               SetFavoriteHex(action.profile, action.favId, GetPickerHex())
            else
               action.hex = GetPickerHex()
            end
         end,
         cancelFunc = function()
            if ownAction ~= action then
               return
            end
            if action.kind == "recolor" then
               SetFavoriteHex(action.profile, action.favId, action.originalHex)
            end
            action.cancelled = true
         end,
      })
      openingOwn = false
   end

   -- recolors live while the color is picked; Cancel puts the old color back
   Window.onSwatchClick = function(fav)
      if Window.GetMode() ~= "standalone" then
         return -- never a second picker on top of another addon's
      end
      -- an unfinished recolor (the picker stays open while the manager is used) is undone first, as Cancel
      -- would, so its original color is what's read below even when it's this same favorite
      DropOwnAction()
      OpenOwnPicker(fav.hex, { kind = "recolor", favId = fav.id, originalHex = fav.hex })
   end

   -- "Add" (standalone) picks a new color; "Save Current" (docked) saves the color the picker is showing
   Window.onPrimaryClick = function()
      if Window.GetMode() == "docked" then
         AddFavorite(FCM.GetProfile(), GetPickerHex())
      else
         DropOwnAction() -- an unfinished recolor is undone, as Cancel would
         OpenOwnPicker("FFFFFF", { kind = "add", hex = "FFFFFF" })
      end
   end

   -- The manager's cog always opens the options window (never toggles it closed). Clicking that window
   -- would make another addon's picker cancel & close (taking the docked manager along), so that's paused
   -- until the options window closes. Ace reuses its window frames, so each is hooked only once.
   Window.onOptionsClick = function()
      UWU:OpenSettings("FavoriteColorsManager")
      PauseClickAwayForOptionsFrame()
      if ColorPickerFrame:IsShown() and pickerOwner == "other" then
         local dockedBeside, placedLeft = DockPickerBesideSuperFrame()
         if dockedBeside and Window.SyncDockedPlacement then
            Window.SyncDockedPlacement(ColorPickerFrame, placedLeft)
         end
      end
   end

   -- The manager's own picker was working on a favorite of the old profile, which isn't shown any more, so
   -- it's closed. After a switch, the old profile gets its color back (as Cancel would). After a copy or
   -- reset, that profile's favorites were just replaced, so nothing is written back.
   local function AbandonOwnPicker(putColorBack)
      if putColorBack then
         DropOwnAction()
      end
      ownAction = nil

      if pickerOwner == "self" and ColorPickerFrame:IsShown() then
         ColorPickerFrame:Hide()
      end
   end

   -- `event` is the AceDB callback: OnProfileChanged, OnProfileCopied or OnProfileReset
   FCM.OnDataChanged = function(event)
      AbandonOwnPicker(event == "OnProfileChanged")
      Window.ClosePopups() -- a delete or folder name asked about the old profile
      Window.ResetFilter() -- the new profile's favorites, from "All"
   end

   --## ======================================================================
   --## SLASH COMMAND
   --## ======================================================================
   -- run by UwU at login (see ShowAvailableModules in Core.lua)
   UWU.modules.FavoriteColorsManager.OnAvailable = function()
      SLASH_UWUFAVORITECOLORSMANAGER1 = "/fcm"
      SlashCmdList["UWUFAVORITECOLORSMANAGER"] = function(msg)
         local command = string.lower(strtrim(msg or ""))

         if command == "" then
            UWU:ToggleSettings("FavoriteColorsManager", "favorites")
         elseif command == "help" then
            -- always opens (never toggles closed), on the Help tab
            UWU:OpenSettings("FavoriteColorsManager", "help")
         else
            FCM.Print("Use /fcm to open the manager, or /fcm help.")
         end
      end

      -- a sub-item under UwU's own "Loaded!" message (printed at login, so after the other utils' lines)
      print("  - |cFF00FF00Favorite Colors Manager|r loaded. Type /fcm to open it.")
   end
end)
