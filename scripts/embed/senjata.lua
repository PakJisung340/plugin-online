-- senjata.lua: port recoilku.lua (FiveM, "lucky_skin") untuk PS4, aktif selama mode Roleplay.
-- Senjata yang dimiliki tapi tidak sedang dipegang tampil di badan (punggung / pinggang). Begitu dipegang, propnya hilang.
-- Tanpa ESX dan tanpa event inventory: milik senjata dicek langsung dari ped (HAS_PED_GOT_WEAPON) tiap 0,5 detik,
-- jadi otomatis ikut job.lua / inventory.lua / admin yang memberi atau mengambil senjata.
-- Tidak ada tombol.
--
-- Sinkron: daftar senjata yang tampil di badanmu dikirim ke teman lewat paket "J" ("senjata <bitmask hex>") dan ditempel
-- di ped teman di layarmu, sama seperti versi FiveM di mana prop-nya terlihat pemain lain.

local N = Native

---------------------------------------------------------------- pengaturan
local TULANG = 24818                -- SKEL_Spine3 (punggung)
local SIKLUS_MS = 500
local KIRIM_ULANG_MS = 6000         -- kirim ulang daftar ke teman tiap sekian ms (kalau ped teman dibuat ulang)
local KADALUARSA_MS = 20000         -- daftar teman dianggap basi kalau tidak ada kabar selama ini

-- { weapon, model prop, x, y, z, rotX, rotY, rotZ }  (diambil dari recoilku.lua)
local SENJATA = {
  { "WEAPON_KNIFE", "prop_w_me_knife_01", -0.22, -0.11, -0.13, 0.0, 0.0, 0.0 },
  { "WEAPON_DAGGER", "prop_w_me_dagger", -0.21, -0.11, -0.13, 0.0, 0.0, 0.0 },
  { "WEAPON_SWITCHBLADE", "w_me_switchblade", -0.24, -0.11, -0.13, 0.0, 0.0, 0.0 },
  { "WEAPON_CROWBAR", "w_me_crowbar", -0.24, -0.2, -0.11, 0.0, 20.0, 0.0 },
  { "WEAPON_WRENCH", "w_me_wrench", -0.24, -0.2, -0.13, 0.0, 20.0, 0.0 },
  { "WEAPON_GOLFCLUB", "prop_golf_iron_01", -0.24, -0.2, -0.09, 0.0, 200.0, 0.0 },
  { "WEAPON_NIGHTSTICK", "w_me_nightstick", -0.15, 0.1, 0.17, -100.0, -100.0, 10.0 },
  { "WEAPON_MOLOTOV", "w_ex_molotov", -0.3, 0.1, 0.17, 0.0, 90.0, 0.0 },
  { "WEAPON_FLASHLIGHT", "w_me_flashlight", -0.2, 0.14, 0.12, 0.0, -90.0, 0.0 },
  { "WEAPON_FLARE", "w_am_flare", -0.33, 0.14, 0.12, 0.0, 90.0, 0.0 },
  { "WEAPON_HAMMER", "prop_tool_hammer", -0.35, 0.0, 0.16, -100.0, 100.0, 10.0 },
  { "WEAPON_STONE_HATCHET", "w_me_stonehatchet", -0.1, -0.15, -0.0, 0.0, 90.0, 0.0 },
  { "WEAPON_HATCHET", "prop_w_me_hatchet", -0.1, -0.15, -0.0, 0.0, 90.0, 0.0 },
  { "WEAPON_BATTLEAXE", "w_me_battleaxe", -0.1, -0.15, -0.0, 0.0, 90.0, 0.0 },
  { "WEAPON_BAT", "w_me_bat", 0.3, -0.15, -0.2, 0.0, -50.0, 0.0 },
  { "WEAPON_FIREWORK", "w_lr_firework", 0.2, -0.15, -0.2, 0.0, 50.0, 0.0 },
  { "WEAPON_POOLCUE", "w_me_poolcue", 0.25, -0.13, 0.2, -150.0, -100.0, -70.0 },
  { "WEAPON_MACHETE", "prop_ld_w_me_machette", -0.17, -0.02, 0.17, -100.0, -100.0, 10.0 },
  { "WEAPON_PISTOL", "w_pi_pistol", -0.29, 0.02, -0.2, 90.0, -170.0, 0.0 },
  { "WEAPON_APPISTOL", "w_pi_appistol", -0.29, 0.02, -0.2, 90.0, -170.0, 0.0 },
  { "WEAPON_PISTOL50", "w_pi_pistol50", -0.2, -0.1, -0.03, 180.0, 160.0, 0.0 },
  { "WEAPON_VINTAGEPISTOL", "w_pi_vintage_pistol", -0.2, -0.1, -0.03, 180.0, 160.0, 0.0 },
  { "WEAPON_HEAVYPISTOL", "w_pi_heavypistol", -0.29, 0.02, -0.2, 90.0, -170.0, 0.0 },
  { "WEAPON_SNSPISTOL", "w_pi_sns_pistol", -0.2, -0.1, -0.03, 180.0, 160.0, 0.0 },
  { "WEAPON_FLAREGUN", "w_pi_flaregun", -0.2, -0.1, -0.03, 180.0, 160.0, 0.0 },
  { "WEAPON_REVOLVER", "w_pi_revolver", -0.2, -0.1, -0.03, 180.0, 160.0, 0.0 },
  { "WEAPON_STUNGUN", "w_pi_stungun", -0.25, 0.04, -0.2, 90.0, -170.0, 0.0 },
  { "WEAPON_COMBATPISTOL", "w_pi_combatpistol", -0.25, 0.04, -0.2, 90.0, -170.0, 0.0 },
  { "WEAPON_MACHINEPISTOL", "w_sb_compactsmg", 0.05, -0.2, -0.0, 0.0, 180.0, 0.0 },
  { "WEAPON_MINISMG", "w_sb_minismg", 0.05, -0.2, -0.0, 0.0, 180.0, 0.0 },
  { "WEAPON_MICROSMG", "w_sb_microsmg_luxe", 0.0, -0.2, -0.0, 0.0, 180.0, 0.0 },
  { "WEAPON_SMG", "w_sb_smg", 0.1, -0.2, -0.15, 90.0, 180.0, 0.0 },
  { "WEAPON_HEAVYSNIPER", "w_sr_heavysniper", 0.2, -0.2, 0.15, 90.0, 180.0, 0.0 },
  { "WEAPON_ASSAULTRIFLE", "w_ar_assaultrifle", 0.15, -0.2, -0.15, 90.0, 180.0, 0.0 },
  { "WEAPON_COMPACTRIFLE", "w_ar_assaultrifle_smg", 0.15, -0.2, -0.15, 90.0, 180.0, 0.0 },
  { "WEAPON_CARBINERIFLE", "w_ar_carbinerifle", 0.15, -0.2, -0.15, 90.0, 180.0, 0.0 },
  { "WEAPON_SPECIALCARBINE", "w_ar_specialcarbine", 0.08, -0.2, -0.15, 90.0, 180.0, 0.0 },
  { "WEAPON_PUMPSHOTGUN", "w_sg_pumpshotgun", -0.25, -0.11, -0.21, 90.0, -170.0, 0.0 },
  { "WEAPON_MUSKET", "w_ar_musket", 0.2, -0.2, 0.15, 90.0, 180.0, 0.0 },
}

