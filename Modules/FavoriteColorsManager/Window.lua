-- Wrapped as an Unusual WoW Utils module: this only runs when "FavoriteColorsManager" is enabled.
--
-- The manager window: a search box & primary button along the top, a folder sidebar on the left and the
-- favorites list on the right. Its position & size are never saved: every opening starts docked to the
-- picker (or centered) at the default size, and it can be dragged & resized until it's closed.
local _, UWU = ...

UWU:AddModuleChunk("FavoriteColorsManager", function()
   local FCM = UWU.FCM
   local Store = FCM.Store

   local Window = {}
   FCM.Window = Window

   local DEFAULT_WIDTH, DEFAULT_HEIGHT = 420, 360
   local MIN_WIDTH, MIN_HEIGHT = 340, 220
   local MAX_WIDTH, MAX_HEIGHT = 800, 700
   local SIDEBAR_WIDTH = 110
   local ROW_HEIGHT = 34
   local SIDEBAR_ROW_HEIGHT = 20
   local DOCK_GAP = 4 -- between the picker's right edge & the manager

   local PRIMARY_LABELS = { standalone = "Add", docked = "Save Current" }
   local FULL_TOOLTIP = "You have " .. Store.MAX_FAVORITES
      .. " favorites, the most you can keep. Delete one to add another."

   local frame, searchBox, primaryButton, counter
   local sidebarBox, listBox
   local mode -- "standalone" | "docked" | nil while closed
   local selectedFilter = "all" -- "all", "unfiled" or a folder id

   -- set by FavoriteColorsManager.lua
   Window.onPrimaryClick = nil -- function()
   Window.onSwatchClick = nil -- function(fav)
   Window.onClose = nil -- function()
   Window.onNewFolder = nil -- function(), set below with the folder popups

   local function GetSearchText()
      return searchBox and searchBox:GetText() or ""
   end

   --## ======================================================================
   --## LIST ROWS
   --## ======================================================================
   local function HexBox_OnTextChanged(self, userInput)
      -- read-only: typing puts the hex code back (still selected, ready to copy)
      if userInput then
         self:SetText(self.hex)
         self:HighlightText()
      end
   end

   local function HexBox_OnKeyDown(self, key)
      -- Ctrl+C copies the selected text; let go of the box once that's happened
      if key == "C" and IsControlKeyDown() then
         C_Timer.After(0, function()
            self:ClearFocus()
         end)
      end
   end

   local function HexBox_OnEditFocusLost(self)
      self:HighlightText(0, 0)
      if GameTooltip:IsOwned(self.copyButton) then
         GameTooltip:Hide()
      end
   end

   -- selects the row's hex code so the player can press Ctrl+C (addons can't reach the clipboard)
   local function CopyButton_OnClick(self)
      local hexBox = self.hexBox
      hexBox:SetFocus()
      hexBox:HighlightText()

      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Press Ctrl+C to copy", 1, 1, 1)
      GameTooltip:Show()
   end

   local function Swatch_OnClick(self)
      local row = self:GetParent()
      if Window.onSwatchClick and row.fav then
         Window.onSwatchClick(row.fav)
      end
   end

   -- rows are pooled & reused while scrolling, so their parts are made the first time a row is used
   local function BuildRow(row)
      row.swatchBorder = row:CreateTexture(nil, "BACKGROUND")
      row.swatchBorder:SetSize(26, 26)
      row.swatchBorder:SetPoint("LEFT", 4, 0)
      row.swatchBorder:SetColorTexture(0, 0, 0, 1)

      row.swatch = CreateFrame("Button", nil, row)
      row.swatch:SetSize(24, 24)
      row.swatch:SetPoint("CENTER", row.swatchBorder)
      row.swatch.color = row.swatch:CreateTexture(nil, "ARTWORK")
      row.swatch.color:SetAllPoints()
      row.swatch:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
      row.swatch:SetScript("OnClick", Swatch_OnClick)

      row.copyButton = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
      row.copyButton:SetSize(50, 20)
      row.copyButton:SetPoint("RIGHT", -2, 0)
      row.copyButton:SetText("Copy")
      row.copyButton:SetScript("OnClick", CopyButton_OnClick)

      row.hexBox = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
      row.hexBox:SetSize(58, 20)
      row.hexBox:SetPoint("RIGHT", row.copyButton, "LEFT", -6, 0)
      row.hexBox:SetAutoFocus(false)
      row.hexBox:SetFontObject("GameFontHighlightSmall")
      row.hexBox:SetScript("OnTextChanged", HexBox_OnTextChanged)
      row.hexBox:SetScript("OnKeyDown", HexBox_OnKeyDown)
      row.hexBox:SetScript("OnEditFocusLost", HexBox_OnEditFocusLost)
      row.hexBox:SetScript("OnEscapePressed", row.hexBox.ClearFocus)
      row.hexBox:SetScript("OnEnterPressed", row.hexBox.ClearFocus)
      row.copyButton.hexBox = row.hexBox
      row.hexBox.copyButton = row.copyButton

      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)

      row.desc = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
      row.desc:SetJustifyH("LEFT")
      row.desc:SetWordWrap(false)
      row.desc:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
      row.desc:SetPoint("RIGHT", row.hexBox, "LEFT", -10, 0)

      row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
      row.highlight:SetAllPoints()
      row.highlight:SetColorTexture(1, 1, 1, 0.05)

      row.built = true
   end

   local function InitRow(row, fav)
      if not row.built then
         BuildRow(row)
      end

      row.fav = fav
      row.swatch.color:SetColorTexture(Store.RGBFromHex(fav.hex))
      row.hexBox.hex = fav.hex
      row.hexBox:SetText(fav.hex)
      row.hexBox:SetCursorPosition(0)

      row.name:SetText(fav.name)
      row.desc:SetText(fav.desc)

      -- the name sits in the middle of the row when there's no description under it
      row.name:ClearAllPoints()
      if fav.desc == "" then
         row.name:SetPoint("LEFT", row.swatchBorder, "RIGHT", 8, 0)
      else
         row.name:SetPoint("TOPLEFT", row.swatchBorder, "TOPRIGHT", 8, 0)
      end
      row.name:SetPoint("RIGHT", row.hexBox, "LEFT", -10, 0)
      row.desc:SetShown(fav.desc ~= "")
   end

   --## ======================================================================
   --## SIDEBAR
   --## ======================================================================
   local function SidebarRow_OnClick(self)
      local entry = self.entry
      if entry.key == "new" then
         if Window.onNewFolder then
            Window.onNewFolder()
         end
      else
         selectedFilter = entry.key
         Window.Refresh()
      end
   end

   local function InitSidebarRow(row, entry)
      if not row.built then
         row.selected = row:CreateTexture(nil, "BACKGROUND")
         row.selected:SetAllPoints()
         row.selected:SetColorTexture(1, 0.82, 0, 0.18)

         row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
         row.label:SetPoint("LEFT", 4, 0)
         row.label:SetJustifyH("LEFT")
         row.label:SetWordWrap(false)

         row.count = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
         row.count:SetPoint("RIGHT", -4, 0)
         row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)

         row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
         row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
         row:SetScript("OnClick", SidebarRow_OnClick)
         row.built = true
      end

      row.entry = entry
      row.label:SetText(entry.label)
      row.count:SetText(entry.count or "")
      row.selected:SetShown(entry.key == selectedFilter)

      if entry.key == "new" then
         row.label:SetTextColor(0.6, 0.6, 0.6)
      else
         row.label:SetTextColor(1, 1, 1)
      end
   end

   local function BuildSidebarEntries(p)
      local counts = Store.CountByFolder(p)
      local entries = {
         { key = "all", label = "All", count = counts.all },
         { key = "unfiled", label = "Unfiled", count = counts.unfiled },
      }

      for _, folder in ipairs(Store.SortedFolders(p)) do
         table.insert(entries, { key = folder.id, label = folder.name, count = counts[folder.id] })
      end

      table.insert(entries, { key = "new", label = "+ New folder" })
      return entries
   end

   --## ======================================================================
   --## FRAME
   --## ======================================================================
   local function PrimaryButton_OnEnter(self)
      if Store.IsFull(FCM.GetProfile()) then
         GameTooltip:SetOwner(self, "ANCHOR_TOP")
         GameTooltip:SetText(FULL_TOOLTIP, 1, 1, 1, 1, true)
         GameTooltip:Show()
      end
   end

   local function CreateScrollList(extent, initializer)
      local scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
      local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
      scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
      scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)

      local view = CreateScrollBoxListLinearView()
      view:SetElementExtent(extent)
      view:SetElementInitializer("Button", initializer)
      ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
      return scrollBox
   end

   local function CreateWindow()
      -- a global name so Escape closes it (UISpecialFrames)
      frame = CreateFrame("Frame", "UWU_FavoriteColorsManagerFrame", UIParent, "BasicFrameTemplateWithInset")
      frame:Hide()
      frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
      frame:SetFrameStrata("DIALOG")
      frame:SetToplevel(true)
      frame:SetClampedToScreen(true)
      frame:SetMovable(true)
      frame:SetResizable(true)
      frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
      frame:SetDontSavePosition(true) -- moving & resizing only last until it's closed
      frame:EnableMouse(true)
      table.insert(UISpecialFrames, frame:GetName())

      if frame.TitleText then
         frame.TitleText:SetText("Favorite Colors")
      else
         local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
         title:SetPoint("TOP", 0, -5)
         title:SetText("Favorite Colors")
      end

      -- drag by the title bar
      local titleBar = CreateFrame("Frame", nil, frame)
      titleBar:SetPoint("TOPLEFT", 4, 0)
      titleBar:SetPoint("TOPRIGHT", -28, 0)
      titleBar:SetHeight(24)
      titleBar:EnableMouse(true)
      titleBar:RegisterForDrag("LeftButton")
      titleBar:SetScript("OnDragStart", function()
         frame:StartMoving()
      end)
      titleBar:SetScript("OnDragStop", function()
         frame:StopMovingOrSizing()
      end)

      local grip = CreateFrame("Button", nil, frame)
      grip:SetSize(16, 16)
      grip:SetPoint("BOTTOMRIGHT", -4, 4)
      grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
      grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
      grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
      grip:SetScript("OnMouseDown", function()
         frame:StartSizing("BOTTOMRIGHT")
      end)
      grip:SetScript("OnMouseUp", function()
         frame:StopMovingOrSizing()
      end)

      primaryButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
      primaryButton:SetSize(110, 22)
      primaryButton:SetPoint("TOPRIGHT", -10, -29)
      primaryButton:SetMotionScriptsWhileDisabled(true) -- so the "full" tooltip shows while it's greyed out
      primaryButton:SetScript("OnClick", function()
         if Window.onPrimaryClick then
            Window.onPrimaryClick()
         end
      end)
      primaryButton:SetScript("OnEnter", PrimaryButton_OnEnter)
      primaryButton:SetScript("OnLeave", GameTooltip_Hide)

      searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
      searchBox:SetHeight(20)
      searchBox:SetPoint("TOPLEFT", 18, -30)
      searchBox:SetPoint("RIGHT", primaryButton, "LEFT", -10, 0)
      searchBox:SetAutoFocus(false)
      searchBox:HookScript("OnTextChanged", function()
         Window.Refresh()
      end)

      counter = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
      counter:SetPoint("BOTTOMRIGHT", -26, 9)

      sidebarBox = CreateScrollList(SIDEBAR_ROW_HEIGHT, InitSidebarRow)
      sidebarBox:SetPoint("TOPLEFT", 10, -58)
      sidebarBox:SetPoint("BOTTOMLEFT", 10, 26)
      sidebarBox:SetWidth(SIDEBAR_WIDTH - 12)

      listBox = CreateScrollList(ROW_HEIGHT, InitRow)
      listBox:SetPoint("TOPLEFT", sidebarBox, "TOPRIGHT", 18, 0)
      listBox:SetPoint("BOTTOMRIGHT", -22, 26)

      frame:SetScript("OnHide", function()
         mode = nil
         if Window.onClose then
            Window.onClose()
         end
      end)
   end

   --## ======================================================================
   --## API
   --## ======================================================================
   -- rebuilds the sidebar & list from the current profile
   function Window.Refresh()
      if not frame then
         return
      end

      local p = FCM.GetProfile()
      if type(selectedFilter) == "number" and not Store.GetFolder(p, selectedFilter) then
         selectedFilter = "all" -- its folder was deleted (or belongs to another profile)
      end

      sidebarBox:SetDataProvider(CreateDataProvider(BuildSidebarEntries(p)), ScrollBoxConstants.RetainScrollPosition)
      listBox:SetDataProvider(CreateDataProvider(Store.Filter(p, selectedFilter, GetSearchText())),
         ScrollBoxConstants.RetainScrollPosition)

      counter:SetText(#p.favorites .. " / " .. Store.MAX_FAVORITES)
      primaryButton:SetEnabled(not Store.IsFull(p))
   end

   -- back to "All" with an empty search (after a profile switch)
   function Window.ResetFilter()
      selectedFilter = "all"
      if searchBox then
         searchBox:SetText("")
      end
      Window.Refresh()
   end

   -- changes the mode without moving the window
   function Window.SetMode(newMode)
      mode = newMode
      if primaryButton then
         primaryButton:SetText(PRIMARY_LABELS[newMode])
      end
   end

   -- `mode` is "standalone" (centered) or "docked" (to the right of `anchor`); always at the default size
   function Window.Open(newMode, anchor)
      if not frame then
         CreateWindow()
      end

      frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
      frame:ClearAllPoints()
      if newMode == "docked" then
         frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", DOCK_GAP, 0)
      else
         frame:SetPoint("CENTER")
      end

      frame:Show()
      Window.SetMode(newMode)
      Window.Refresh()
   end

   function Window.Close()
      if frame then
         frame:Hide()
      end
   end

   function Window.IsShown()
      return frame ~= nil and frame:IsShown()
   end

   function Window.GetMode()
      return mode
   end

   function Window.GetFrame()
      return frame
   end

   -- makes sure the favorite is in view: switches to its folder (clearing the search) if it's filtered out
   function Window.ShowFavorite(id)
      local p = FCM.GetProfile()
      local fav = Store.GetFavorite(p, id)
      if not frame or not fav then
         return
      end

      local visible = false
      for _, shown in ipairs(Store.Filter(p, selectedFilter, GetSearchText())) do
         visible = visible or shown.id == id
      end

      if not visible then
         selectedFilter = fav.folder or "unfiled"
         searchBox:SetText("")
      end

      Window.Refresh()
      listBox:ScrollToElementDataByPredicate(function(data)
         return data.id == id
      end, ScrollBoxConstants.AlignCenter)
   end
end)
