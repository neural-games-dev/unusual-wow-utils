-- Wrapped as an Unusual WoW Utils module: this only runs when "FavoriteColorsManager" is enabled.
--
-- The Favorite Colors Manager's database & profiles, the Classes folder, the options window and /fcm.
-- The data rules are in Store.lua; the manager window is in Window.lua.
local _, UWU = ...

UWU:AddModuleChunk("FavoriteColorsManager", function()
   local APP_NAME = "FavoriteColorsManager"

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
                     .. "their hex codes into it. Type /fcm to open the manager on its own.\n",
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

   -- the Profiles tab (always last)
   options.args.profile = LibStub("AceDBOptions-3.0"):GetOptionsTable(database)
   options.args.profile.order = -2

   -- switching, copying or resetting a profile shows the new profile's favorites
   local function OnProfileChanged()
      EnsureProfile()

      if FCM.OnDataChanged then
         FCM.OnDataChanged()
      end

      LibStub("AceConfigRegistry-3.0"):NotifyChange(APP_NAME)
   end

   database.RegisterCallback(FCM, "OnProfileChanged", OnProfileChanged)
   database.RegisterCallback(FCM, "OnProfileCopied", OnProfileChanged)
   database.RegisterCallback(FCM, "OnProfileReset", OnProfileChanged)

   LibStub("AceConfig-3.0"):RegisterOptionsTable(APP_NAME, options)
   local aceConfigDialog = LibStub("AceConfigDialog-3.0")
   aceConfigDialog:SetDefaultSize(APP_NAME, 440, 360)

   --## ======================================================================
   --## MANAGER WINDOW
   --## ======================================================================
   local Window = FCM.Window

   FCM.ToggleManager = function()
      if Window.IsShown() then
         Window.Close()
      else
         Window.Open("standalone")
      end
   end

   -- a profile switch shows the new profile's favorites from "All"
   FCM.OnDataChanged = Window.ResetFilter

   --## ======================================================================
   --## SLASH COMMAND
   --## ======================================================================
   -- run by UwU at login (see ShowAvailableModules in Core.lua)
   UWU.modules.FavoriteColorsManager.OnAvailable = function()
      SLASH_UWUFAVORITECOLORSMANAGER1 = "/fcm"
      SlashCmdList["UWUFAVORITECOLORSMANAGER"] = function(msg)
         local command = string.lower(strtrim(msg or ""))

         if command == "" then
            if FCM.ToggleManager then
               FCM.ToggleManager()
            else
               FCM.Print("The manager isn't available yet.")
            end
         elseif command == "options" then
            if aceConfigDialog.OpenFrames[APP_NAME] then
               aceConfigDialog:Close(APP_NAME)
            else
               aceConfigDialog:Open(APP_NAME)
            end
         else
            FCM.Print("Use /fcm to open the manager, or /fcm options.")
         end
      end

      -- a sub-item under UwU's own "Loaded!" message (printed at login, so after the other utils' lines)
      print("  - |cFF00FF00Favorite Colors Manager|r loaded. Type /fcm to open it.")
   end
end)
