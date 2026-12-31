-- SuperFrame.lua
-- Flat Material dark UI shell with Goth-Punk Crimson Red accents for Unusual WoW Utils.
-- Hosts the left vertical navigation rail and an AceGUI SimpleGroup content container fed by
-- AceConfigDialog, plus scoped, reversible skinning for inner AceGUI widgets.

local addonName, UWU = ...
local unpack = unpack or table.unpack

local SUPER_FRAME_NAME = "UWU_SuperFrame"
local DEFAULT_WIDTH, DEFAULT_HEIGHT = 760, 680
local MIN_WIDTH, MIN_HEIGHT = 620, 520
local MAX_WIDTH, MAX_HEIGHT = 1200, 900
local HEADER_HEIGHT = 46
local NAV_WIDTH = 218
local NAV_ITEM_HEIGHT = 32
local NAV_PADDING = 8
local CONTENT_PADDING = 14
local SHADOW_LAYERS = 5
local SHADOW_ALPHA = 0.06
local SHADOW_OFFSET = 2

local FLAT_TEXTURE = "Interface\\Buttons\\WHITE8X8"
local FLAT_BACKDROP = {
   bgFile = FLAT_TEXTURE,
   edgeFile = FLAT_TEXTURE,
   edgeSize = 1,
}

UWU.THEME = {
   backdrop = FLAT_BACKDROP,
   flatTexture = FLAT_TEXTURE,
   bgBase = { 0.067, 0.059, 0.075, 0.97 },       -- #110F13
   bgSurface = { 0.090, 0.075, 0.094, 1 },       -- #171318
   bgElevated = { 0.125, 0.098, 0.118, 1 },      -- #20191E
   bgHover = { 0.169, 0.102, 0.125, 1 },         -- #2B1A20
   bgActive = { 0.212, 0.078, 0.118, 1 },        -- #36141E
   borderSubtle = { 0.180, 0.110, 0.137, 1 },    -- #2E1C23
   borderStrong = { 0.431, 0.106, 0.184, 1 },    -- #6E1B2F
   accent = { 0.851, 0.118, 0.255, 1 },          -- #D91E41
   accentHover = { 0.937, 0.176, 0.322, 1 },     -- #EF2D52
   accentMuted = { 0.478, 0.078, 0.157, 1 },     -- #7A1428
   textPrimary = { 0.957, 0.933, 0.941, 1 },     -- #F4EEF0
   textSecondary = { 0.702, 0.635, 0.659, 1 },   -- #B3A2A8
   textDisabled = { 0.400, 0.345, 0.365, 1 },    -- #66585D
}

local T = UWU.THEME

local function UnpackColor(c, alphaOverride)
   return c[1], c[2], c[3], alphaOverride or c[4] or 1
end

local function ApplyFlatBackdrop(frame, bgColor, borderColor)
   if not frame.SetBackdrop then
      return
   end
   frame:SetBackdrop(FLAT_BACKDROP)
   frame:SetBackdropColor(UnpackColor(bgColor))
   frame:SetBackdropBorderColor(UnpackColor(borderColor))
end

local function AddShadow(parent)
   for i = 1, SHADOW_LAYERS do
      local layer = CreateFrame("Frame", nil, parent, "BackdropTemplate")
      layer:SetFrameLevel(math.max(0, parent:GetFrameLevel() - i))
      layer:SetPoint("TOPLEFT", parent, "TOPLEFT", -i, i - SHADOW_OFFSET)
      layer:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", i, -i - SHADOW_OFFSET)
      layer:SetBackdrop({ bgFile = FLAT_TEXTURE })
      layer:SetBackdropColor(0, 0, 0, SHADOW_ALPHA)
   end
end

--## ==========================================================================
--## SCOPED REVERSIBLE ACEGUI SKINNING
--## ==========================================================================
-- AceGUI pools widgets globally across addons. Every widget skinned while inside
-- UWU_SuperFrame saves its original visuals in `widget.uwuSkin` and restores them
-- inside `OnRelease` before returning to the pool.

local function SetShownSaved(region, shown, savedList)
   if region and region.IsShown then
      savedList[region] = region:IsShown()
      region:SetShown(shown)
   end
end

local function RestoreRegions(savedList)
   for region, wasShown in pairs(savedList) do
      if region.SetShown then
         region:SetShown(wasShown)
      end
   end
end

local function SetAlphaSaved(region, alpha, savedList)
   if region and region.SetAlpha and region.GetAlpha then
      savedList[region] = region:GetAlpha()
      region:SetAlpha(alpha)
   end
end

local function RestoreAlphas(savedList)
   for region, prevAlpha in pairs(savedList) do
      if region.SetAlpha then
         region:SetAlpha(prevAlpha)
      end
   end
end

local function StopPixelSnapping(region)
   if region.SetSnapToPixelGrid then
      region:SetSnapToPixelGrid(false)
      region:SetTexelSnappingBias(0)
   end
end

local function SetPixelHeight(region, height)
   if PixelUtil and PixelUtil.SetHeight then
      PixelUtil.SetHeight(region, height, 1)
   else
      region:SetHeight(height)
   end
end

local function SetPixelWidth(region, width)
   if PixelUtil and PixelUtil.SetWidth then
      PixelUtil.SetWidth(region, width, 1)
   else
      region:SetWidth(width)
   end
end

-- Pure Texture-based flat surface drawn directly on `frame` in BACKGROUND/BORDER,
-- so it never creates a child Frame whose FrameLevel can drift above FontStrings.
local function CreateFlatSurface(frame)
   local fill = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
   local topEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
   local bottomEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
   local leftEdge = frame:CreateTexture(nil, "BORDER", nil, -8)
   local rightEdge = frame:CreateTexture(nil, "BORDER", nil, -8)

   StopPixelSnapping(fill)
   SetPixelHeight(topEdge, 1)
   topEdge:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
   topEdge:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)

   SetPixelHeight(bottomEdge, 1)
   bottomEdge:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
   bottomEdge:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)

   SetPixelWidth(leftEdge, 1)
   leftEdge:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
   leftEdge:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)

   SetPixelWidth(rightEdge, 1)
   rightEdge:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
   rightEdge:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)

   local edges = { topEdge, bottomEdge, leftEdge, rightEdge }
   for _, edge in ipairs(edges) do
      StopPixelSnapping(edge)
   end

   return {
      fill = fill,
      SetBounds = function(_, topLeftTarget, topLeftPoint, x1, y1, bottomRightTarget, bottomRightPoint, x2, y2)
         fill:ClearAllPoints()
         fill:SetPoint("TOPLEFT", topLeftTarget, topLeftPoint, x1, y1)
         fill:SetPoint("BOTTOMRIGHT", bottomRightTarget, bottomRightPoint, x2, y2)
      end,
      SetColors = function(_, bg, border)
         fill:SetColorTexture(UnpackColor(bg))
         for _, edge in ipairs(edges) do
            edge:SetColorTexture(UnpackColor(border))
         end
      end,
      SetShown = function(_, shown)
         fill:SetShown(shown)
         for _, edge in ipairs(edges) do
            edge:SetShown(shown)
         end
      end,
   }
end

local function SaveBackdrop(frame)
   if not frame.GetBackdrop then
      return nil
   end
   return {
      backdrop = frame:GetBackdrop(),
      bg = { frame:GetBackdropColor() },
      border = { frame:GetBackdropBorderColor() },
   }
end