---------------------------------------------------------------- alat bantu
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end
local function ada(e) return e ~= nil and e ~= 0 and ya(N.DOES_ENTITY_EXIST(e)) end
local function samaHash(a, b)
  local ia, ib = math.tointeger(a), math.tointeger(b)
  return ia ~= nil and ib ~= nil and (ia & 0xFFFFFFFF) == (ib & 0xFFFFFFFF)
end

local hashSenjata, hashModel = {}, {}
for i, d in ipairs(SENJATA) do
  hashSenjata[i] = native.joaat(d[1])
  hashModel[i] = native.joaat(d[2])
end

local idbuf = native.alloc(4)
local function hapusObjek(o)
  if ada(o) then
    N.SET_ENTITY_AS_MISSION_ENTITY(o, true, true)
    native.poke(idbuf, "i32", o)
    N.DELETE_OBJECT(idbuf)
  end
end

local function muatModel(h)
  if not ya(N.IS_MODEL_IN_CDIMAGE(h)) then return false end
  N.REQUEST_MODEL(h)
  local t = GetGameTimer()
  while not ya(N.HAS_MODEL_LOADED(h)) and GetGameTimer() - t < 1500 do Wait(0) end
  return ya(N.HAS_MODEL_LOADED(h))
end

---------------------------------------------------------------- set prop di satu ped
local function buatSet() return { ped = nil, obj = {}, gagal = {} } end

local function bersihkan(s)
  for i, o in pairs(s.obj) do hapusObjek(o); s.obj[i] = nil end
  s.ped = nil
