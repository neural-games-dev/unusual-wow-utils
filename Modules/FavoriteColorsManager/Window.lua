-- Wrapped as an Unusual WoW Utils module: this only runs when "FavoriteColorsManager" is enabled.
--
-- The manager UI: a search box & primary button along the top, a folder sidebar on the left and the
-- favorites list on the right. Used in two places:
--   1. Embedded inside the Favorite Colors Manager -> Favorites tab of the UwU super frame (/fcm).
--   2. As a separate floating window docked beside the game's ColorPickerFrame when another addon opens it.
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
   local DOCK_GAP = 4 -- between the picker's right edge & the docked window
   local DOCKED_FRAME_NAME = "UWU_FavoriteColorsManagerFrame" -- global name so Escape closes it (UISpecialFrames)
   local WIDGET_TYPE = "UWU-FCMManager"
   local DEFAULT_EMBEDDED_HEIGHT = 480

   local PRIMARY_LABELS = { standalone = "Add", docked = "Save Current" }
   local FULL_TOOLTIP = "You have " .. Store.MAX_FAVORITES
      .. " favorites, the most you can keep. Delete one to add another."

   local dockedFrame, dockedView, SetDockedTitle
   local embeddedViews = {} -- acquired AceGUI widget views
   local activeView -- whichever view the user interacted with last
   local dismissed = false -- closed by the manager itself (see Window.CloseDocked)
   local hiddenAt -- GetTime() of the docked frame's last hide, to tell an Alt+Z close from others

   -- defined in the EDITING section, used by the rows
   local ShowFavoriteMenu, ShowFolderMenu, PausePickerClickAway, ResumePickerClickAway

   -- set by FavoriteColorsManager.lua
   Window.onPrimaryClick = nil -- function()
   Window.onSwatchClick = nil -- function(fav)
   Window.onOptionsClick = nil -- function()

   local function GetTargetView()
      if activeView and activeView.frame and activeView.frame:IsShown() then
         return activeView
      end
      if dockedView and dockedFrame and dockedFrame:IsShown() then
         return dockedView
      end
      for view in pairs(embeddedViews) do
         if view.frame:IsShown() then
            return view
         end
      end
      return dockedView
   end

   local function ForEachView(fn)
      if dockedView then
         fn(dockedView)
      end
      for view in pairs(embeddedViews) do
         fn(view)
      end
   end

   --## ======================================================================
   --## EMBEDDED MATERIAL THEME HELPERS
   --## ======================================================================
   local function StopPixelSnapping(region)
      if region.SetSnapToPixelGrid then
         region:SetSnapToPixelGrid(false)
         region:SetTexelSnappingBias(0)
      end
   end

   local function AttachFlatSurface(frame, left, top, right, bottom)
      local fill = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
      fill:SetPoint("TOPLEFT", frame, "TOPLEFT", left or 0, top or 0)
      fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", right or 0, bottom or 0)
      StopPixelSnapping(fill)

      local edges = {}
      local topEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
      if PixelUtil and PixelUtil.SetHeight then
         PixelUtil.SetHeight(topEdge, 1, 1)
      else
         topEdge:SetHeight(1)
      end
      topEdge:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
      topEdge:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
      edges[1] = topEdge

      local bottomEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
      if PixelUtil and PixelUtil.SetHeight then
         PixelUtil.SetHeight(bottomEdge, 1, 1)
      else
         bottomEdge:SetHeight(1)
      end
      bottomEdge:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
      bottomEdge:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
      edges[2] = bottomEdge

      local leftEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
      if PixelUtil and PixelUtil.SetWidth then
         PixelUtil.SetWidth(leftEdge, 1, 1)
      else
         leftEdge:SetWidth(1)
      end
      leftEdge:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
      leftEdge:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
      edges[3] = leftEdge

      local rightEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
      if PixelUtil and PixelUtil.SetWidth then
         PixelUtil.SetWidth(rightEdge, 1, 1)
      else
         rightEdge:SetWidth(1)
      end
      rightEdge:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
      rightEdge:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
      edges[4] = rightEdge

      for _, edge in ipairs(edges) do
         StopPixelSnapping(edge)
      end

      return function(cBg, cBorder)
         fill:SetColorTexture(cBg[1], cBg[2], cBg[3], cBg[4] or 1)
         for _, edge in ipairs(edges) do
            edge:SetColorTexture(cBorder[1], cBorder[2], cBorder[3], cBorder[4] or 1)
         end
      end
   end

   local function StyleFlatButton(btn, isPrimary)
      local T = UWU.THEME
      if not T then
         return
      end
      local name = btn.GetName and btn:GetName()
      for _, key in ipairs({ "Left", "Middle", "Right" }) do
         local tex = btn[key] or (name and _G[name .. key])
         if tex and tex.SetAlpha then
            tex:SetAlpha(0)
         end
      end
      for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
         local tex = btn[getter] and btn[getter](btn)
         if tex and tex.SetAlpha then
            tex:SetAlpha(0)
         end
      end

      local setSurfaceColors = AttachFlatSurface(btn)

      local function ApplyState(hovered)
         local enabled = btn:IsEnabled()
         local cBg, cBorder
         if not enabled then
            cBg, cBorder = T.bgSurface, T.borderSubtle
         elseif isPrimary then
            cBg = hovered and T.accent or T.accentMuted
            cBorder = hovered and T.accentHover or T.accent
         else
            cBg = hovered and T.bgHover or T.bgElevated
            cBorder = hovered and T.accent or T.borderStrong
         end
         setSurfaceColors(cBg, cBorder)
         local fs = btn:GetFontString()
         if fs then
            local tc = enabled and T.textPrimary or T.textDisabled
            fs:SetTextColor(tc[1], tc[2], tc[3], 1)
         end
      end

      ApplyState(false)
      btn:HookScript("OnEnter", function()
         ApplyState(true)
      end)
      btn:HookScript("OnLeave", function()
         ApplyState(false)
      end)
      hooksecurefunc(btn, "SetEnabled", function()
         ApplyState(btn:IsMouseOver())
      end)
   end

   local function StyleFlatEditBox(box)
      local T = UWU.THEME
      if not T then
         return
      end
      local name = box.GetName and box:GetName()
      for _, key in ipairs({ "Left", "Middle", "Mid", "Right" }) do
         local tex = box[key] or (name and _G[name .. key])
         if tex and tex.SetAlpha then
            tex:SetAlpha(0)
         end
      end

      local setSurfaceColors = AttachFlatSurface(box, -4, 0, 2, 0)
      setSurfaceColors(T.bgElevated, T.borderSubtle)
      box:SetTextColor(T.textPrimary[1], T.textPrimary[2], T.textPrimary[3], 1)

      box:HookScript("OnEditFocusGained", function()
         setSurfaceColors(T.bgElevated, T.accent)
      end)
      box:HookScript("OnEditFocusLost", function()
         setSurfaceColors(T.bgElevated, T.borderSubtle)
      end)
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
      activeView = row.view
      if Window.onSwatchClick and row.fav then
         Window.onSwatchClick(row.fav)
      end
   end

   -- rows are pooled & reused while scrolling, so their parts are made the first time a row is used
   local function BuildRow(view, row)
      row.view = view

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

      if view.mode == "standalone" and UWU.THEME then
         StyleFlatButton(row.copyButton, false)
         StyleFlatEditBox(row.hexBox)
      end

      row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)

      row.desc = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
      row.desc:SetJustifyH("LEFT")
      row.desc:SetWordWrap(false)
      row.desc:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
      row.desc:SetPoint("RIGHT", row.hexBox, "LEFT", -10, 0)

      if view.mode == "standalone" and UWU.BumpFont then
         UWU.BumpFont(row.name)
         UWU.BumpFont(row.desc)
         UWU.BumpFont(row.hexBox)
         UWU.BumpFont(row.copyButton:GetFontString())
      end

      row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
      row.highlight:SetAllPoints()
      row.highlight:SetColorTexture(1, 1, 1, 0.05)

      -- click the name or description to edit it; right-click for the menu
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      row:SetScript("OnClick", function(self, button)
         activeView = self.view
         if button == "RightButton" then
            ShowFavoriteMenu(self.view, self)
         elseif self.name:IsMouseOver() then
            self.view:StartEdit(self.fav.id, "name")
         elseif self.desc:IsShown() and self.desc:IsMouseOver() then
            self.view:StartEdit(self.fav.id, "desc")
         end
      end)

      row.built = true
   end

   local function InitRow(view, row, fav)
      if not row.built then
         BuildRow(view, row)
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
      local view = self.view
      local entry = self.entry
      activeView = view

      if button == "RightButton" then
         -- only the player's own folders have a menu
         if type(entry.key) == "number" then
            ShowFolderMenu(view, self, entry.key)
         end
      elseif entry.key == "new" then
         view:ShowFolderNamePopup(nil)
      else
         view.selectedFilter = entry.key
         view:Refresh()
      end
   end

   local function InitSidebarRow(view, row, entry)
      if not row.built then
         row.view = view

         row.selected = row:CreateTexture(nil, "BACKGROUND")
         row.selected:SetAllPoints()
         if view.mode == "standalone" and UWU.THEME then
            local T = UWU.THEME
            row.selected:SetColorTexture(T.bgActive[1], T.bgActive[2], T.bgActive[3], 1)
            row.indicator = row:CreateTexture(nil, "ARTWORK")
            row.indicator:SetWidth(2)
            row.indicator:SetPoint("TOPLEFT", 0, -2)
            row.indicator:SetPoint("BOTTOMLEFT", 0, 2)
            row.indicator:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 1)
         else
            row.selected:SetColorTexture(1, 0.82, 0, 0.18)
         end

         row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
         row.label:SetPoint("LEFT", 6, 0)
         row.label:SetJustifyH("LEFT")
         row.label:SetWordWrap(false)

         row.count = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
         row.count:SetPoint("RIGHT", -4, 0)
         row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)

         if view.mode == "standalone" and UWU.BumpFont then
            UWU.BumpFont(row.label)
            UWU.BumpFont(row.count)
         end

         if view.mode == "standalone" and UWU.THEME then
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(UWU.THEME.bgHover[1], UWU.THEME.bgHover[2], UWU.THEME.bgHover[3], 0.8)
         else
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
         end
         row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
         row:SetScript("OnClick", SidebarRow_OnClick)
         row.built = true
      end

      row.entry = entry
      row.label:SetText(entry.label)
      row.count:SetText(entry.count or "")
      row.selected:SetShown(entry.key == view.selectedFilter)
      if row.indicator then
         row.indicator:SetShown(entry.key == view.selectedFilter)
      end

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
   --## EDITING & POPUPS
   --## ======================================================================
   -- The game's picker cancels & closes on any mouse-down outside its own frames. The docked manager is
   -- one of them (see Window.OpenDocked), but our right-click menus & popups aren't, so clicking them would
   -- close the picker (and the manager with it). While any of them is open, that's paused.
   local pauseCount = 0
   local clickAwayPaused = false

   function PausePickerClickAway(forOptionsFrame)
      pauseCount = pauseCount + 1
      if pauseCount == 1
         and ColorPickerFrame:IsShown()
         and (forOptionsFrame or (dockedFrame and dockedFrame:IsShown() and dockedFrame:GetParent() == ColorPickerFrame))
         and (not ColorPickerFrame.IsEventRegistered or ColorPickerFrame:IsEventRegistered("GLOBAL_MOUSE_DOWN"))
      then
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

   -- also for the super frame opened from the docked cog (see FavoriteColorsManager.lua)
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

   local function RestorePopupLayer(popup)
      if popup.uwuPrevStrata then
         popup:SetFrameStrata(popup.uwuPrevStrata)
         popup.uwuPrevStrata = nil
      end
      if popup.uwuPrevLevel then
         popup:SetFrameLevel(popup.uwuPrevLevel)
         popup.uwuPrevLevel = nil
      end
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
      OnHide = function(self)
         RestorePopupLayer(self)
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
      OnHide = function(self)
         RestorePopupLayer(self)
         ResumePickerClickAway()
      end,
   }

   -- Popups triggered from the embedded super frame (FULLSCREEN_DIALOG, level 100+) would otherwise open behind it
   local function ShowPopupForView(view, which, textArg, data)
      PausePickerClickAway()
      local popup = StaticPopup_Show(which, textArg, nil, data)
      if popup and view.mode == "standalone" then
         if popup:GetFrameStrata() ~= "FULLSCREEN_DIALOG" then
            popup.uwuPrevStrata = popup:GetFrameStrata()
            popup:SetFrameStrata("FULLSCREEN_DIALOG")
         end
         local targetLevel = view.frame:GetFrameLevel() + 50
         if popup:GetFrameLevel() < targetLevel then
            popup.uwuPrevLevel = popup:GetFrameLevel()
            popup:SetFrameLevel(targetLevel)
         end
      end
   end

   function ShowFavoriteMenu(view, row)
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
            view:StartEdit(fav.id, "name")
         end)
         root:CreateButton("Edit Description", function()
            view:StartEdit(fav.id, "desc")
         end)

         local moveMenu = root:CreateButton("Move to Folder")
         moveMenu:CreateRadio("Unfiled", IsInFolder, MoveToFolder, "unfiled")
         for _, folder in ipairs(Store.SortedFolders(FCM.GetProfile())) do
            moveMenu:CreateRadio(folder.name, IsInFolder, MoveToFolder, folder.id)
         end

         root:CreateDivider()
         root:CreateButton("Delete", function()
            local p = FCM.GetProfile()
            ShowPopupForView(view, "UWU_FCM_CONFIRM_DELETE", "Delete " .. fav.name .. "?", {
               confirm = function()
                  Store.DeleteFavorite(p, fav.id)
                  Window.Refresh()
               end,
            })
         end)
      end)
   end

   function ShowFolderMenu(view, sidebarRow, folderId)
      local folder = Store.GetFolder(FCM.GetProfile(), folderId)
      if not folder then
         return
      end

      OpenContextMenu(sidebarRow, function(_, root)
         root:CreateTitle(folder.name)
         root:CreateButton("Rename", function()
            view:ShowFolderNamePopup(folderId)
         end)
         root:CreateButton("Delete", function()
            local p = FCM.GetProfile()
            ShowPopupForView(
               view,
               "UWU_FCM_CONFIRM_DELETE",
               "Delete the " .. folder.name .. " folder? Its colors move to Unfiled.",
               {
                  confirm = function()
                     Store.DeleteFolder(p, folderId)
                     Window.Refresh()
                  end,
               }
            )
         end)
      end)
   end

   function Window.ClosePopups()
      StaticPopup_Hide("UWU_FCM_FOLDER_NAME")
      StaticPopup_Hide("UWU_FCM_CONFIRM_DELETE")
   end

   --## ======================================================================
   --## SHARED MANAGER VIEW
   --## ======================================================================
   local function PrimaryButton_OnEnter(self)
      if Store.IsFull(FCM.GetProfile()) then
         GameTooltip:SetOwner(self, "ANCHOR_TOP")
         GameTooltip:SetText(FULL_TOOLTIP, 1, 1, 1, 1, true)
         GameTooltip:Show()
      end
   end

   local function CreateScrollList(parent, extent, initializer)
      local scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
      local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
      scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
      scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)

      local view = CreateScrollBoxListLinearView()
      view:SetElementExtent(extent)
      view:SetElementInitializer("Button", initializer)
      ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
      return scrollBox
   end

   local function CreateManagerView(hostFrame, opts)
      local view = {
         frame = hostFrame,
         mode = opts.mode,
         selectedFilter = "all",
      }

      local topInset = opts.topInset
      local sideInset = opts.sideInset
      local bottomInset = opts.bottomInset

      local rightAnchor
      if opts.showOptionsButton then
         -- opens the super frame on Favorite Colors Manager, leaving the docked manager & picker open
         local optionsButton = CreateFrame("Button", nil, hostFrame)
         optionsButton:SetSize(20, 20)
         optionsButton:SetPoint("TOPRIGHT", -12, -topInset)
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
         rightAnchor = optionsButton
      end

      local primaryButton = CreateFrame("Button", nil, hostFrame, "UIPanelButtonTemplate")
      primaryButton:SetSize(110, 22)
      if rightAnchor then
         primaryButton:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
      else
         primaryButton:SetPoint("TOPRIGHT", -sideInset, -topInset)
      end
      primaryButton:SetText(PRIMARY_LABELS[opts.mode])
      primaryButton:SetMotionScriptsWhileDisabled(true) -- so the "full" tooltip shows while it's greyed out
      primaryButton:SetScript("OnClick", function()
         activeView = view
         if Window.onPrimaryClick then
            Window.onPrimaryClick()
         end
      end)
      primaryButton:SetScript("OnEnter", PrimaryButton_OnEnter)
      primaryButton:SetScript("OnLeave", GameTooltip_Hide)
      view.primaryButton = primaryButton

      local searchBox = CreateFrame("EditBox", nil, hostFrame, "SearchBoxTemplate")
      searchBox:SetHeight(20)
      searchBox:SetPoint("TOPLEFT", sideInset + 8, -topInset)
      searchBox:SetPoint("RIGHT", primaryButton, "LEFT", -10, 0)
      searchBox:SetAutoFocus(false)
      searchBox:HookScript("OnTextChanged", function()
         view:Refresh()
      end)
      view.searchBox = searchBox

      if opts.mode == "standalone" and UWU.THEME then
         StyleFlatButton(primaryButton, true)
         StyleFlatEditBox(searchBox)
      end

      local counter = hostFrame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
      counter:SetPoint("BOTTOMRIGHT", -(sideInset + 16), opts.counterBottomOffset or 9)
      view.counter = counter

      local sidebarBox = CreateScrollList(hostFrame, SIDEBAR_ROW_HEIGHT, function(row, entry)
         InitSidebarRow(view, row, entry)
      end)
      sidebarBox:SetPoint("TOPLEFT", sideInset, -(topInset + 28))
      sidebarBox:SetPoint("BOTTOMLEFT", sideInset, bottomInset)
      sidebarBox:SetWidth(SIDEBAR_WIDTH - 12)
      view.sidebarBox = sidebarBox

      local listBox = CreateScrollList(hostFrame, ROW_HEIGHT, function(row, data)
         InitRow(view, row, data)
      end)
      listBox:SetPoint("TOPLEFT", sidebarBox, "TOPRIGHT", 18, 0)
      listBox:SetPoint("BOTTOMRIGHT", -(sideInset + 12), bottomInset)
      view.listBox = listBox

      local function FindRow(favId)
         return listBox:FindFrameByPredicate(function(_, data)
            return data.id == favId
         end)
      end

      -- One editor per view (rows are pooled), placed over the name or description being edited.
      -- Enter or clicking elsewhere saves, Escape cancels. An empty name is refused by the store (reverts).
      local editor

      function view:FinishEdit(save)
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
         if view:FinishEdit(true) then
            Window.Refresh()
         end
      end

      local function CreateEditor()
         editor = CreateFrame("EditBox", nil, hostFrame, "InputBoxTemplate")
         editor:Hide()
         editor:SetAutoFocus(false)
         editor:SetScript("OnEnterPressed", SaveEdit)
         editor:SetScript("OnEditFocusLost", SaveEdit)
         editor:SetScript("OnEscapePressed", function()
            view:FinishEdit(false)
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
         if view.mode == "standalone" and UWU.BumpFont then
            UWU.BumpFont(editor)
         end

         editor.favId, editor.field = favId, field
         editor:SetText(row.fav[field])
         editor:Show()
         editor:SetFocus()
         editor:HighlightText()
      end

      -- the editor sits over one row's text, and rows are reused while scrolling, so scrolling ends the edit
      listBox:RegisterCallback(BaseScrollBoxEvents.OnScroll, function()
         if view:FinishEdit(true) then
            C_Timer.After(0, function()
               Window.Refresh()
            end)
         end
      end, hostFrame)

      function view:GetSearchText()
         return searchBox:GetText() or ""
      end

      function view:Refresh()
         if not hostFrame:IsShown() then
            return
         end

         view:FinishEdit(true) -- saved before the rows under the editor change

         local p = FCM.GetProfile()
         if type(view.selectedFilter) == "number" and not Store.GetFolder(p, view.selectedFilter) then
            view.selectedFilter = "all" -- its folder was deleted (or belongs to another profile)
         end

         sidebarBox:SetDataProvider(CreateDataProvider(BuildSidebarEntries(p)), ScrollBoxConstants.RetainScrollPosition)
         listBox:SetDataProvider(
            CreateDataProvider(Store.Filter(p, view.selectedFilter, view:GetSearchText())),
            ScrollBoxConstants.RetainScrollPosition
         )

         counter:SetText(#p.favorites .. " / " .. Store.MAX_FAVORITES)
         primaryButton:SetEnabled(not Store.IsFull(p))

         if opts.onRefresh then
            opts.onRefresh()
         end
      end

      function view:ResetFilter()
         view.selectedFilter = "all"
         searchBox:SetText("")
         view:Refresh()
      end

      function view:ShowFavorite(id)
         local p = FCM.GetProfile()
         local fav = Store.GetFavorite(p, id)
         if not hostFrame:IsShown() or not fav then
            return
         end

         local visible = false
         for _, shown in ipairs(Store.Filter(p, view.selectedFilter, view:GetSearchText())) do
            visible = visible or shown.id == id
         end

         if not visible then
            view.selectedFilter = fav.folder or "unfiled"
            searchBox:SetText("")
         end

         view:Refresh()
         -- only scrolls when its row is out of view, so clicking a row never moves the list under the mouse
         if not FindRow(id) then
            listBox:ScrollToElementDataByPredicate(function(data)
               return data.id == id
            end, ScrollBoxConstants.AlignCenter)
         end
      end

      function view:StartEdit(favId, field)
         view:FinishEdit(true)
         view:ShowFavorite(favId) -- scrolls it into view if it isn't
         -- next frame, once any scrolling (which ends edits) has settled
         C_Timer.After(0, function()
            PlaceEditor(favId, field)
         end)
      end

      -- `folderId` nil makes a new folder
      function view:ShowFolderNamePopup(folderId)
         local p = FCM.GetProfile()
         local folder = folderId and Store.GetFolder(p, folderId)
         local prompt = folder and ("Rename the " .. folder.name .. " folder:") or "Name the new folder:"

         ShowPopupForView(view, "UWU_FCM_FOLDER_NAME", prompt, {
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

      return view
   end

   --## ======================================================================
   --## EMBEDDED ACEGUI WIDGET (Favorite Colors Manager -> Favorites tab)
   --## ======================================================================
   do
      local AceGUI = LibStub("AceGUI-3.0")

      local function FitScrollHeight(widget)
         local content = widget.frame:GetParent()
         local scrollFrame = content and content:GetParent()
         local scrollHeight = scrollFrame and scrollFrame:GetHeight()
         if scrollHeight and scrollHeight > 200 then
            local target = math.max(320, math.floor(scrollHeight - 22))
            if math.abs((widget.frame:GetHeight() or 0) - target) > 2 then
               widget:SetHeight(target)
               if widget.parent and widget.parent.DoLayout then
                  widget.parent:DoLayout()
               end
            end
         end
      end

      local methods = {
         OnAcquire = function(self)
            self:SetHeight(DEFAULT_EMBEDDED_HEIGHT)
            self.frame:Show()
            embeddedViews[self.view] = true
            self.view:Refresh()
         end,
         OnRelease = function(self)
            self.view:FinishEdit(true)
            embeddedViews[self.view] = nil
            if activeView == self.view then
               activeView = nil
            end
            self.frame:Hide()
            self.frame:ClearAllPoints()
         end,
         OnWidthSet = function(self, width)
            if width and width > 0 then
               self.frame:SetWidth(width)
               FitScrollHeight(self)
               self.view:Refresh()
            end
         end,
         SetText = function() end,
         SetFontObject = function() end,
      }

      AceGUI:RegisterWidgetType(WIDGET_TYPE, function()
         local container = CreateFrame("Frame", nil, UIParent)
         local view = CreateManagerView(container, {
            mode = "standalone",
            topInset = 4,
            sideInset = 2,
            bottomInset = 22,
            counterBottomOffset = 4,
            showOptionsButton = false,
         })

         local widget = {
            type = WIDGET_TYPE,
            frame = container,
            view = view,
         }
         for name, fn in pairs(methods) do
            widget[name] = fn
         end

         container:SetScript("OnShow", function()
            C_Timer.After(0, function()
               if container:IsShown() then
                  FitScrollHeight(widget)
                  view:Refresh()
               end
            end)
         end)

         return AceGUI:RegisterAsWidget(widget)
      end, 1)
   end

   --## ======================================================================
   --## DOCKED FLOATING WINDOW (beside ColorPickerFrame)
   --## ======================================================================
   -- WoW Forever's own windows (the color picker among them) have a bronze dialog border, so there the
   -- docked manager is built like the picker: its border & title plate templates, and its border layout.
   local function UsesDialogChrome()
      local GetTemplateInfo = C_XMLUtil and C_XMLUtil.GetTemplateInfo
      return UWU.IS_FOREVER and GetTemplateInfo ~= nil
         and GetTemplateInfo("DialogBorderTemplate") ~= nil and GetTemplateInfo("DialogHeaderTemplate") ~= nil
   end

   local function CreateDialogChrome()
      dockedFrame = CreateFrame("Frame", DOCKED_FRAME_NAME, UIParent)
      dockedFrame.layoutType = ColorPickerFrame.layoutType -- read by the border as it's made, as the picker's is

      dockedFrame.Border = CreateFrame("Frame", nil, dockedFrame, "DialogBorderTemplate")
      if dockedFrame.Border:GetNumPoints() == 0 then
         dockedFrame.Border:SetAllPoints()
      end

      local header = CreateFrame("Frame", nil, dockedFrame, "DialogHeaderTemplate")
      if header:GetNumPoints() == 0 then
         header:SetPoint("TOP", 0, 12)
      end

      local closeButton = CreateFrame("Button", nil, dockedFrame, "UIPanelCloseButton")
      closeButton:SetPoint("TOPRIGHT", -4, -4)
      closeButton:SetScript("OnClick", function()
         dockedFrame:Hide()
      end)

      -- the plate sizes itself to its text
      SetDockedTitle = function(text)
         if header.Setup then
            header:Setup(text)
         else
            header.Text:SetText(text)
         end
      end
   end

   local function CreateBasicChrome()
      dockedFrame = CreateFrame("Frame", DOCKED_FRAME_NAME, UIParent, "BasicFrameTemplateWithInset")

      -- a long profile name is cut short before the close button
      local titleText = dockedFrame.TitleText or dockedFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      titleText:ClearAllPoints()
      titleText:SetPoint("TOPLEFT", 28, -5)
      titleText:SetPoint("TOPRIGHT", -28, -5)
      titleText:SetJustifyH("CENTER")
      titleText:SetWordWrap(false)

      SetDockedTitle = function(text)
         titleText:SetText(text)
      end
   end

   local function CreateDockedWindow()
      if UsesDialogChrome() then
         CreateDialogChrome()
      else
         CreateBasicChrome()
      end
      dockedFrame:Hide()
      dockedFrame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
      dockedFrame:SetToplevel(true)
      dockedFrame:SetClampedToScreen(true)
      dockedFrame:SetMovable(true)
      dockedFrame:SetResizable(true)
      dockedFrame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
      dockedFrame:SetDontSavePosition(true) -- moving & resizing only last until it's closed
      dockedFrame:EnableMouse(true)
      table.insert(UISpecialFrames, dockedFrame:GetName())

      -- Alt+Z closes every Escape-closable window (this one included) just before hiding the UI. One the
      -- player had open comes back with the UI, unless the manager closed itself.
      local reopenWithUI = false
      UIParent:HookScript("OnHide", function()
         reopenWithUI = not dockedFrame:IsShown() and hiddenAt == GetTime() and not dismissed
      end)
      UIParent:HookScript("OnShow", function()
         if reopenWithUI then
            reopenWithUI = false
            if ColorPickerFrame:IsShown() then
               dockedFrame:Show()
               dockedView:Refresh()
            end
         end
      end)

      -- drag by the title bar
      local titleBar = CreateFrame("Frame", nil, dockedFrame)
      titleBar:SetPoint("TOPLEFT", 4, 0)
      titleBar:SetPoint("TOPRIGHT", -28, 0)
      titleBar:SetHeight(24)
      titleBar:EnableMouse(true)
      titleBar:RegisterForDrag("LeftButton")
      titleBar:SetScript("OnDragStart", function()
         dockedFrame:StartMoving()
      end)
      titleBar:SetScript("OnDragStop", function()
         dockedFrame:StopMovingOrSizing()
      end)

      local grip = CreateFrame("Button", nil, dockedFrame)
      grip:SetSize(16, 16)
      grip:SetPoint("BOTTOMRIGHT", -4, 4)
      grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
      grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
      grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
      grip:SetScript("OnMouseDown", function()
         dockedFrame:StartSizing("BOTTOMRIGHT")
      end)
      grip:SetScript("OnMouseUp", function()
         dockedFrame:StopMovingOrSizing()
      end)

      dockedView = CreateManagerView(dockedFrame, {
         mode = "docked",
         topInset = 30,
         sideInset = 10,
         bottomInset = 26,
         counterBottomOffset = 9,
         showOptionsButton = true,
         onRefresh = function()
            SetDockedTitle("Favorite Colors (" .. FCM.GetProfileName() .. ")")
         end,
      })

      dockedFrame:SetScript("OnHide", function()
         -- only its parent was hidden (the picker, or the whole UI), not the manager itself
         if dockedFrame:IsShown() then
            return
         end

         hiddenAt = GetTime()
         dockedView:FinishEdit(true)
         if activeView == dockedView then
            activeView = nil
         end
      end)
   end

   --## ======================================================================
   --## API
   --## ======================================================================
   function Window.Refresh()
      ForEachView(function(view)
         view:Refresh()
      end)
   end

   -- back to "All" with an empty search (after a profile switch)
   function Window.ResetFilter()
      ForEachView(function(view)
         view:ResetFilter()
      end)
   end

   -- Docked, the floating window is a child of the picker (`anchor`): the picker counts clicks on it as
   -- clicks on itself (instead of cancelling & closing), and it shares the picker's strata.
   function Window.SyncDockedPlacement(anchor, placeOnLeft)
      if not (dockedFrame and dockedFrame:IsShown() and anchor) then
         return
      end
      dockedFrame:SetFrameStrata(anchor:GetFrameStrata())
      dockedFrame:Raise()
      dockedFrame:ClearAllPoints()
      if placeOnLeft then
         dockedFrame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -DOCK_GAP, 0)
      else
         dockedFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", DOCK_GAP, 0)
      end
   end

   function Window.OpenDocked(anchor, placeOnLeft)
      if not dockedFrame then
         CreateDockedWindow()
      end

      dismissed = false
      clickAwayPaused = false -- the picker listens for clicks again whenever it's shown

      dockedFrame:ClearAllPoints()
      dockedFrame:SetParent(anchor)
      dockedFrame:SetFrameStrata(anchor:GetFrameStrata())
      dockedFrame:Raise()
      if placeOnLeft then
         dockedFrame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -DOCK_GAP, 0)
      else
         dockedFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", DOCK_GAP, 0)
      end
      dockedFrame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)

      -- a menu, popup or the super frame that's still open keeps this picker's click-away paused too
      if pauseCount > 0 and anchor:IsShown() then
         anchor:UnregisterEvent("GLOBAL_MOUSE_DOWN")
         clickAwayPaused = true
      end

      dockedFrame:Show()
      dockedView:Refresh()
   end

   -- closed with the picker it opened with, so Alt+Z won't bring it back
   function Window.CloseDocked()
      dismissed = true
      clickAwayPaused = false
      if dockedFrame then
         dockedFrame:Hide()
      end
   end

   function Window.IsDockedShown()
      return dockedFrame ~= nil and dockedFrame:IsShown()
   end

   function Window.IsEmbeddedShown()
      for view in pairs(embeddedViews) do
         if view.frame:IsShown() then
            return true
         end
      end
      return false
   end

   function Window.IsShown()
      return Window.IsDockedShown() or Window.IsEmbeddedShown()
   end

   function Window.GetMode()
      local view = GetTargetView()
      return view and view.mode or nil
   end

   function Window.ShowFavorite(id)
      local view = GetTargetView()
      if view then
         view:ShowFavorite(id)
      end
   end

   function Window.StartEdit(favId, field)
      local view = GetTargetView()
      if view then
         view:StartEdit(favId, field)
      end
   end
end)