local function RestoreBackdrop(frame, saved)
   if not saved or not frame.SetBackdrop then
      return
   end
   frame:SetBackdrop(saved.backdrop)
   if saved.backdrop then
      frame:SetBackdropColor(unpack(saved.bg))
      frame:SetBackdropBorderColor(unpack(saved.border))
   end
end

local FONT_BUMP = 1

local function BumpRegionFont(region)
   if not (region and region.GetFont and region.SetFont) then
      return false
   end
   local path, size, flags = region:GetFont()
   if not (path and size) or region.uwuBumpedSize == size then
      return false
   end
   region.uwuOrigFont = { path, size, flags }
   local targetSize = size + FONT_BUMP
   region:SetFont(path, targetSize, flags)
   region.uwuBumpedSize = select(2, region:GetFont()) or targetSize
   return true
end

local function RestoreRegionFont(region)
   if region and region.uwuOrigFont and region.SetFont then
      region:SetFont(unpack(region.uwuOrigFont))
      region.uwuOrigFont = nil
      region.uwuBumpedSize = nil
   end
end

local function WalkFonts(frame, fn)
   if not frame then
      return false
   end
   local changed = false
   if frame.GetObjectType and frame:GetObjectType() == "EditBox" then
      if fn(frame) then
         changed = true
      end
   end
   if frame.GetRegions then
      for _, region in ipairs({ frame:GetRegions() }) do
         if region.GetObjectType and region:GetObjectType() == "FontString" then
            if fn(region) then
               changed = true
            end
         end
      end
   end
   if frame.GetChildren then
      for _, child in ipairs({ frame:GetChildren() }) do
         if WalkFonts(child, fn) then
            changed = true
         end
      end
   end
   return changed
end

UWU.BumpFont = BumpRegionFont

local function WrapRelease(widget, unskinFn)
   widget.uwuReleaseCallbacks = widget.uwuReleaseCallbacks or {}
   table.insert(widget.uwuReleaseCallbacks, unskinFn)

   if widget.uwuReleaseWrapped then
      return
   end
   widget.uwuReleaseWrapped = true
   local origRelease = widget.OnRelease
   widget.OnRelease = function(self, ...)
      local cbs = self.uwuReleaseCallbacks
      if cbs then
         self.uwuReleaseCallbacks = nil
         for _, fn in ipairs(cbs) do
            fn(self)
         end
      end
      if origRelease then
         return origRelease(self, ...)
      end
   end
end

local function SyncTabButton(tab)
   if not tab.uwuOverlay then
      return
   end

   local name = tab:GetName()
   for _, suffix in ipairs({
      "Left", "Middle", "Right",
      "LeftDisabled", "MiddleDisabled", "RightDisabled",
   }) do
      local tex = tab[suffix] or (name and _G[name .. suffix])
      if tex then
         tex:Hide()
      end
   end

   local text = tab.Text or (name and _G[name .. "Text"]) or tab:GetFontString()
   if text then
      text:ClearAllPoints()
      text:SetPoint("CENTER", tab, "CENTER", 0, 0)
      if tab.disabled then
         text:SetTextColor(UnpackColor(T.textDisabled))
      elseif tab.selected then
         text:SetTextColor(UnpackColor(T.textPrimary))
      else
         text:SetTextColor(UnpackColor(T.textSecondary))
      end
      BumpRegionFont(text)
   end

   if tab.selected then
      tab.uwuUnderline:SetColorTexture(UnpackColor(T.accent))
      tab.uwuUnderline:Show()
      tab.uwuOverlay:SetColorTexture(UnpackColor(T.bgActive, 0.7))
   elseif tab.uwuHovered and not tab.disabled then
      tab.uwuUnderline:SetColorTexture(UnpackColor(T.accentMuted))
      tab.uwuUnderline:Show()
      tab.uwuOverlay:SetColorTexture(UnpackColor(T.bgHover, 0.8))
   else
      tab.uwuUnderline:Hide()
      tab.uwuOverlay:SetColorTexture(0, 0, 0, 0)
   end
end

local function SyncTabGroupTabs(widget)
   if not widget.tabs then
      return
   end
   for _, tab in ipairs(widget.tabs) do
      if tab:IsShown() then
         if not tab.uwuOverlay then
            tab.uwuOverlay = tab:CreateTexture(nil, "BACKGROUND")
            tab.uwuOverlay:SetPoint("TOPLEFT", 2, -2)
            tab.uwuOverlay:SetPoint("BOTTOMRIGHT", -2, 2)

            tab.uwuUnderline = tab:CreateTexture(nil, "OVERLAY")
            tab.uwuUnderline:SetHeight(2)
            tab.uwuUnderline:SetPoint("BOTTOMLEFT", 4, 1)
            tab.uwuUnderline:SetPoint("BOTTOMRIGHT", -4, 1)

            tab:HookScript("OnEnter", function(self)
               self.uwuHovered = true
               if widget.uwuSkinned then
                  SyncTabButton(self)
               end
            end)
            tab:HookScript("OnLeave", function(self)
               self.uwuHovered = false
               if widget.uwuSkinned then
                  SyncTabButton(self)
               end
            end)
         end

         local hl = tab.GetHighlightTexture and tab:GetHighlightTexture()
         if hl then
            if not tab.uwuSkinHighlightTex and hl.GetTexture then
               tab.uwuSkinHighlightTex = hl:GetTexture()
            end
            if hl.SetTexture then
               hl:SetTexture(nil)
            end
            hl:SetAlpha(0)
            hl:Hide()
         end

         tab.uwuOverlay:Show()
         SyncTabButton(tab)
      end
   end
end

local function SkinTabGroup(widget)
   if not widget.uwuSkinned then
      widget.uwuSkinned = true
      widget.uwuSkin = {
         borderBackdrop = SaveBackdrop(widget.border),
      }
      ApplyFlatBackdrop(widget.border, T.bgSurface, T.borderSubtle)

      if not widget.uwuTabHooks then
         widget.uwuTabHooks = true
         local origSelectTab = widget.SelectTab
         widget.SelectTab = function(self, value)
            origSelectTab(self, value)
            if self.uwuSkinned then
               SyncTabGroupTabs(self)
            end
         end
         local origBuildTabs = widget.BuildTabs
         widget.BuildTabs = function(self)
            origBuildTabs(self)
            if self.uwuSkinned then
               SyncTabGroupTabs(self)
            end
         end
      end

      WrapRelease(widget, function(self)
         if not self.uwuSkinned then
            return
         end
         RestoreBackdrop(self.border, self.uwuSkin.borderBackdrop)
         if self.tabs then
            for _, tab in ipairs(self.tabs) do
               if tab.uwuOverlay then
                  tab.uwuOverlay:Hide()
                  tab.uwuUnderline:Hide()
               end
               local hl = tab.GetHighlightTexture and tab:GetHighlightTexture()
               if hl then
                  if tab.uwuSkinHighlightTex and tab.SetHighlightTexture then
                     tab:SetHighlightTexture(tab.uwuSkinHighlightTex, "ADD")
                  end
                  hl:SetAlpha(1)
               end
            end
         end
         self.uwuSkinned = nil
         self.uwuSkin = nil
      end)
   end

   SyncTabGroupTabs(widget)
end