end

local function pasang(s, ped, i)
  local d = SENJATA[i]
  if not muatModel(hashModel[i]) then s.gagal[i] = GetGameTimer() + 30000; return end   -- model tidak ada: jangan dicoba tiap siklus
  local o = N.CREATE_OBJECT(hashModel[i], 1.0, 1.0, 1.0, false, false, false)
  if not ada(o) then return end
  N.ATTACH_ENTITY_TO_ENTITY(o, ped, N.GET_PED_BONE_INDEX(ped, TULANG), d[3], d[4], d[5], d[6], d[7], d[8],
    true, true, false, false, 2, true)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(hashModel[i])
  s.obj[i] = o
end

-- samakan prop di ped dengan daftar yang diinginkan mau = { [indeks] = true }
local function selaraskan(s, ped, mau)
  if s.ped ~= ped then bersihkan(s); s.ped = ped end
  for i, o in pairs(s.obj) do
    if not mau[i] or not ada(o) or not ya(N.IS_ENTITY_ATTACHED_TO_ENTITY(o, ped)) then hapusObjek(o); s.obj[i] = nil end
  end
  local now = GetGameTimer()
  for i in pairs(mau) do
    if not s.obj[i] and now >= (s.gagal[i] or 0) then pasang(s, ped, i) end
  end
end

---------------------------------------------------------------- senjataku
local maskSaya = 0

CreateThread(function()
  local milik = buatSet()
  while true do
    if aktif() then
      local ped = N.PLAYER_PED_ID()
      local pegang = N.GET_SELECTED_PED_WEAPON(ped)
      local mau, mask = {}, 0
      for i, h in ipairs(hashSenjata) do
        if ya(N.HAS_PED_GOT_WEAPON(ped, h, false)) and not samaHash(pegang, h) then
          mau[i] = true
          mask = mask | (1 << (i - 1))
        end
      end
      selaraskan(milik, ped, mau)
      maskSaya = mask
    else
      bersihkan(milik)
      maskSaya = 0
    end
    Wait(SIKLUS_MS)
  end
end)

---------------------------------------------------------------- kirim ke teman
CreateThread(function()
  local terakhir, kirimAt, adaTeman = -1, 0, false
  while true do
    if aktif() and ROLEPLAY.kirimJob then
      local now = GetGameTimer()
      local teman = ROLEPLAY.semua and next(ROLEPLAY.semua()) ~= nil     -- ada pemain lain yang terlihat
      if teman and (maskSaya ~= terakhir or now - kirimAt >= KIRIM_ULANG_MS or not adaTeman) then
        terakhir, kirimAt = maskSaya, now
        ROLEPLAY.kirimJob(string.format("senjata %x", maskSaya), "~")      -- ke semua pemain yang melihatku
      end
      adaTeman = teman
    else
      adaTeman = false
    end
    Wait(300)
  end
end)

---------------------------------------------------------------- senjata pemain lain (ditempel ke ped mereka di layarku)
local maskTeman = {}          -- id pemain -> { m = mask, at = waktu kabar terakhir }

PESAN_EKSTRA = PESAN_EKSTRA or {}
PESAN_EKSTRA.senjata = function(t, dari)
  local m = tonumber(t[2] or "", 16)
  if m and dari then maskTeman[dari] = { m = m, at = GetGameTimer() } end
end

CreateThread(function()
  local sets = {}           -- id pemain -> set prop senjata di pedmu
  while true do
    local semua = aktif() and ROLEPLAY.semua and ROLEPLAY.semua() or nil
    local now = GetGameTimer()
    if semua then
      for id, P in pairs(semua) do
        local tp = P.ped and ya(N.DOES_ENTITY_EXIST(P.ped)) and P.ped or nil
        local info = maskTeman[id]
        if tp and info and now - info.at < KADALUARSA_MS then
          local mau = {}
          for i = 1, #SENJATA do
            if (info.m >> (i - 1)) & 1 == 1 then mau[i] = true end
          end
          sets[id] = sets[id] or buatSet()
          selaraskan(sets[id], tp, mau)
        elseif sets[id] then
          bersihkan(sets[id])
        end
      end
    end
    for id, set in pairs(sets) do                       -- pemain sudah hilang: buang propnya
      if not (semua and semua[id]) then bersihkan(set); sets[id] = nil; maskTeman[id] = nil end
    end
    Wait(SIKLUS_MS)
  end
end)
