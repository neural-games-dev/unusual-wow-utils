-- Tests for the Favorite Colors Manager's data store (pure Lua, no WoW API).
-- Run from the repo root: lua tests/FavoriteColorsManager/Store_test.lua
local UWU = { AddModuleChunk = function(_, _, chunk) chunk() end }
assert(loadfile("Modules/FavoriteColorsManager/Store.lua"))("UnusualWowUtils", UWU)
local Store = UWU.FCM.Store

local function fresh()
   local p = {}
   Store.Validate(p)
   return p
end

local CLASSES = { { name = "Mage", hex = "3FC7EB" }, { name = "Paladin", hex = "F48CBA" } }
local T = {}

function T.test_normalize_hex()
   assert(Store.NormalizeHex(" #3fc7eb ") == "3FC7EB")
   assert(Store.NormalizeHex("3FC7EB") == "3FC7EB")
   assert(Store.NormalizeHex("3FC7E") == nil and Store.NormalizeHex("GGGGGG") == nil)
   assert(Store.NormalizeHex("##3FC7EB") == nil and Store.NormalizeHex(42) == nil)
end

function T.test_hex_rgb_round_trip()
   assert(Store.HexFromRGB(1, 0, 0.5) == "FF0080")
   assert(Store.HexFromRGB(1.2, -0.1, 0) == "FF0000")
   local r, g, b = Store.RGBFromHex("3FC7EB")
   assert(Store.HexFromRGB(r, g, b) == "3FC7EB")
end

function T.test_seed_once_and_after_reset()
   local p = fresh()
   Store.Seed(p, CLASSES)
   assert(#p.folders == 1 and p.folders[1].name == "Classes" and #p.favorites == 2)
   assert(p.favorites[1].folder == p.folders[1].id and p.favorites[1].desc == "Class color")
   Store.DeleteFavorite(p, p.favorites[1].id)
   Store.Seed(p, CLASSES) -- already seeded: the deleted class stays deleted
   assert(#p.favorites == 1)
   local reset = fresh() -- an AceDB reset wipes the profile, flag included
   Store.Seed(reset, CLASSES)
   assert(#reset.favorites == 2)
end

function T.test_seed_survives_taken_folder_names()
   local p = fresh()
   Store.AddFolder(p, "Classes")
   Store.AddFolder(p, "Classes (" .. (p.nextId + 1) .. ")") -- the fallback name Seed will try
   Store.Seed(p, CLASSES) -- must not error
   assert(#p.favorites == 2 and p.seeded == true)
end

function T.test_seed_respects_cap()
   local p = fresh()
   for i = 1, 99 do
      Store.AddFavorite(p, "000000", "c" .. i)
   end
   Store.Seed(p, CLASSES)
   assert(#p.favorites == 100 and p.seeded == true)
end

function T.test_add_refuses_when_full()
   local p = fresh()
   for i = 1, 100 do
      assert(Store.AddFavorite(p, "112233", "c" .. i))
   end
   assert(Store.IsFull(p))
   local fav, err = Store.AddFavorite(p, "112233", "one more")
   assert(fav == nil and err == "full" and #p.favorites == 100)
end

function T.test_add_defaults_and_bad_hex()
   local p = fresh()
   local fav = Store.AddFavorite(p, "#abcdef", "")
   assert(fav.hex == "ABCDEF" and fav.name == "ABCDEF" and fav.desc == "" and fav.folder == nil)
   local none, err = Store.AddFavorite(p, "xyz", "bad")
   assert(none == nil and err == "badhex")
end

function T.test_update_rejects_empty_name_and_flattens_newlines()
   local p = fresh()
   local fav = Store.AddFavorite(p, "112233", "Ink")
   assert(Store.UpdateFavorite(p, fav.id, { name = "   " }) == false and fav.name == "Ink")
   assert(Store.UpdateFavorite(p, fav.id, { name = " Night ", desc = "a\nb" }))
   assert(fav.name == "Night" and fav.desc == "a b")
   assert(Store.UpdateFavorite(p, fav.id, { hex = "nope" }) == false and fav.hex == "112233")
end

function T.test_folders_unique_names_and_delete_unfiles()
   local p = fresh()
   local f = Store.AddFolder(p, "UI")
   assert(Store.AddFolder(p, "ui") == nil and Store.AddFolder(p, "  ") == nil)
   local fav = Store.AddFavorite(p, "112233", "Ink", "", f.id)
   assert(Store.RenameFolder(p, f.id, "Frames") and Store.GetFolder(p, f.id).name == "Frames")
   Store.DeleteFolder(p, f.id)
   assert(Store.GetFolder(p, f.id) == nil and fav.folder == nil)
end

function T.test_move_and_counts()
   local p = fresh()
   local f = Store.AddFolder(p, "UI")
   local a = Store.AddFavorite(p, "112233", "A")
   Store.AddFavorite(p, "445566", "B")
   Store.MoveFavorite(p, a.id, f.id)
   Store.MoveFavorite(p, a.id, 9999) -- unknown folder: ignored
   local c = Store.CountByFolder(p)
   assert(c.all == 2 and c.unfiled == 1 and c[f.id] == 1)
end

function T.test_filter_by_folder_query_and_sort()
   local p = fresh()
   local f = Store.AddFolder(p, "UI")
   Store.AddFavorite(p, "3FC7EB", "mage blue", "", f.id)
   Store.AddFavorite(p, "F48CBA", "Paladin", "pink-ish")
   Store.AddFavorite(p, "C69B6D", "Brown")
   local all = Store.Filter(p, "all", "")
   assert(#all == 3 and all[1].name == "Brown" and all[2].name == "mage blue")
   assert(#Store.Filter(p, "unfiled") == 2 and #Store.Filter(p, f.id) == 1)
   assert(#Store.Filter(p, "all", "PINK") == 1) -- description
   assert(#Store.Filter(p, "all", "#3fc7") == 1) -- hex, leading # ignored
   assert(#Store.Filter(p, f.id, "paladin") == 0) -- folder & query combine
end

function T.test_filter_query_is_plain_text()
   local p = fresh()
   Store.AddFavorite(p, "112233", "50% (gray) [x].")
   for _, q in ipairs({ "%", "(", "[", ".", "% (g" }) do
      assert(#Store.Filter(p, "all", q) == 1, q)
   end
   assert(#Store.Filter(p, "all", "%a") == 0)
end

function T.test_validate_repairs_bad_data()
   local p = {
      favorites = {
         { id = 1, hex = "3fc7eb", name = "ok", folder = 77 },
         { id = 2, hex = 12, name = "bad hex" },
         { id = 3, hex = "112233", name = "" },
         "junk",
         { id = 9, hex = "445566", name = "no desc", desc = false },
      },
      folders = { { id = 4, name = "" }, "junk" },
      nextId = 2,
      openWithPicker = "yes",
   }
   Store.Validate(p)
   assert(#p.favorites == 2 and p.favorites[1].hex == "3FC7EB" and p.favorites[1].folder == nil)
   assert(p.favorites[2].desc == "" and #p.folders == 0)
   assert(p.nextId > 9 and p.openWithPicker == true)
   Store.Validate({ favorites = "nope", folders = 5 }) -- must not error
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