local function SkinInlineGroup(widget)
   if widget.uwuSkinned then
      return
   end
   local border = widget.content and widget.content:GetParent()
   if not border then
      return
   end
   widget.uwuSkinned = true
   widget.uwuSkin = {
      borderBackdrop = SaveBackdrop(border),
      titleColor = widget.titletext and { widget.titletext:GetTextColor() },
   }
   ApplyFlatBackdrop(border, T.bgElevated, T.borderSubtle)
   if widget.titletext then
      widget.titletext:SetTextColor(UnpackColor(T.textPrimary))
   end

   WrapRelease(widget, function(self)
      if not self.uwuSkinned then
         return
      end
      RestoreBackdrop(border, self.uwuSkin.borderBackdrop)
      if self.titletext and self.uwuSkin.titleColor then
         self.titletext:SetTextColor(unpack(self.uwuSkin.titleColor))
      end
      self.uwuSkinned = nil
      self.uwuSkin = nil
   end)
end

local function SyncCheckBox(widget)
   local box = widget.uwuCheckBox
   if not box then
      return
   end

   if widget.checkbg then
      widget.checkbg:SetAlpha(0)
   end
   if widget.check then
      widget.check:SetAlpha(0)
   end
   if widget.highlight then
      widget.highlight:SetAlpha(0)
   end

   local isRadio = widget.type == "radio"
   box:SetSize(isRadio and 14 or 16, isRadio and 14 or 16)
   if widget.disabled then
      box:SetBackdropColor(UnpackColor(T.bgSurface))
      box:SetBackdropBorderColor(UnpackColor(T.borderSubtle))
      box.fill:SetColorTexture(UnpackColor(T.textDisabled))
      box.fill:SetShown(widget.checked ~= false and widget.checked ~= nil)
      if widget.text then
         widget.text:SetTextColor(UnpackColor(T.textDisabled))
      end
   else
      local border = widget.uwuHovered and T.accent or T.borderStrong
      box:SetBackdropColor(UnpackColor(T.bgElevated))
      box:SetBackdropBorderColor(UnpackColor(border))
      if widget.checked then
         box.fill:SetColorTexture(UnpackColor(T.accent))
         box.fill:Show()
      elseif widget.tristate and widget.checked == nil then
         box.fill:SetColorTexture(UnpackColor(T.textSecondary))
         box.fill:Show()
      else
         box.fill:Hide()
      end
      if widget.text then
         widget.text:SetTextColor(UnpackColor(T.textPrimary))
      end
   end
end

local function SkinCheckBox(widget)
   if not widget.uwuSkinned then
      widget.uwuSkinned = true
      if not widget.uwuCheckBox then
         local box = CreateFrame("Frame", nil, widget.frame, "BackdropTemplate")
         box:SetSize(16, 16)
         box:SetPoint("LEFT", widget.checkbg, "LEFT", 4, 0)
         box:SetBackdrop(FLAT_BACKDROP)
         box.fill = box:CreateTexture(nil, "ARTWORK")
         box.fill:SetPoint("TOPLEFT", 3, -3)
         box.fill:SetPoint("BOTTOMRIGHT", -3, 3)
         widget.uwuCheckBox = box

         widget.frame:HookScript("OnEnter", function()
            widget.uwuHovered = true
            if widget.uwuSkinned then
               SyncCheckBox(widget)
            end
         end)
         widget.frame:HookScript("OnLeave", function()
            widget.uwuHovered = false
            if widget.uwuSkinned then
               SyncCheckBox(widget)
            end
         end)

         for _, methodName in ipairs({ "SetValue", "SetDisabled", "SetType" }) do
            local orig = widget[methodName]
            if orig then
               widget[methodName] = function(self, ...)
                  local res = orig(self, ...)
                  if self.uwuSkinned then
                     SyncCheckBox(self)
                  end
                  return res
               end
            end
         end
      end

      widget.uwuCheckBox:Show()
      WrapRelease(widget, function(self)
         if not self.uwuSkinned then
            return
         end
         if self.checkbg then
            self.checkbg:SetAlpha(1)
         end
         if self.check then
            self.check:SetAlpha(1)
         end
         if self.highlight then
            self.highlight:SetAlpha(1)
         end
         if self.uwuCheckBox then
            self.uwuCheckBox:Hide()
         end
         if self.text then
            self.text:SetTextColor(1, 1, 1)
         end
         self.uwuSkinned = nil
      end)
   end

   SyncCheckBox(widget)
end

local function SyncButton(widget)
   local surface = widget.uwuSurface
   if not surface then
      return
   end

   if widget.disabled then
      surface:SetColors(T.bgSurface, T.borderSubtle)
      if widget.text then
         widget.text:SetTextColor(UnpackColor(T.textDisabled))
      end
   elseif widget.uwuPrimary then
      local bg = widget.uwuHovered and T.accent or T.accentMuted
      local border = widget.uwuHovered and T.accentHover or T.accent
      surface:SetColors(bg, border)
      if widget.text then
         widget.text:SetTextColor(UnpackColor(T.textPrimary))
      end
   else
      local bg = widget.uwuHovered and T.bgHover or T.bgElevated
      local border = widget.uwuHovered and T.accent or T.borderStrong
      surface:SetColors(bg, border)
      if widget.text then
         widget.text:SetTextColor(UnpackColor(T.textPrimary))
      end
   end
   BumpRegionFont(widget.text)
end

local function SavePoints(region)
   if not (region and region.GetNumPoints) then
      return nil
   end
   local pts = {}
   for i = 1, region:GetNumPoints() do
      pts[i] = { region:GetPoint(i) }
   end
   return pts
end

local function RestorePoints(region, pts)
   if not (region and pts and region.ClearAllPoints) then
      return
   end
   region:ClearAllPoints()
   for _, pt in ipairs(pts) do
      region:SetPoint(unpack(pt))
   end
end

local function SkinButtonFrame(btn, isPrimary)
   if not btn then
      return nil
   end
   local faded = {}
   local name = btn.GetName and btn:GetName()
   for _, key in ipairs({ "Left", "Middle", "Right" }) do
      SetAlphaSaved(btn[key] or (name and _G[name .. key]), 0, faded)
   end
   for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
      if btn[getter] then
         SetAlphaSaved(btn[getter](btn), 0, faded)
      end
   end

   if not btn.uwuSurface then
      local surface = CreateFlatSurface(btn)
      surface:SetBounds(btn, "TOPLEFT", 0, -1, btn, "BOTTOMRIGHT", -8, 1)
      btn.uwuSurface = surface
   end
   btn.uwuSurface:SetShown(true)

   local fs = btn.GetFontString and btn:GetFontString()
   local textPoints = SavePoints(fs)
   if fs and fs.ClearAllPoints then
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -1)
      fs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -16, 1)
   end

   if isPrimary then
      btn.uwuSurface:SetColors(T.accentMuted, T.accent)
   else
      btn.uwuSurface:SetColors(T.bgElevated, T.borderStrong)
   end
   return { faded = faded, textPoints = textPoints }
end

local function UnSkinButtonFrame(btn, saved)
   if not btn then
      return
   end
   if saved then
      if saved.faded then
         RestoreAlphas(saved.faded)
      end
      if saved.textPoints and btn.GetFontString then
         RestorePoints(btn:GetFontString(), saved.textPoints)
      end
   end
   if btn.uwuSurface then
      btn.uwuSurface:SetShown(false)
   end
end

