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
   local STANDALONE_STRATA = "DIALOG"
   local FRAME_NAME = "UWU_FavoriteColorsManagerFrame" -- a global name so Escape closes it (UISpecialFrames)

   local PRIMARY_LABELS = { standalone = "Add", docked = "Save Current" }
   local FULL_TOOLTIP = "You have " .. Store.MAX_FAVORITES
      .. " favorites, the most you can keep. Delete one to add another."

   local frame, searchBox, primaryButton, counter
   local SetTitle -- function(text), set with the frame's look (see CreateWindow)
   local sidebarBox, listBox
   local mode -- "standalone" | "docked" | nil while closed
   local selectedFilter = "all" -- "all", "unfiled" or a folder id
   local dismissed = false -- closed by the manager itself (see Window.Close)
   local hiddenAt -- GetTime() of its last hide, to tell an Alt+Z close from others

   -- defined in the EDITING section, used by the rows
   local StartEdit, FinishEdit, ShowFavoriteMenu, ShowFolderMenu, ResumePickerClickAway

   -- set by FavoriteColorsManager.lua
   Window.onPrimaryClick = nil -- function()
   Window.onSwatchClick = nil -- function(fav)
   Window.onClose = nil -- function()
   Window.onNewFolder = nil -- function(), set below with the folder popups
   Window.onOptionsClick = nil -- function()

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

      -- click the name or description to edit it; right-click for the menu
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      row:SetScript("OnClick", function(self, button)
         if button == "RightButton" then
            ShowFavoriteMenu(self)
         elseif self.name:IsMouseOver() then
            StartEdit(self.fav.id, "name")
         elseif self.desc:IsShown() and self.desc:IsMouseOver() then
            StartEdit(self.fav.id, "desc")
         end
      end)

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
   local function SidebarRow_OnClick(self, button)
      local entry = self.entry
      if button == "RightButton" then
         -- only the player's own folders have a menu
         if type(entry.key) == "number" then
            ShowFolderMenu(self, entry.key)
         end
      elseif entry.key == "new" then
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
   --## EDITING
   --## ======================================================================
   -- One editor for the whole list (rows are pooled), placed over the name or description being edited.
   -- Enter or clicking elsewhere saves, Escape cancels. An empty name is refused by the store (reverts).
   local editor

   local function FindRow(favId)
      return listBox:FindFrameByPredicate(function(_, data)
         return data.id == favId
      end)
   end

   -- ends the current edit, saving it when `save` is true. Returns whether an edit was open.
   function FinishEdit(save)
      if not editor or not editor.favId then
         return false
      end

      local favId, field, text = editor.favId, editor.field, editor:GetText()
      editor.favId = nil -- first, since clearing the focus below runs OnEditFocusLost
      editor:ClearFocus()
      editor:Hide()

      if save then
         Store.UpdateFavorite(FCM.GetProfile(), favId, { [field] = text })
      end
      return true
   end

   local function SaveEdit()
      if FinishEdit(true) then
         Window.Refresh()
      end
   end

   local function CreateEditor()
      editor = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
      editor:Hide()
      editor:SetAutoFocus(false)
      editor:SetScript("OnEnterPressed", SaveEdit)
      editor:SetScript("OnEditFocusLost", SaveEdit)
      editor:SetScript("OnEscapePressed", function()
         FinishEdit(false)
      end)
   end

   -- `field` is "name" or "desc"
   local function PlaceEditor(favId, field)
      local row = FindRow(favId)
      if not row then
         return
      end

      if not editor then
         CreateEditor()
      end

      editor:ClearAllPoints()
      if field == "name" then
         editor:SetFontObject("GameFontHighlight")
         editor:SetHeight(20)
         editor:SetPoint("LEFT", row.name, "LEFT", -1, 0)
         editor:SetMaxLetters(60)
      else
         editor:SetFontObject("GameFontHighlightSmall")
         editor:SetHeight(16)
         if row.desc:IsShown() then
            editor:SetPoint("LEFT", row.desc, "LEFT", -1, 0)
         else
            -- no description yet: where it would be, under the name
            editor:SetPoint("BOTTOMLEFT", row.swatchBorder, "BOTTOMRIGHT", 7, -3)
         end
         editor:SetMaxLetters(120)
      end
      editor:SetPoint("RIGHT", row.hexBox, "LEFT", -10, 0)
      editor:SetFrameLevel(row:GetFrameLevel() + 10)

      editor.favId, editor.field = favId, field
      editor:SetText(row.fav[field])
      editor:Show()
      editor:SetFocus()
      editor:HighlightText()
   end

   function StartEdit(favId, field)
      FinishEdit(true)
      Window.ShowFavorite(favId) -- scrolls it into view if it isn't
      -- next frame, once any scrolling (which ends edits) has settled
      C_Timer.After(0, function()
         PlaceEditor(favId, field)
      end)
   end

   -- The game's picker cancels & closes on any mouse-down outside its own frames. The docked manager is
   -- one of them (see Window.Open), but our right-click menus & popups aren't, so clicking them would
   -- close the picker (and the manager with it). While any of them is open, that's paused.
   local pauseCount = 0
   local clickAwayPaused = false

   local function PausePickerClickAway()
      pauseCount = pauseCount + 1
      if pauseCount == 1 and frame:GetParent() == ColorPickerFrame and ColorPickerFrame:IsShown() then
         ColorPickerFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
         clickAwayPaused = true
      end
   end

   function ResumePickerClickAway()
      pauseCount = math.max(0, pauseCount - 1)
      if pauseCount == 0 and clickAwayPaused then
         clickAwayPaused = false
         -- a hidden picker registers it again itself when it's next shown
         if ColorPickerFrame:IsShown() then
            ColorPickerFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
         end
      end
   end

   -- also for the options window (see FavoriteColorsManager.lua); every pause needs a matching resume
   Window.PausePickerClickAway = PausePickerClickAway
   Window.ResumePickerClickAway = ResumePickerClickAway

   -- a context menu that pauses the click-away until it's closed (when the menu can say so)
   local function OpenContextMenu(owner, generator)
      MenuUtil.CreateContextMenu(owner, function(ownerRegion, root)
         if root.AddMenuReleasedCallback then
            PausePickerClickAway()
            root:AddMenuReleasedCallback(ResumePickerClickAway)
         end
         generator(ownerRegion, root)
      end)
   end

   -- `data` is { folderId } to rename that folder, or {} to make a new one
   StaticPopupDialogs.UWU_FCM_FOLDER_NAME = {
      text = "%s",
      button1 = ACCEPT,
      button2 = CANCEL,
      hasEditBox = true,
      maxLetters = 40,
      OnShow = function(self, data)
         local editBox = self.GetEditBox and self:GetEditBox() or self.editBox
         editBox:SetText(data.current or "")
         editBox:HighlightText()
      end,
      OnAccept = function(self, data)
         local editBox = self.GetEditBox and self:GetEditBox() or self.editBox
         data.submit(editBox:GetText())
      end,
      EditBoxOnEnterPressed = function(editBox, data)
         data.submit(editBox:GetText())
         editBox:GetParent():Hide()
      end,
      EditBoxOnEscapePressed = function(editBox)
         editBox:GetParent():Hide()
      end,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
      preferredIndex = 3,
      OnHide = function()
         ResumePickerClickAway()
      end,
   }

   -- `data` is { confirm = function() }
   StaticPopupDialogs.UWU_FCM_CONFIRM_DELETE = {
      text = "%s",
      button1 = DELETE,
      button2 = CANCEL,
      OnAccept = function(_, data)
         data.confirm()
      end,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
      preferredIndex = 3,
      OnHide = function()
         ResumePickerClickAway()
      end,
   }

   -- `folderId` nil makes a new folder
   -- The popups act on the profile they were opened in. A profile switch, copy or reset closes them anyway
   -- (Window.ClosePopups), since what they ask about isn't shown any more.
   local function ShowFolderNamePopup(folderId)
      local p = FCM.GetProfile()
      local folder = folderId and Store.GetFolder(p, folderId)
      local prompt = folder and ("Rename the " .. folder.name .. " folder:") or "Name the new folder:"

      PausePickerClickAway()
      StaticPopup_Show("UWU_FCM_FOLDER_NAME", prompt, nil, {
         current = folder and folder.name,
         submit = function(text)
            local ok
            if folderId then
               ok = Store.RenameFolder(p, folderId, text)
            else
               ok = Store.AddFolder(p, text) ~= nil
            end

            if ok then
               Window.Refresh()
            else
               FCM.Print("A folder needs a name that isn't already used.")
            end
         end,
      })
   end

   local function ConfirmDelete(question, deleteFunc)
      local p = FCM.GetProfile()
      PausePickerClickAway()
      StaticPopup_Show("UWU_FCM_CONFIRM_DELETE", question, nil, {
         confirm = function()
            deleteFunc(p)
            Window.Refresh()
         end,
      })
   end

   function Window.ClosePopups()
      StaticPopup_Hide("UWU_FCM_FOLDER_NAME")
      StaticPopup_Hide("UWU_FCM_CONFIRM_DELETE")
   end

   function ShowFavoriteMenu(row)
      local fav = row.fav

      local function IsInFolder(folderKey)
         return (fav.folder or "unfiled") == folderKey
      end

      local function MoveToFolder(folderKey)
         Store.MoveFavorite(FCM.GetProfile(), fav.id, folderKey ~= "unfiled" and folderKey or nil)
         Window.Refresh()
         return MenuResponse.Close
      end

      OpenContextMenu(row, function(_, root)
         root:CreateTitle(fav.name)
         root:CreateButton("Rename", function()
            StartEdit(fav.id, "name")
         end)
         root:CreateButton("Edit Description", function()
            StartEdit(fav.id, "desc")
         end)

         local moveMenu = root:CreateButton("Move to Folder")
         moveMenu:CreateRadio("Unfiled", IsInFolder, MoveToFolder, "unfiled")
         for _, folder in ipairs(Store.SortedFolders(FCM.GetProfile())) do
            moveMenu:CreateRadio(folder.name, IsInFolder, MoveToFolder, folder.id)
         end

         root:CreateDivider()
         root:CreateButton("Delete", function()
            ConfirmDelete("Delete " .. fav.name .. "?", function(p)
               Store.DeleteFavorite(p, fav.id)
            end)
         end)
      end)
   end

   function ShowFolderMenu(sidebarRow, folderId)
      local folder = Store.GetFolder(FCM.GetProfile(), folderId)
      if not folder then
         return
      end

      OpenContextMenu(sidebarRow, function(_, root)
         root:CreateTitle(folder.name)
         root:CreateButton("Rename", function()
            ShowFolderNamePopup(folderId)
         end)
         root:CreateButton("Delete", function()
            ConfirmDelete("Delete the " .. folder.name .. " folder? Its colors move to Unfiled.", function(p)
               Store.DeleteFolder(p, folderId)
            end)
         end)
      end)
   end

   Window.onNewFolder = function()
      ShowFolderNamePopup(nil)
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

   -- WoW Forever's own windows (the color picker among them) have a bronze dialog border, so there the
   -- manager is built like the picker: its border & title plate templates, and its border layout.
   local function UsesDialogChrome()
      local GetTemplateInfo = C_XMLUtil and C_XMLUtil.GetTemplateInfo
      return UWU.IS_FOREVER and GetTemplateInfo ~= nil
         and GetTemplateInfo("DialogBorderTemplate") ~= nil and GetTemplateInfo("DialogHeaderTemplate") ~= nil
   end

   local function CreateDialogChrome()
      frame = CreateFrame("Frame", FRAME_NAME, UIParent)
      frame.layoutType = ColorPickerFrame.layoutType -- read by the border as it's made, as the picker's is

      frame.Border = CreateFrame("Frame", nil, frame, "DialogBorderTemplate")
      if frame.Border:GetNumPoints() == 0 then
         frame.Border:SetAllPoints()
      end

      local header = CreateFrame("Frame", nil, frame, "DialogHeaderTemplate")
      if header:GetNumPoints() == 0 then
         header:SetPoint("TOP", 0, 12)
      end

      local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
      closeButton:SetPoint("TOPRIGHT", -4, -4)
      closeButton:SetScript("OnClick", function()
         frame:Hide()
      end)

      -- the plate sizes itself to its text
      SetTitle = function(text)
         if header.Setup then
            header:Setup(text)
         else
            header.Text:SetText(text)
         end
      end
   end

   local function CreateBasicChrome()
      frame = CreateFrame("Frame", FRAME_NAME, UIParent, "BasicFrameTemplateWithInset")

      -- a long profile name is cut short before the close button
      local titleText = frame.TitleText or frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      titleText:ClearAllPoints()
      titleText:SetPoint("TOPLEFT", 28, -5)
      titleText:SetPoint("TOPRIGHT", -28, -5)
      titleText:SetJustifyH("CENTER")
      titleText:SetWordWrap(false)

      SetTitle = function(text)
         titleText:SetText(text)
      end
   end

   local function CreateWindow()
      if UsesDialogChrome() then
         CreateDialogChrome()
      else
         CreateBasicChrome()
      end
      frame:Hide()
      frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
      frame:SetFrameStrata(STANDALONE_STRATA)
      frame:SetToplevel(true)
      frame:SetClampedToScreen(true)
      frame:SetMovable(true)
      frame:SetResizable(true)
      frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
      frame:SetDontSavePosition(true) -- moving & resizing only last until it's closed
      frame:EnableMouse(true)
      table.insert(UISpecialFrames, frame:GetName())

      -- Alt+Z closes every Escape-closable window (this one included) just before hiding the UI. One the
      -- player had open comes back with the UI, where it was, unless the manager closed itself.
      local reopenWithUI = false
      UIParent:HookScript("OnHide", function()
         reopenWithUI = not frame:IsShown() and hiddenAt == GetTime() and not dismissed
      end)
      UIParent:HookScript("OnShow", function()
         if reopenWithUI then
            reopenWithUI = false
            frame:Show()
            Window.Undock() -- its picker was closed too
            Window.Refresh()
         end
      end)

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

      -- opens the options window, leaving the manager & any picker open
      local optionsButton = CreateFrame("Button", nil, frame)
      optionsButton:SetSize(20, 20)
      optionsButton:SetPoint("TOPRIGHT", -12, -30)
      optionsButton:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
      optionsButton:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton", "ADD")
      optionsButton:SetScript("OnClick", function()
         if Window.onOptionsClick then
            Window.onOptionsClick()
         end
      end)
      optionsButton:SetScript("OnEnter", function(self)
         GameTooltip:SetOwner(self, "ANCHOR_TOP")
         GameTooltip:SetText("Options", 1, 1, 1)
         GameTooltip:Show()
      end)
      optionsButton:SetScript("OnLeave", GameTooltip_Hide)

      primaryButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
      primaryButton:SetSize(110, 22)
      primaryButton:SetPoint("RIGHT", optionsButton, "LEFT", -6, 0)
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

      -- the editor sits over one row's text, and rows are reused while scrolling, so scrolling ends the edit
      listBox:RegisterCallback(BaseScrollBoxEvents.OnScroll, function()
         if FinishEdit(true) then
            C_Timer.After(0, Window.Refresh)
         end
      end, frame)

      frame:SetScript("OnHide", function()
         -- only its parent was hidden (the picker, or the whole UI), not the manager itself
         if frame:IsShown() then
            return
         end

         hiddenAt = GetTime()
         FinishEdit(true)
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

      FinishEdit(true) -- saved before the rows under the editor change

      local p = FCM.GetProfile()
      if type(selectedFilter) == "number" and not Store.GetFolder(p, selectedFilter) then
         selectedFilter = "all" -- its folder was deleted (or belongs to another profile)
      end

      sidebarBox:SetDataProvider(CreateDataProvider(BuildSidebarEntries(p)), ScrollBoxConstants.RetainScrollPosition)
      listBox:SetDataProvider(CreateDataProvider(Store.Filter(p, selectedFilter, GetSearchText())),
         ScrollBoxConstants.RetainScrollPosition)

      SetTitle("Favorite Colors (" .. FCM.GetProfileName() .. ")")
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

   -- Docked, the manager is a child of the picker (`anchor`): the picker counts clicks on it as clicks
   -- on itself (instead of cancelling & closing), and it shares the picker's strata, which an Ace color
   -- option raises above its own options window. On its own, it's a regular window of UIParent.
   local function SetHost(host, strata)
      frame:SetParent(host)
      frame:SetFrameStrata(strata)
      frame:Raise()
   end

   -- `mode` is "standalone" (centered) or "docked" (to the right of `anchor`); always at the default size
   function Window.Open(newMode, anchor)
      if not frame then
         CreateWindow()
      end

      dismissed = false
      clickAwayPaused = false -- the picker listens for clicks again whenever it's shown

      frame:ClearAllPoints()
      if newMode == "docked" then
         SetHost(anchor, anchor:GetFrameStrata())
         frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", DOCK_GAP, 0)

         -- a menu, popup or the options window that's still open keeps this picker's click-away paused too
         if pauseCount > 0 and anchor:IsShown() then
            anchor:UnregisterEvent("GLOBAL_MOUSE_DOWN")
            clickAwayPaused = true
         end
      else
         SetHost(UIParent, STANDALONE_STRATA)
         frame:SetPoint("CENTER")
      end
      frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)

      frame:Show()
      Window.SetMode(newMode)
      Window.Refresh()
   end

   -- back to standalone mode when the picker closes, staying where it is on the screen
   function Window.Undock()
      if not frame then
         return
      end

      if frame:GetParent() ~= UIParent then
         local left, top, scale = frame:GetLeft(), frame:GetTop(), frame:GetEffectiveScale()
         SetHost(UIParent, STANDALONE_STRATA)
         frame:ClearAllPoints()
         if left and top then
            local toUIParent = scale / frame:GetEffectiveScale()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * toUIParent, top * toUIParent)
         else
            frame:SetPoint("CENTER")
         end
      end

      if frame:IsShown() then
         Window.SetMode("standalone")
      end
   end

   -- closed by the manager itself (/fcm, or with the picker it opened with), so Alt+Z won't bring it back
   function Window.Close()
      dismissed = true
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
      -- only scrolls when its row is out of view, so clicking a row never moves the list under the mouse
      if not FindRow(id) then
         listBox:ScrollToElementDataByPredicate(function(data)
            return data.id == id
         end, ScrollBoxConstants.AlignCenter)
      end
   end

   -- edits a favorite's "name" or "desc" in place (scrolling it into view first)
   Window.StartEdit = StartEdit
end)
