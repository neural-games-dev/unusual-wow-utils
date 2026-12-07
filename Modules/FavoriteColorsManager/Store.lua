-- Wrapped as an Unusual WoW Utils module: this only runs when "FavoriteColorsManager" is enabled.
--
-- The Favorite Colors Manager's data rules: favorites, folders, the 100-favorite cap, search & the
-- Classes folder seeding. Pure Lua (no WoW API), so tests/FavoriteColorsManager/Store_test.lua can
-- run it outside the game. Every function takes the profile table (`p`) it works on.
local _, UWU = ...

UWU:AddModuleChunk("FavoriteColorsManager", function()
   UWU.FCM = UWU.FCM or {}

   local Store = {}
   Store.MAX_FAVORITES = 100
   Store.CLASSES_FOLDER_NAME = "Classes"
   Store.CLASS_DESC = "Class color"

   local function Trim(text)
      return (string.gsub(text, "^%s+", ""):gsub("%s+$", ""))
   end

   -- trimmed, on one line (newlines become spaces); nil when `text` isn't a string
   local function CleanText(text)
      if type(text) ~= "string" then
         return nil
      end
      return Trim((string.gsub(text, "[\r\n]+", " ")))
   end

   local function NewId(p)
      local id = p.nextId
      p.nextId = id + 1
      return id
   end

   --## ======================================================================
   --## HEX CODES
   --## ======================================================================
   -- "#3fc7eb " -> "3FC7EB"; nil unless it's exactly 6 hex digits (one leading # allowed)
   function Store.NormalizeHex(text)
      if type(text) ~= "string" then
         return nil
      end

      local hex = string.gsub(Trim(text), "^#", "", 1)
      if not string.find(hex, "^%x%x%x%x%x%x$") then
         return nil
      end
      return string.upper(hex)
   end

   local function ToByte(value)
      local byte = math.floor(value * 255 + 0.5)
      return math.max(0, math.min(255, byte))
   end

   -- 0-1 color components -> "RRGGBB"
   function Store.HexFromRGB(r, g, b)
      return string.format("%02X%02X%02X", ToByte(r), ToByte(g), ToByte(b))
   end

   -- "RRGGBB" -> 0-1 color components
   function Store.RGBFromHex(hex)
      return tonumber(string.sub(hex, 1, 2), 16) / 255,
         tonumber(string.sub(hex, 3, 4), 16) / 255,
         tonumber(string.sub(hex, 5, 6), 16) / 255
   end

   --## ======================================================================
   --## LOOKUPS
   --## ======================================================================
   function Store.GetFavorite(p, id)
      for _, fav in ipairs(p.favorites) do
         if fav.id == id then
            return fav
         end
      end
   end

   function Store.GetFolder(p, id)
      for _, folder in ipairs(p.folders) do
         if folder.id == id then
            return folder
         end
      end
   end

   function Store.IsFull(p)
      return #p.favorites >= Store.MAX_FAVORITES
   end

   local function ByName(a, b)
      local nameA, nameB = string.lower(a.name), string.lower(b.name)
      if nameA ~= nameB then
         return nameA < nameB
      end
      return a.id < b.id
   end

   function Store.SortedFolders(p)
      local folders = {}
      for i, folder in ipairs(p.folders) do
         folders[i] = folder
      end
      table.sort(folders, ByName)
      return folders
   end

   -- `all`, `unfiled` & one count per folder id
   function Store.CountByFolder(p)
      local counts = { all = #p.favorites, unfiled = 0 }
      for _, folder in ipairs(p.folders) do
         counts[folder.id] = 0
      end
      for _, fav in ipairs(p.favorites) do
         local key = fav.folder or "unfiled"
         counts[key] = (counts[key] or 0) + 1
      end
      return counts
   end

   -- `filter` is "all", "unfiled" or a folder id. `query` matches the name, description or hex code
   -- as plain text (no Lua patterns), ignoring case & a leading # for hex codes. Sorted by name.
   function Store.Filter(p, filter, query)
      query = string.lower(Trim(query or ""))
      local hexQuery = string.gsub(query, "^#", "", 1)
      local results = {}

      for _, fav in ipairs(p.favorites) do
         local inView = filter == "all"
            or (filter == "unfiled" and fav.folder == nil)
            or (fav.folder ~= nil and fav.folder == filter)

         local matches = query == ""
            or string.find(string.lower(fav.name), query, 1, true)
            or string.find(string.lower(fav.desc), query, 1, true)
            or (hexQuery ~= "" and string.find(string.lower(fav.hex), hexQuery, 1, true))

         if inView and matches then
            results[#results + 1] = fav
         end
      end

      table.sort(results, ByName)
      return results
   end

   --## ======================================================================
   --## FAVORITES
   --## ======================================================================
   -- returns the new favorite, or nil & "full" / "badhex". The name defaults to the hex code.
   function Store.AddFavorite(p, hex, name, desc, folderId)
      if Store.IsFull(p) then
         return nil, "full"
      end

      local normalized = Store.NormalizeHex(hex)
      if not normalized then
         return nil, "badhex"
      end

      name = CleanText(name)
      if not name or name == "" then
         name = normalized
      end

      local fav = {
         id = NewId(p),
         hex = normalized,
         name = name,
         desc = CleanText(desc) or "",
         folder = folderId and Store.GetFolder(p, folderId) and folderId or nil,
      }
      table.insert(p.favorites, fav)
      return fav
   end

   -- `fields` may hold name, desc & hex. An empty name or a bad hex code rejects the whole update.
   function Store.UpdateFavorite(p, id, fields)
      local fav = Store.GetFavorite(p, id)
      if not fav then
         return false
      end

      local name, desc, hex
      if fields.name ~= nil then
         name = CleanText(fields.name)
         if not name or name == "" then
            return false
         end
      end
      if fields.desc ~= nil then
         desc = CleanText(fields.desc) or ""
      end
      if fields.hex ~= nil then
         hex = Store.NormalizeHex(fields.hex)
         if not hex then
            return false
         end
      end

      fav.name = name or fav.name
      fav.desc = desc or fav.desc
      fav.hex = hex or fav.hex
      return true
   end

   function Store.DeleteFavorite(p, id)
      for i, fav in ipairs(p.favorites) do
         if fav.id == id then
            table.remove(p.favorites, i)
            return
         end
      end
   end

   -- nil `folderId` = Unfiled; an unknown folder id is ignored
   function Store.MoveFavorite(p, id, folderId)
      local fav = Store.GetFavorite(p, id)
      if fav and (folderId == nil or Store.GetFolder(p, folderId)) then
         fav.folder = folderId
      end
   end

   --## ======================================================================
   --## FOLDERS
   --## ======================================================================
   -- trimmed name, or nil when it's empty or another folder already uses it (ignoring case)
   local function UsableFolderName(p, name, exceptId)
      name = CleanText(name)
      if not name or name == "" then
         return nil
      end

      local lowered = string.lower(name)
      for _, folder in ipairs(p.folders) do
         if folder.id ~= exceptId and string.lower(folder.name) == lowered then
            return nil
         end
      end
      return name
   end

   function Store.AddFolder(p, name)
      name = UsableFolderName(p, name)
      if not name then
         return nil
      end

      local folder = { id = NewId(p), name = name }
      table.insert(p.folders, folder)
      return folder
   end

   function Store.RenameFolder(p, id, name)
      local folder = Store.GetFolder(p, id)
      name = folder and UsableFolderName(p, name, id)
      if not name then
         return false
      end

      folder.name = name
      return true
   end

   -- its favorites move to Unfiled
   function Store.DeleteFolder(p, id)
      for i, folder in ipairs(p.folders) do
         if folder.id == id then
            table.remove(p.folders, i)
            break
         end
      end

      for _, fav in ipairs(p.favorites) do
         if fav.folder == id then
            fav.folder = nil
         end
      end
   end

   --## ======================================================================
   --## SAVED DATA
   --## ======================================================================
   -- Fixes up bad or hand-edited saved data: drops entries that can't be shown, gives every entry a
   -- unique id & clears links to missing folders. Never trims a list that's over the cap.
   function Store.Validate(p)
      if type(p.favorites) ~= "table" then
         p.favorites = {}
      end
      if type(p.folders) ~= "table" then
         p.folders = {}
      end
      if type(p.openWithPicker) ~= "boolean" then
         p.openWithPicker = true
      end

      local usedIds, highestId = {}, 0

      -- keeps an entry's id when it's a unique number, else marks it for a new one
      local function ClaimId(entry)
         if type(entry.id) == "number" and not usedIds[entry.id] then
            usedIds[entry.id] = true
            highestId = math.max(highestId, entry.id)
         else
            entry.id = nil
         end
      end

      local folders = {}
      for _, folder in ipairs(p.folders) do
         local name = type(folder) == "table" and CleanText(folder.name)
         if name and name ~= "" then
            folder.name = name
            ClaimId(folder)
            folders[#folders + 1] = folder
         end
      end

      local favorites = {}
      for _, fav in ipairs(p.favorites) do
         local hex = type(fav) == "table" and Store.NormalizeHex(fav.hex)
         local name = hex and CleanText(fav.name)
         if name and name ~= "" then
            fav.hex = hex
            fav.name = name
            fav.desc = CleanText(fav.desc) or ""
            ClaimId(fav)
            favorites[#favorites + 1] = fav
         end
      end

      p.folders = folders
      p.favorites = favorites
      if type(p.nextId) ~= "number" or p.nextId <= highestId then
         p.nextId = highestId + 1
      end

      -- entries that lost their id get new ones, past every kept id
      for _, folder in ipairs(folders) do
         folder.id = folder.id or NewId(p)
      end
      for _, fav in ipairs(favorites) do
         fav.id = fav.id or NewId(p)
         if fav.folder ~= nil and not Store.GetFolder(p, fav.folder) then
            fav.folder = nil
         end
      end
   end

   -- Adds the Classes folder (one favorite per class in `classes`, a list of { name, hex }) once per
   -- profile. A profile reset wipes the `seeded` flag, so the folder comes back then. Stops at the cap.
   function Store.Seed(p, classes)
      if p.seeded then
         return
      end

      local folder = Store.AddFolder(p, Store.CLASSES_FOLDER_NAME)
         or Store.AddFolder(p, Store.CLASSES_FOLDER_NAME .. " (" .. p.nextId .. ")")
      local folderId = folder and folder.id -- both names taken (hand-edited data): the colors go Unfiled

      for _, class in ipairs(classes) do
         if not Store.AddFavorite(p, class.hex, class.name, Store.CLASS_DESC, folderId) then
            break
         end
      end

      p.seeded = true
   end

   UWU.FCM.Store = Store
end)