local function SkinButton(widget)
   local textStr = widget.text and widget.text:GetText()
   widget.uwuPrimary = (textStr == "Reload UI")

   if not widget.uwuSkinned then
      widget.uwuSkinned = true
      widget.uwuSkin = SkinButtonFrame(widget.frame, widget.uwuPrimary)
      widget.uwuSurface = widget.frame.uwuSurface

      if not widget.uwuButtonHooks then
         widget.uwuButtonHooks = true
         widget.frame:HookScript("OnEnter", function()
            widget.uwuHovered = true
            if widget.uwuSkinned then
               SyncButton(widget)
            end
         end)
         widget.frame:HookScript("OnLeave", function()
            widget.uwuHovered = false
            if widget.uwuSkinned then
               SyncButton(widget)
            end
         end)
         local origSetDisabled = widget.SetDisabled
         if origSetDisabled then
            widget.SetDisabled = function(self, ...)
               local res = origSetDisabled(self, ...)
               if self.uwuSkinned then
                  SyncButton(self)
               end
               return res
            end
         end
      end

      WrapRelease(widget, function(self)
         if not self.uwuSkinned then
            return
         end
         UnSkinButtonFrame(self.frame, self.uwuSkin)
         if self.text then
            self.text:SetTextColor(1, 0.82, 0)
         end
         self.uwuPrimary = nil
         self.uwuSkinned = nil
         self.uwuSkin = nil
      end)
   end

   SyncButton(widget)
end

local function SyncSliderFill(widget)
   local slider = widget.slider
   if not slider or not slider.uwuFill then
      return
   end
   local minVal, maxVal = slider:GetMinMaxValues()
   local cur = slider:GetValue() or 0
   local frac = 0
   if maxVal and minVal and maxVal > minVal then
      frac = math.max(0, math.min(1, (cur - minVal) / (maxVal - minVal)))
   end
   local trackWidth = math.max(1, (slider:GetWidth() or 100) - 4)
   slider.uwuFill:SetWidth(math.max(1, trackWidth * frac))
   slider.uwuFill:SetShown(frac > 0)
end

local function SkinSlider(widget)
   if not widget.uwuSkinned then
      widget.uwuSkinned = true
      local slider = widget.slider
      widget.uwuSkin = {
         sliderBackdrop = SaveBackdrop(slider),
         editBackdrop = SaveBackdrop(widget.editbox),
         labelColor = widget.label and { widget.label:GetTextColor() },
         thumbTex = slider:GetThumbTexture() and slider:GetThumbTexture():GetTexture(),
      }

      ApplyFlatBackdrop(slider, T.bgElevated, T.borderSubtle)
      if not slider.uwuFill then
         slider.uwuFill = slider:CreateTexture(nil, "ARTWORK")
         slider.uwuFill:SetPoint("TOPLEFT", 2, -2)
         slider.uwuFill:SetPoint("BOTTOMLEFT", 2, 2)
         slider.uwuFill:SetColorTexture(UnpackColor(T.accentMuted))
      end
      slider.uwuFill:Show()

      local thumb = slider:GetThumbTexture()
      if thumb then
         thumb:SetTexture(FLAT_TEXTURE)
         thumb:SetSize(10, 16)
         thumb:SetVertexColor(UnpackColor(T.accent))
      end

      ApplyFlatBackdrop(widget.editbox, T.bgElevated, T.borderStrong)
      widget.editbox:SetTextColor(UnpackColor(T.textPrimary))
      if widget.label then
         widget.label:SetTextColor(UnpackColor(T.textPrimary))
      end
      if widget.lowtext then
         widget.lowtext:SetTextColor(UnpackColor(T.textSecondary))
      end
      if widget.hightext then
         widget.hightext:SetTextColor(UnpackColor(T.textSecondary))
      end

      if not widget.uwuSliderHooks then
         widget.uwuSliderHooks = true
         slider:HookScript("OnValueChanged", function()
            if widget.uwuSkinned then
               SyncSliderFill(widget)
            end
         end)
         slider:HookScript("OnSizeChanged", function()
            if widget.uwuSkinned then
               SyncSliderFill(widget)
            end
         end)
      end

      WrapRelease(widget, function(self)
         if not self.uwuSkinned then
            return
         end
         RestoreBackdrop(self.slider, self.uwuSkin.sliderBackdrop)
         RestoreBackdrop(self.editbox, self.uwuSkin.editBackdrop)
         if self.slider.uwuFill then
            self.slider.uwuFill:Hide()
         end
         local th = self.slider:GetThumbTexture()
         if th and self.uwuSkin.thumbTex then
            th:SetTexture(self.uwuSkin.thumbTex)
            th:SetSize(32, 32)
            th:SetVertexColor(1, 1, 1, 1)
         end
         if self.label and self.uwuSkin.labelColor then
            self.label:SetTextColor(unpack(self.uwuSkin.labelColor))
         end
         self.uwuSkinned = nil
         self.uwuSkin = nil
      end)
   end

   SyncSliderFill(widget)
end

local function HideInputChrome(editbox)
   local hidden = {}
   local name = editbox:GetName()
   for _, key in ipairs({ "Left", "Middle", "Mid", "Right" }) do
      SetShownSaved(editbox[key] or (name and _G[name .. key]), false, hidden)
   end
   return hidden
end

local function SkinEditBox(widget)
   if widget.uwuSkinned then
      return
   end
   widget.uwuSkinned = true
   local editbox = widget.editbox
   widget.uwuSkin = {
      hidden = HideInputChrome(editbox),
      buttonSaved = SkinButtonFrame(widget.button, true),
      labelColor = widget.label and { widget.label:GetTextColor() },
   }

   if not editbox.uwuSurface then
      local surface = CreateFlatSurface(editbox)
      surface:SetBounds(editbox, "TOPLEFT", -4, 0, editbox, "BOTTOMRIGHT", -8, 0)
      editbox.uwuSurface = surface

      editbox:HookScript("OnEditFocusGained", function()
         if widget.uwuSkinned then
            surface:SetColors(T.bgElevated, T.accent)
         end
      end)
      editbox:HookScript("OnEditFocusLost", function()
         if widget.uwuSkinned then
            surface:SetColors(T.bgElevated, T.borderSubtle)
         end
      end)
   end
   editbox.uwuSurface:SetShown(true)
   editbox.uwuSurface:SetColors(T.bgElevated, T.borderSubtle)
   editbox:SetTextColor(UnpackColor(T.textPrimary))
   if widget.label then
      widget.label:SetTextColor(UnpackColor(T.textPrimary))
   end

   WrapRelease(widget, function(self)
      if not self.uwuSkinned then
         return
      end
      RestoreRegions(self.uwuSkin.hidden)
      UnSkinButtonFrame(self.button, self.uwuSkin.buttonSaved)
      if self.editbox.uwuSurface then
         self.editbox.uwuSurface:SetShown(false)
      end
      if self.label and self.uwuSkin.labelColor then
         self.label:SetTextColor(unpack(self.uwuSkin.labelColor))
      end
      self.uwuSkinned = nil
      self.uwuSkin = nil
   end)
end

local function SkinDropdown(widget)
   if widget.uwuSkinned then
      return
   end

   -- Handles both standard AceGUI Dropdown (`widget.dropdown`) and SharedMediaWidgets (`widget.frame.DLeft`)
   local boxHost = widget.frame
   local isLSM = boxHost and boxHost.DLeft ~= nil
   local surfaceHost = (not isLSM and widget.dropdown) or boxHost
   widget.uwuSkinned = true

   local hidden = {}
   if isLSM then
      SetShownSaved(boxHost.DLeft, false, hidden)
      SetShownSaved(boxHost.DMiddle, false, hidden)
      SetShownSaved(boxHost.DRight, false, hidden)
   elseif widget.dropdown then
      local name = widget.dropdown:GetName()
      for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
         SetShownSaved(widget.dropdown[suffix] or (name and _G[name .. suffix]), false, hidden)
      end
   end

   local label = widget.label or (boxHost and boxHost.label)
   local text = widget.text or (boxHost and boxHost.text)
   local arrowBtn = isLSM and boxHost.dropButton or widget.button
   local leftOffset = (isLSM and boxHost.displayButton) and 45 or 0

   widget.uwuSkin = {
      hidden = hidden,
      labelColor = label and { label:GetTextColor() },
      arrowPoints = SavePoints(arrowBtn),
      textPoints = SavePoints(text),
      pulloutBackdrop = widget.pullout and SaveBackdrop(widget.pullout.frame),
      lsmDropBackdrop = widget.dropdown and isLSM and SaveBackdrop(widget.dropdown),
      displayBackdrop = isLSM and boxHost.displayButton and SaveBackdrop(boxHost.displayButton),
   }

   if surfaceHost then
      if not surfaceHost.uwuSurface then
         surfaceHost.uwuSurface = CreateFlatSurface(surfaceHost)
      end
      surfaceHost.uwuSurface:SetBounds(
         boxHost, "BOTTOMLEFT", leftOffset, 25,
         boxHost, "BOTTOMRIGHT", -8, 1
      )
      surfaceHost.uwuSurface:SetShown(true)
      surfaceHost.uwuSurface:SetColors(T.bgElevated, T.borderSubtle)
   end

   if arrowBtn and arrowBtn.ClearAllPoints then
      arrowBtn:ClearAllPoints()
      arrowBtn:SetPoint("RIGHT", boxHost, "BOTTOMRIGHT", -10, 13)
   end
   if text and text.ClearAllPoints then
      text:ClearAllPoints()
      text:SetPoint("LEFT", boxHost, "BOTTOMLEFT", leftOffset + 10, 13)
      text:SetPoint("RIGHT", boxHost, "BOTTOMRIGHT", -36, 13)
   end

   if label then
      label:SetTextColor(UnpackColor(T.textPrimary))
   end
   if text then
      text:SetTextColor(UnpackColor(T.textPrimary))
   end
   if widget.pullout and widget.pullout.frame then
      ApplyFlatBackdrop(widget.pullout.frame, T.bgElevated, T.borderStrong)
   end
   if isLSM and widget.dropdown then
      ApplyFlatBackdrop(widget.dropdown, T.bgElevated, T.borderStrong)
   end
   if isLSM and boxHost.displayButton then
      ApplyFlatBackdrop(boxHost.displayButton, T.bgElevated, T.borderSubtle)
   end

   WrapRelease(widget, function(self)
      if not self.uwuSkinned then
         return
      end
      RestoreRegions(self.uwuSkin.hidden)
      if surfaceHost and surfaceHost.uwuSurface then
         surfaceHost.uwuSurface:SetShown(false)
      end
      RestorePoints(arrowBtn, self.uwuSkin.arrowPoints)
      RestorePoints(text, self.uwuSkin.textPoints)
      if label and self.uwuSkin.labelColor then
         label:SetTextColor(unpack(self.uwuSkin.labelColor))
      end
      if self.pullout and self.pullout.frame then
         RestoreBackdrop(self.pullout.frame, self.uwuSkin.pulloutBackdrop)
      end
      if isLSM and self.dropdown then
         RestoreBackdrop(self.dropdown, self.uwuSkin.lsmDropBackdrop)
      end
      if isLSM and boxHost.displayButton then
         RestoreBackdrop(boxHost.displayButton, self.uwuSkin.displayBackdrop)
      end
      self.uwuSkinned = nil
      self.uwuSkin = nil
   end)
end

local function SkinHeading(widget)
   if widget.uwuSkinned then
      return
   end
   widget.uwuSkinned = true
   widget.uwuSkin = {
      leftTex = widget.left and widget.left:GetTexture(),
      rightTex = widget.right and widget.right:GetTexture(),
      labelColor = widget.label and { widget.label:GetTextColor() },
   }
   for _, line in ipairs({ widget.left, widget.right }) do
      if line then
         line:SetHeight(1)
         line:SetColorTexture(UnpackColor(T.accentMuted))
      end
   end
   if widget.label then
      widget.label:SetTextColor(UnpackColor(T.textPrimary))
   end

   WrapRelease(widget, function(self)
      if not self.uwuSkinned then
         return
      end
      for _, line in ipairs({ self.left, self.right }) do
         if line then
            line:SetHeight(8)
            if self.uwuSkin.leftTex then
               line:SetTexture(self.uwuSkin.leftTex)
               line:SetTexCoord(0.81, 0.94, 0.5, 1)
               line:SetVertexColor(1, 1, 1, 1)
            end
         end
      end
      if self.label and self.uwuSkin.labelColor then
         self.label:SetTextColor(unpack(self.uwuSkin.labelColor))
      end
      self.uwuSkinned = nil
      self.uwuSkin = nil
   end)
end

local function SkinScrollFrame(widget)
   if widget.uwuSkinned or not widget.scrollbar then
      return
   end
   widget.uwuSkinned = true
   local sb = widget.scrollbar
   local thumb = sb:GetThumbTexture()
   widget.uwuSkin = {
      thumbTex = thumb and thumb:GetTexture(),
   }
   if thumb then
      thumb:SetTexture(FLAT_TEXTURE)
      thumb:SetWidth(6)
      thumb:SetVertexColor(UnpackColor(T.accentMuted))
   end

   WrapRelease(widget, function(self)
      if not self.uwuSkinned then
         return
      end
      local th = self.scrollbar and self.scrollbar:GetThumbTexture()
      if th and self.uwuSkin.thumbTex then
         th:SetTexture(self.uwuSkin.thumbTex)
         th:SetWidth(16)
         th:SetVertexColor(1, 1, 1, 1)
      end
      self.uwuSkinned = nil
      self.uwuSkin = nil
   end)
end

local shellFrame, navScroll, navContent, contentGroup
local activeKey
local fallbackPickerState
local fallbackPickerHooked = false

local function RestoreFallbackPicker()
   if not fallbackPickerState or not ColorPickerFrame then
      return
   end
   local state = fallbackPickerState
   fallbackPickerState = nil
   if ColorPickerFrame.SetFrameStrata then
      ColorPickerFrame:SetFrameStrata(state.strata)
      ColorPickerFrame:SetFrameLevel(state.level)
   end
   if state.points and #state.points > 0 and ColorPickerFrame.ClearAllPoints then
      ColorPickerFrame:ClearAllPoints()
      for _, pt in ipairs(state.points) do
         ColorPickerFrame:SetPoint(unpack(pt))
      end
   end
   if state.pausedClickAway and ColorPickerFrame.IsShown and ColorPickerFrame:IsShown()
      and ColorPickerFrame.RegisterEvent
   then
      ColorPickerFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
   end
end

local function CopyTableShallow(src)
   if not src then
      return {}
   end
   local copy = {}
   for k, v in pairs(src) do
      copy[k] = v
   end
   return copy
end

local function CopyUserData(src)
   local copy = CopyTableShallow(src)
   if copy.path then
      copy.path = CopyTableShallow(copy.path)
   end
   return copy
end

-- AceConfigDialog's ColorPicker widget passes `self` to ColorPickerFrame callbacks. Switching tabs
-- releases the widget and wipes `events`/`userdata` (and CleanUserData recycles `userdata.path`
-- during `Fire("OnRelease")` before `OnRelease` runs); capturing a snapshot on click keeps the live
-- preview and Cancel callbacks working until the picker closes.
local function CreateColorPickerProxy(widget, moduleKey)
   local proxy = {
      r = widget.r,
      g = widget.g,
      b = widget.b,
      a = widget.a,
      HasAlpha = widget.HasAlpha,
      disabled = widget.disabled,
      released = false,
      moduleKey = moduleKey,
      events = CopyTableShallow(widget.events),
      userdata = CopyUserData(widget.userdata),
   }

   function proxy:GetUserDataTable()
      return self.released and self.userdata or widget:GetUserDataTable()
   end

   function proxy:GetUserData(key)
      if self.released then
         return self.userdata and self.userdata[key]
      end
      return widget:GetUserData(key)
   end

   function proxy:SetColor(r, g, b, a)
      self.r = r
      self.g = g
      self.b = b
      self.a = a or 1
      if not self.released then
         widget:SetColor(r, g, b, a)
      end
   end

   function proxy:Fire(event, ...)
      if not self.released then
         return widget:Fire(event, ...)
      end
      local fn = self.events and self.events[event]
      if not fn then
         return
      end
      local shouldRefresh = shellFrame and shellFrame:IsShown() and activeKey == self.moduleKey
      if event == "OnValueConfirmed" and not shouldRefresh then
         local dialog = LibStub("AceConfigDialog-3.0")
         local origOpen = dialog.Open
         dialog.Open = function() end
         local ok, err = pcall(fn, self, event, ...)
         dialog.Open = origOpen
         if not ok then
            error(err, 0)
         end
         return
      end
      return fn(self, event, ...)
   end

   return proxy
end

local function SkinColorPicker(widget)
   if widget.uwuSkinned then
      return
   end
   widget.uwuSkinned = true

   local frame = widget.frame
   local origOnClick = frame and frame.GetScript and frame:GetScript("OnClick")
   widget.uwuSkin = {
      origOnClick = origOnClick,
      textColor = widget.text and { widget.text:GetTextColor() },
   }
   if widget.text then
      widget.text:SetTextColor(UnpackColor(widget.disabled and T.textDisabled or T.textPrimary))
   end

   if frame and origOnClick then
      frame:SetScript("OnClick", function(btn, ...)
         if not widget.uwuSkinned then
            return origOnClick(btn, ...)
         end
         local proxy = CreateColorPickerProxy(widget, activeKey)
         widget.uwuActivePickerProxy = proxy
         btn.obj = proxy
         UWU.openingModulePicker = true
         local ok, err = pcall(origOnClick, btn, ...)
         UWU.openingModulePicker = false
         btn.obj = widget
         if not ok then
            error(err, 0)
         end
         if not UWU.FCM and ColorPickerFrame and ColorPickerFrame.IsShown and ColorPickerFrame:IsShown() then
            if shellFrame and shellFrame:IsShown() and ColorPickerFrame.SetFrameStrata then
               if not fallbackPickerState then
                  local pts = {}
                  if ColorPickerFrame.GetNumPoints then
                     for i = 1, ColorPickerFrame:GetNumPoints() do
                        pts[i] = { ColorPickerFrame:GetPoint(i) }
                     end
                  end
                  fallbackPickerState = {
                     strata = ColorPickerFrame:GetFrameStrata(),
                     level = ColorPickerFrame:GetFrameLevel(),
                     points = pts,
                     pausedClickAway = false,
                  }
               end
               ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
               ColorPickerFrame:SetFrameLevel(shellFrame:GetFrameLevel() + 20)
               local right = shellFrame:GetRight()
               local width = ColorPickerFrame:GetWidth()
               local uiRight = UIParent and UIParent.GetRight and UIParent:GetRight()
               ColorPickerFrame:ClearAllPoints()
               if right and width and uiRight and right + 4 + width <= uiRight then
                  ColorPickerFrame:SetPoint("TOPLEFT", shellFrame, "TOPRIGHT", 4, 0)
               else
                  ColorPickerFrame:SetPoint("TOPRIGHT", shellFrame, "TOPLEFT", -4, 0)
               end
            end
            if ColorPickerFrame.UnregisterEvent
               and (not ColorPickerFrame.IsEventRegistered or ColorPickerFrame:IsEventRegistered("GLOBAL_MOUSE_DOWN"))
            then
               ColorPickerFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
               if fallbackPickerState then
                  fallbackPickerState.pausedClickAway = true
               end
            end
            if not fallbackPickerHooked and ColorPickerFrame.HookScript then
               fallbackPickerHooked = true
               ColorPickerFrame:HookScript("OnHide", function()
                  if not ColorPickerFrame:IsShown() then
                     RestoreFallbackPicker()
                  end
               end)
            end
         end
      end)
   end

   WrapRelease(widget, function(self)
      if not self.uwuSkinned then
         return
      end
      local proxy = self.uwuActivePickerProxy
      if proxy then
         proxy.released = true
         self.uwuActivePickerProxy = nil
      end
      if self.frame and self.uwuSkin.origOnClick then
         self.frame:SetScript("OnClick", self.uwuSkin.origOnClick)
      end
      if self.text and self.uwuSkin.textColor then
         self.text:SetTextColor(unpack(self.uwuSkin.textColor))
      end
      self.uwuSkinned = nil
      self.uwuSkin = nil
   end)
end

local function SkinWidgetTree(widget)
   if not widget then
      return
   end
   local wtype = widget.type
   if wtype == "TabGroup" then
      SkinTabGroup(widget)
   elseif wtype == "InlineGroup" then
      SkinInlineGroup(widget)
   elseif wtype == "ScrollFrame" then
      SkinScrollFrame(widget)
   elseif wtype == "CheckBox" or wtype == "radio" or (type(wtype) == "string" and wtype:match("CheckBox$")) then
      SkinCheckBox(widget)
   elseif wtype == "Button" or wtype == "UWU-LargeTextButton" then
      SkinButton(widget)
   elseif wtype == "Slider" then
      SkinSlider(widget)
   elseif wtype == "EditBox" or (type(wtype) == "string" and wtype:match("EditBox$")) then
      SkinEditBox(widget)
   elseif wtype == "Dropdown" or (type(wtype) == "string" and (wtype:match("Dropdown$") or wtype:match("^LSM30_"))) then
      SkinDropdown(widget)
   elseif wtype == "Heading" then
      SkinHeading(widget)
   elseif wtype == "ColorPicker" or (type(wtype) == "string" and wtype:match("ColorPicker$")) then
      SkinColorPicker(widget)
   end

   local fontChanged = false
   if widget.frame and not widget.uwuIsRootContent then
      fontChanged = WalkFonts(widget.frame, BumpRegionFont)
      if not widget.uwuFontBumped then
         widget.uwuFontBumped = true
         WrapRelease(widget, function(self)
            self.uwuNeedsParentLayout = nil
            if self.uwuFontBumped then
               WalkFonts(self.frame, RestoreRegionFont)
               self.uwuFontBumped = nil
            end
         end)
      end
   end

   if fontChanged then
      if (wtype == "Label" or wtype == "InteractiveLabel") and widget.OnWidthSet then
         widget:OnWidthSet(widget.frame.width or widget.frame:GetWidth() or 0)
         widget.uwuNeedsParentLayout = true
      elseif wtype == "UWU-GroupLabel" and widget.SetHeight and widget.frame.GetRegions then
         for _, region in ipairs({ widget.frame:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "FontString" and region.GetStringHeight then
               widget:SetHeight(8 + region:GetStringHeight())
               widget.uwuNeedsParentLayout = true
               break
            end
         end
      end
   end

   local childNeedsLayout = false
   if widget.children then
      for _, child in ipairs(widget.children) do
         SkinWidgetTree(child)
         if child.uwuNeedsParentLayout then
            child.uwuNeedsParentLayout = nil
            childNeedsLayout = true
         end
      end
   end

   if childNeedsLayout then
      if widget.DoLayout then
         widget:DoLayout()
      end
      if not widget.uwuIsRootContent then
         widget.uwuNeedsParentLayout = true
      end
   end
end

--## ==========================================================================
--## SUPER FRAME SHELL
--## ==========================================================================
local SuperFrame = {}
UWU.SuperFrame = SuperFrame

local navButtons = {}
local navDivider
local pendingRefresh = false

local function GetNavEntries()
   local entries = {
      { key = UWU.MAIN_GROUP_KEY, title = "Unusual WoW Utils", isMain = true },
   }
   for _, key in ipairs(UWU:GetSortedModuleKeys()) do
      local mod = UWU.modules[key]
      if mod.status == "loaded" and mod.options and UWU:IsModuleAvailable(key) then
         table.insert(entries, { key = key, title = mod.title })
      end
   end
   return entries
end

local function UpdateNavButtonVisual(btn)
   local isSelected = btn.key == activeKey
   if isSelected then
      btn.bg:SetColorTexture(UnpackColor(T.bgActive))
      btn.indicator:Show()
      btn.label:SetTextColor(UnpackColor(T.textPrimary))
   elseif btn.hovered then
      btn.bg:SetColorTexture(UnpackColor(T.bgHover))
      btn.indicator:Hide()
      btn.label:SetTextColor(UnpackColor(T.textPrimary))
   else
      btn.bg:SetColorTexture(0, 0, 0, 0)
      btn.indicator:Hide()
      btn.label:SetTextColor(UnpackColor(T.textSecondary))
   end
end

local function GetOrCreateNavButton(index)
   if navButtons[index] then
      return navButtons[index]
   end

   local btn = CreateFrame("Button", nil, navContent)
   btn:SetHeight(NAV_ITEM_HEIGHT)

   btn.bg = btn:CreateTexture(nil, "BACKGROUND")
   btn.bg:SetAllPoints()

   btn.indicator = btn:CreateTexture(nil, "ARTWORK")
   btn.indicator:SetWidth(3)
   btn.indicator:SetPoint("TOPLEFT", 0, -4)
   btn.indicator:SetPoint("BOTTOMLEFT", 0, 4)
   btn.indicator:SetColorTexture(UnpackColor(T.accent))

   btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
   btn.label:SetPoint("LEFT", 12, 0)
   btn.label:SetPoint("RIGHT", -8, 0)
   btn.label:SetJustifyH("LEFT")
   btn.label:SetWordWrap(false)
   BumpRegionFont(btn.label)

   btn:SetScript("OnEnter", function(self)
      self.hovered = true
      UpdateNavButtonVisual(self)
   end)
   btn:SetScript("OnLeave", function(self)
      self.hovered = false
      UpdateNavButtonVisual(self)
   end)
   btn:SetScript("OnClick", function(self)
      SuperFrame:Open(self.key)
   end)

   navButtons[index] = btn
   return btn
end

local function RebuildNavRail()
   if not navContent then
      return
   end

   for _, btn in ipairs(navButtons) do
      btn:Hide()
   end

   local entries = GetNavEntries()
   local y = -NAV_PADDING
   for i, entry in ipairs(entries) do
      local btn = GetOrCreateNavButton(i)
      btn.key = entry.key
      btn.label:SetText(entry.title)
      btn:ClearAllPoints()
      btn:SetPoint("TOPLEFT", navContent, "TOPLEFT", 0, y)
      btn:SetPoint("TOPRIGHT", navContent, "TOPRIGHT", 0, y)
      btn:Show()
      UpdateNavButtonVisual(btn)
      y = y - NAV_ITEM_HEIGHT

      if entry.isMain then
         if not navDivider then
            navDivider = navContent:CreateTexture(nil, "ARTWORK")
            navDivider:SetHeight(1)
            navDivider:SetColorTexture(UnpackColor(T.accentMuted, 0.55))
         end
         navDivider:ClearAllPoints()
         navDivider:SetPoint("TOPLEFT", navContent, "TOPLEFT", 12, y - 4)
         navDivider:SetPoint("TOPRIGHT", navContent, "TOPRIGHT", -12, y - 4)
         navDivider:Show()
         y = y - 9
      end
   end

   navContent:SetHeight(math.max(1, -y + NAV_PADDING))
end

local function LayoutContentGroup()
   if not (shellFrame and contentGroup) then
      return
   end
   local w = math.max(100, (shellFrame:GetWidth() or DEFAULT_WIDTH) - NAV_WIDTH - CONTENT_PADDING * 2)
   local h = math.max(100, (shellFrame:GetHeight() or DEFAULT_HEIGHT) - HEADER_HEIGHT - CONTENT_PADDING * 2)
   contentGroup:SetWidth(w)
   contentGroup:SetHeight(h)
   contentGroup:DoLayout()
end

local function FeedActiveModule()
   pendingRefresh = false
   if not (shellFrame and shellFrame:IsShown() and contentGroup) then
      return
   end

   local mod = activeKey and UWU.modules[activeKey]
   if activeKey ~= UWU.MAIN_GROUP_KEY and (not mod or mod.status ~= "loaded" or not UWU:IsModuleAvailable(activeKey)) then
      activeKey = UWU.MAIN_GROUP_KEY
   end

   RebuildNavRail()
   LayoutContentGroup()
   LibStub("AceConfigDialog-3.0"):Open(addonName, contentGroup, activeKey)
   SkinWidgetTree(contentGroup)
end

local function CreateShellFrame()
   local frame = CreateFrame("Frame", SUPER_FRAME_NAME, UIParent, "BackdropTemplate")
   frame:Hide()
   frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
   frame:SetPoint("CENTER")
   frame:SetFrameStrata("HIGH")
   frame:SetToplevel(true)
   frame:SetClampedToScreen(true)
   frame:SetMovable(true)
   frame:SetResizable(true)
   if frame.SetResizeBounds then
      frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
   end
   frame:EnableMouse(true)
   ApplyFlatBackdrop(frame, T.bgBase, T.borderStrong)
   AddShadow(frame)
   table.insert(UISpecialFrames, SUPER_FRAME_NAME)

   -- Top Header Bar (draggable)
   local header = CreateFrame("Frame", nil, frame, "BackdropTemplate")
   header:SetHeight(HEADER_HEIGHT)
   header:SetPoint("TOPLEFT", 1, -1)
   header:SetPoint("TOPRIGHT", -1, -1)
   ApplyFlatBackdrop(header, T.bgSurface, T.bgSurface)
   header:EnableMouse(true)
   header:RegisterForDrag("LeftButton")
   header:SetScript("OnDragStart", function()
      frame:StartMoving()
   end)
   header:SetScript("OnDragStop", function()
      frame:StopMovingOrSizing()
   end)

   local headerAccent = header:CreateTexture(nil, "ARTWORK")
   headerAccent:SetSize(3, 18)
   headerAccent:SetPoint("LEFT", 14, 0)
   headerAccent:SetColorTexture(UnpackColor(T.accent))

   local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
   title:SetPoint("LEFT", headerAccent, "RIGHT", 10, 0)
   title:SetText("Unusual WoW Utils")
   title:SetTextColor(UnpackColor(T.textPrimary))
   BumpRegionFont(title)

   local version = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
   version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
   version:SetText("v" .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "1.0"))
   version:SetTextColor(UnpackColor(T.textSecondary))
   BumpRegionFont(version)

   local headerRule = header:CreateTexture(nil, "ARTWORK")
   headerRule:SetHeight(2)
   headerRule:SetPoint("BOTTOMLEFT", 0, 0)
   headerRule:SetPoint("BOTTOMRIGHT", 0, 0)
   headerRule:SetColorTexture(UnpackColor(T.accentMuted))

   -- Flat Close button
   local closeBtn = CreateFrame("Button", nil, header)
   closeBtn:SetSize(32, 32)
   closeBtn:SetPoint("RIGHT", -8, 0)
   closeBtn.bg = closeBtn:CreateTexture(nil, "BACKGROUND")
   closeBtn.bg:SetAllPoints()
   closeBtn.bg:SetColorTexture(0, 0, 0, 0)
   closeBtn.glyph = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
   closeBtn.glyph:SetPoint("CENTER", 0, 1)
   closeBtn.glyph:SetText("×")
   closeBtn.glyph:SetTextColor(UnpackColor(T.textSecondary))
   BumpRegionFont(closeBtn.glyph)
   closeBtn:SetScript("OnEnter", function(self)
      self.bg:SetColorTexture(UnpackColor(T.bgHover))
      self.glyph:SetTextColor(UnpackColor(T.accentHover))
   end)
   closeBtn:SetScript("OnLeave", function(self)
      self.bg:SetColorTexture(0, 0, 0, 0)
      self.glyph:SetTextColor(UnpackColor(T.textSecondary))
   end)
   closeBtn:SetScript("OnClick", function()
      SuperFrame:Close()
   end)

   -- Left Vertical Navigation Rail
   local navPanel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
   navPanel:SetWidth(NAV_WIDTH)
   navPanel:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
   navPanel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
   ApplyFlatBackdrop(navPanel, T.bgSurface, T.bgSurface)

   local navDividerRight = navPanel:CreateTexture(nil, "ARTWORK")
   navDividerRight:SetWidth(1)
   navDividerRight:SetPoint("TOPRIGHT", 0, 0)
   navDividerRight:SetPoint("BOTTOMRIGHT", 0, 0)
   navDividerRight:SetColorTexture(UnpackColor(T.borderSubtle))

   navScroll = CreateFrame("ScrollFrame", nil, navPanel)
   navScroll:SetPoint("TOPLEFT", 0, 0)
   navScroll:SetPoint("BOTTOMRIGHT", -1, 0)
   navScroll:EnableMouseWheel(true)

   navContent = CreateFrame("Frame", nil, navScroll)
   navContent:SetWidth(NAV_WIDTH - 2)
   navContent:SetHeight(1)
   navScroll:SetScrollChild(navContent)
   navScroll:SetScript("OnMouseWheel", function(self, delta)
      local maxScroll = math.max(0, navContent:GetHeight() - self:GetHeight())
      local cur = self:GetVerticalScroll()
      local nextScroll = math.max(0, math.min(maxScroll, cur - delta * 24))
      self:SetVerticalScroll(nextScroll)
   end)

   -- Right Content Container (AceGUI SimpleGroup)
   contentGroup = LibStub("AceGUI-3.0"):Create("SimpleGroup")
   contentGroup.uwuIsRootContent = true
   contentGroup.frame:SetParent(frame)
   contentGroup.frame:ClearAllPoints()
   contentGroup.frame:SetPoint("TOPLEFT", navPanel, "TOPRIGHT", CONTENT_PADDING, -CONTENT_PADDING)
   contentGroup.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -CONTENT_PADDING, CONTENT_PADDING)
   contentGroup.frame:SetFrameStrata("HIGH")
   contentGroup.frame:Show()

   -- Bottom-Right Flat Resize Grip
   local grip = CreateFrame("Button", nil, frame)
   grip:SetSize(16, 16)
   grip:SetPoint("BOTTOMRIGHT", -3, 3)
   grip:SetFrameLevel(frame:GetFrameLevel() + 20)
   local ticks = {}
   for i = 0, 2 do
      for j = 0, 2 - i do
         local dot = grip:CreateTexture(nil, "OVERLAY")
         dot:SetSize(2, 2)
         dot:SetPoint("BOTTOMRIGHT", -2 - i * 4, 2 + j * 4)
         dot:SetColorTexture(UnpackColor(T.accentMuted))
         table.insert(ticks, dot)
      end
   end
   grip:SetScript("OnEnter", function()
      for _, dot in ipairs(ticks) do
         dot:SetColorTexture(UnpackColor(T.accentHover))
      end
   end)
   grip:SetScript("OnLeave", function()
      for _, dot in ipairs(ticks) do
         dot:SetColorTexture(UnpackColor(T.accentMuted))
      end
   end)
   grip:SetScript("OnMouseDown", function()
      frame:StartSizing("BOTTOMRIGHT")
   end)
   grip:SetScript("OnMouseUp", function()
      frame:StopMovingOrSizing()
      LayoutContentGroup()
   end)

   frame:SetScript("OnSizeChanged", function()
      if frame:IsShown() then
         LayoutContentGroup()
      end
   end)

   frame:SetScript("OnHide", function()
      RestoreFallbackPicker()
      if contentGroup then
         contentGroup:ReleaseChildren()
      end
   end)

   frame:SetScript("OnUpdate", function()
      if pendingRefresh then
         pendingRefresh = false
         FeedActiveModule()
      end
   end)

   local registry = LibStub("AceConfigRegistry-3.0")
   registry.RegisterCallback(frame, "ConfigTableChange", function(_, changedApp)
      if changedApp == addonName and frame:IsShown() then
         pendingRefresh = true
      end
   end)

   local dialog = LibStub("AceConfigDialog-3.0")
   if dialog.FeedGroup then
      hooksecurefunc(dialog, "FeedGroup", function(_, appName, _, container, rootframe)
         if appName == addonName and rootframe == contentGroup and frame:IsShown() then
            SkinWidgetTree(container)
         end
      end)
   end

   shellFrame = frame
end

function SuperFrame:Open(moduleKey, ...)
   if not shellFrame then
      CreateShellFrame()
   end

   local targetKey = moduleKey or UWU.MAIN_GROUP_KEY
   activeKey = targetKey

   if select("#", ...) > 0 then
      LibStub("AceConfigDialog-3.0"):SelectGroup(addonName, targetKey, ...)
   end

   shellFrame:Show()
   if shellFrame.Raise then
      shellFrame:Raise()
   end
   FeedActiveModule()
end

function SuperFrame:Close()
   if shellFrame and shellFrame:IsShown() then
      shellFrame:Hide()
   end
end

function SuperFrame:IsShown()
   return shellFrame ~= nil and shellFrame:IsShown()
end

function SuperFrame:GetSelectedKey()
   return activeKey
end

function SuperFrame:GetSelectedSubKey()
   if not activeKey then
      return nil
   end
   local status = LibStub("AceConfigDialog-3.0"):GetStatusTable(addonName, { activeKey })
   return status.groups and status.groups.selected or nil
end

function SuperFrame:GetWidget()
   if not self:IsShown() then
      return nil
   end
   return { frame = shellFrame }
end

function SuperFrame:Refresh()
   if self:IsShown() then
      pendingRefresh = true
   end
end
