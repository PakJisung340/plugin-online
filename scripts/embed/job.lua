-- job.lua: sistem job untuk mode Roleplay. Jadwal, uang, dan lima job:
--   1 Polisi   2 Mechanic   3 Medis   4 Taxi   5 Pedagang
-- Fitur diadaptasi dari esx_policejob (lucky_polisi), esx_ambulancejob, esx_mechanicjob, esx_taxijob, lucky_pedagang.
--
-- Cara pakai di game (tombol PS4):
--   * Semua job WHITELIST: didapat dari admin (menu jisung_admin > Player List > Atur job) atau direkrut oleh
--     pemain yang sudah ada di job itu (L1 + SEGITIGA dekat teman > "Rekrut teman"). Job Center hanya untuk berhenti kerja.
--   * Markas job (ikon di peta): berdiri di lingkaran, tekan SEGITIGA: duty ON/OFF, pilih kendaraan, simpan kendaraan, armory.
--   * Helipad polisi (lingkaran kedua di markas polisi): ambil helikopter saat duty.
--   * L1 + SEGITIGA di mana saja: menu job (info, rekrut, tagihan, misi NPC, menu khusus job, berhenti kerja).
--   * Di lapangan, SEGITIGA dekat teman / kendaraan = aksi job:
--       Polisi   : interaksi warga (cek ID, borgol, seret, masukkan/keluarkan mobil, denda), interaksi kendaraan
--                  (buka kunci, sita), taruh objek (kerucut, barikade, paku ban).
--       Medis    : tolong pasien (revive), obati kecil / besar, masukkan ke ambulans.
--       Mechanic : perbaiki, bersihkan, buka kunci, sita, flatbed (naik/turun kendaraan), taruh objek.
--       Taxi     : misi penumpang NPC otomatis saat duty di dalam taxi (jemput lalu antar), plus argo untuk teman.
--       Pedagang : misi pelanggan NPC otomatis saat duty (datangi pelanggan, SEGITIGA untuk melayani), jual ke teman.
--   * Menu: atas/bawah pilih, X ok, O kembali.
--
-- Uang dan job tersimpan di database PC (players.json) bersama karakter lewat roleplay.lua.
-- Pesan antar pemain lewat relay (paket "J", huruf/angka/spasi saja, maks 80 karakter). Semua angka dan lokasi ada di bagian pengaturan.

local N = Native

---------------------------------------------------------------- pengaturan
local START_UANG     = 500        -- uang pemain baru
local GAJI_MS        = 600000     -- gaji dibayar tiap ini selama duty (10 menit)
local TOMBOL         = 204        -- SEGITIGA
local RADIUS         = 1.8        -- jarak berdiri di lingkaran
local TARIF_DASAR    = 50         -- taxi (antar teman): argo awal
local TARIF_METER    = 0.08       -- taxi (antar teman): tambahan per meter ($8 per 100 m)
local UPAH_REVIVE    = 300        -- medis: upah menolong pasien sekarat
local UPAH_HEAL      = 60         -- medis: upah mengobati teman yang memang terluka
local HEAL_KECIL     = 0.30       -- obati kecil: tambah segini dari sisa darah (0.30 = 30%)
local UPAH_SERVIS    = 150        -- mechanic: upah memperbaiki kendaraan rusak milik teman / kendaraan di jalan
local JEDA_SERVIS_MS = 120000     -- kendaraan yang sama baru bisa dibayar lagi setelah ini
local BORGOL_MAKS_MS = 600000     -- borgol lepas sendiri setelah ini
local TAWARAN_MS     = 25000      -- tawaran / tagihan hangus setelah ini
local POS_HUD_X, POS_HUD_Y = 0.90, 0.075    -- tulisan job dan uang di layar

-- misi NPC (taxi, pedagang, mechanic), seperti NPCJobEarnings di ESX: upah = acak antara {min, maks}
local MISI_JEDA_MS   = 15000      -- jeda sebelum misi berikutnya
local MISI_MIN_JARAK = 500        -- taxi: tujuan minimal sejauh ini dari tempat jemput
local MUNCUL_JARAK   = 130.0      -- NPC / kendaraan misi baru dimunculkan saat pemain sudah sedekat ini
local UPAH_TAXI      = { 120, 300 }
local UPAH_PELANGGAN = { 60, 140 }
local UPAH_DEREK     = { 200, 350 }   -- mechanic; ditarik ke markas dengan flatbed dapat 1,5x

local OBJEK_MAKS     = 12         -- jumlah objek (kerucut, barikade, paku ban) yang boleh terpasang sekaligus
local TAGIHAN        = { 100, 250, 500, 1000 }

local JOBCENTER = { x = -265.0, y = -963.6, z = 31.2, sprite = 351 }

-- id = urutan. base = lingkaran markas. armada = { { model, nama }, ... } (model addon yang belum terpasang akan ditolak sendiri).
local JOBS = {
  { id = 1, nama = "Polisi",   gaji = 400, sprite = 60,  warna = 3,  base = { x = 454.6,  y = -1017.4, z = 28.4 },
    armada = { { "police", "Mobil patroli" }, { "police2", "Patroli Buffalo" }, { "police3", "Patroli Interceptor" },
               { "policeb", "Motor polisi" }, { "riot", "Mobil huru-hara" },
               { "mazda6", "Sedan polisi (addon)" }, { "r1200rtp", "Motor polantas (addon)" } },
    heli = { model = "polmav", nama = "Helikopter polisi", ambil = { x = 461.1, y = -981.5, z = 43.6 },
             spawn = { x = 449.5, y = -981.2, z = 43.7, h = 92.6 } } },
  { id = 2, nama = "Mechanic", gaji = 300, sprite = 446, warna = 47, base = { x = -347.3, y = -133.4,  z = 39.0 },
    armada = { { "flatbed", "Truk derek (flatbed)" }, { "towtruck", "Mobil derek" }, { "slamvan3", "SlamVan" } } },
  { id = 3, nama = "Medis",    gaji = 400, sprite = 61,  warna = 1,  base = { x = 307.7,  y = -1433.4, z = 28.9 },
    armada = { { "ambulance", "Ambulans" }, { "baller", "Mobil medis" }, { "klx151", "Motor medis (addon)" } } },
  { id = 4, nama = "Taxi",     gaji = 250, sprite = 198, warna = 5,  base = { x = 909.5,  y = -177.0,  z = 74.2 },
    armada = { { "taxi", "Taxi" } } },
  { id = 5, nama = "Pedagang", gaji = 150, sprite = 52,  warna = 2,  base = { x = 195.2,  y = -934.0,  z = 30.7 },
    armada = { { "bodhi2", "Tahu bulat" }, { "cruiser", "Sepeda cilok" } } },
}

-- armory polisi (seperti Config.AuthorizedWeapons di lucky_polisi): { kode, nama, peluru }
local ARSENAL = {
  { "weapon_stungun",      "Stun gun",       120 },
  { "weapon_nightstick",   "Tongkat polisi", 1 },
  { "weapon_flashlight",   "Senter",         1 },
  { "weapon_combatpistol", "Combat pistol",  120 },
  { "weapon_pumpshotgun",  "Pump shotgun",   60 },
  { "weapon_smg",          "SMG",            150 },
  { "weapon_carbinerifle", "Carbine rifle",  150 },
}
local PAKET_STANDAR = { "weapon_stungun", "weapon_nightstick", "weapon_combatpistol" }

local DENDA = {   -- seperti menu denda esx_policejob
  { "Pelanggaran lalu lintas", 200 },
  { "Pelanggaran ringan",      500 },
  { "Pelanggaran sedang",      1000 },
  { "Pelanggaran berat",       2500 },
}

local OBJEK_DEF = {   -- kode (dikirim ke teman) = { model, nama }
  kerucut  = { "prop_roadcone02a",    "Kerucut" },
  barikade = { "prop_barrier_work05", "Barikade" },
  paku     = { "p_ld_stinger_s",      "Paku ban" },
}

local BARANG = {   -- yang dijual pedagang ke teman
  { kode = "roti",   nama = "Roti",        harga = 40, lapar = 35, haus = 0 },
  { kode = "burger", nama = "Burger",      harga = 70, lapar = 60, haus = 0 },
  { kode = "air",    nama = "Air mineral", harga = 25, lapar = 0,  haus = 40 },
  { kode = "soda",   nama = "Soda",        harga = 45, lapar = 5,  haus = 30 },
}

local MODEL_NPC   = { "a_m_y_business_01", "a_f_y_business_01", "a_m_m_business_01", "a_f_m_business_02",
                      "a_m_y_hipster_01", "a_f_y_hipster_01", "a_m_y_stbla_01", "a_f_y_tourist_01" }
local MODEL_RUSAK = { "blista", "asea", "asterope", "buffalo", "banshee", "adder" }   -- Config.Vehicles di esx_mechanicjob

-- lokasi misi NPC (JobLocations di esx_taxijob): { x, y, z }
local LOKASI = {
  { 293.5, -590.2, 42.7 }, { 253.4, -375.9, 44.1 }, { 120.8, -300.4, 45.1 }, { -38.4, -381.6, 38.3 },
  { -107.4, -614.4, 35.7 }, { -252.3, -856.5, 30.6 }, { -236.1, -988.4, 28.8 }, { -277.0, -1061.2, 25.7 },
  { -576.5, -999.0, 21.8 }, { -602.8, -952.6, 21.6 }, { -790.7, -961.9, 14.9 }, { -912.6, -864.8, 15.0 },
  { -1069.8, -792.5, 18.8 }, { -1306.9, -854.1, 15.1 }, { -1468.5, -681.4, 26.2 }, { -1380.9, -452.7, 34.1 },
  { -1326.3, -394.8, 36.1 }, { -1383.7, -270.0, 42.5 }, { -1679.6, -457.3, 39.4 }, { -1812.5, -416.9, 43.7 },
  { -2043.6, -268.3, 23.0 }, { -2186.4, -421.6, 12.7 }, { -1862.1, -586.5, 11.2 }, { -1859.5, -617.6, 10.9 },
  { -1635.0, -988.3, 12.6 }, { -1284.0, -1154.2, 5.3 }, { -1126.5, -1338.1, 4.6 }, { -867.9, -1159.7, 5.0 },
  { -847.5, -1141.4, 6.3 }, { -722.6, -1144.6, 10.2 }, { -575.5, -318.4, 34.5 }, { -592.3, -224.9, 36.1 },
  { -559.6, -162.9, 37.8 }, { -535.0, -65.7, 40.6 }, { -758.2, -36.7, 37.3 }, { -1375.9, 21.0, 53.2 },
  { -1320.2, -128.0, 48.1 }, { -1285.7, 294.3, 64.5 }, { -1245.7, 386.5, 75.1 }, { -760.4, 285.0, 85.1 },
  { -626.8, 254.1, 81.1 }, { -563.6, 268.0, 82.5 }, { -486.8, 272.0, 82.8 }, { 88.3, 250.9, 108.2 },
  { 234.1, 344.7, 105.0 }, { 435.0, 96.7, 99.2 }, { 482.6, -142.5, 58.2 }, { 762.7, -786.5, 25.9 },
  { 809.1, -1290.8, 25.8 }, { 490.8, -1751.4, 28.1 }, { 432.4, -1856.1, 27.0 }, { 164.3, -1734.5, 28.9 },
  { -57.7, -1501.4, 31.1 }, { 52.2, -1566.7, 29.0 }, { 310.2, -1376.8, 31.4 }, { 182.0, -1332.8, 28.9 },
  { -74.6, -1100.6, 25.7 }, { -887.0, -2187.5, 8.1 }, { -749.6, -2296.6, 12.5 }, { -1064.8, -2560.7, 19.7 },
  { -1033.4, -2730.2, 19.7 }, { -1018.7, -2732.0, 13.3 }, { 797.4, -174.4, 72.7 }, { 508.2, -117.9, 60.8 },
  { 159.5, -27.6, 67.4 }, { -36.4, -106.9, 57.0 }, { -355.8, -270.4, 33.0 }, { -831.2, -76.9, 37.3 },
  { -1038.7, -214.6, 37.0 }, { 1918.4, 3691.4, 32.3 }, { 1820.2, 3697.1, 33.5 }, { 1619.3, 3827.2, 34.5 },
  { 1418.6, 3602.2, 34.5 }, { 1944.9, 3856.3, 31.7 }, { 2285.3, 3839.4, 34.0 }, { 2760.9, 3387.8, 55.7 },
  { 1952.8, 2627.7, 45.4 }, { 1051.4, 474.8, 93.7 }, { 866.4, 17.6, 78.7 }, { 319.0, 167.4, 103.3 },
  { 88.8, 254.1, 108.2 }, { -44.9, 70.4, 72.4 }, { -115.5, 84.3, 70.8 }, { -384.8, 226.9, 83.5 },
  { -578.7, 139.1, 61.3 }, { -651.3, -584.9, 34.1 }, { -571.8, -1195.6, 17.9 }, { -1513.3, -670.0, 28.4 },
  { -1297.5, -654.9, 26.1 }, { -1645.5, 144.6, 61.7 }, { -1160.6, 744.4, 154.6 }, { -798.1, 831.7, 204.4 },
}

---------------------------------------------------------------- alat bantu
local buf = native.alloc(4)
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function me() return N.PLAYER_PED_ID() end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end
local function sekarat() return KEMATIAN ~= nil and KEMATIAN.sekarat end
local function tekan(c) return ya(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c)) end
local function tahan(c) return ya(N.IS_DISABLED_CONTROL_PRESSED(0, c)) end
local function lapor(s) native.notify(s) end
local function ada(e) return e ~= nil and e ~= 0 and ya(N.DOES_ENTITY_EXIST(e)) end
local function samaModel(a, b)
  local ia, ib = math.tointeger(a), math.tointeger(b)
  return ia ~= nil and ib ~= nil and (ia & 0xFFFFFFFF) == (ib & 0xFFFFFFFF)
end
local function jarak(ax, ay, az, bx, by, bz) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end
pcall(function() math.randomseed(GetGameTimer()) end)
local function acak(r) return math.random(r[1], r[2]) end

local function rupiah(n)
  local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1."):reverse()
  return "$" .. (s:gsub("^%.", ""))
end

local function angka(s, maks)
  local n = tonumber(s)
  if not n or n < 0 then return nil end
  return math.min(math.floor(n), maks)
end

local function teks(str, x, y, skala, r, g, b)
  N.SET_TEXT_FONT(4)
  N.SET_TEXT_SCALE(skala, skala)
  N.SET_TEXT_COLOUR(r or 255, g or r or 255, b or r or 255, 255)
  N.SET_TEXT_CENTRE(true)
  N.SET_TEXT_OUTLINE()
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(str)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x, y)
end

-- hapus entitas lewat pointer (fn: "DELETE_PED", "DELETE_VEHICLE", "DELETE_OBJECT")
local function hapusEntitas(e, fn)
  if ada(e) then
    N.SET_ENTITY_AS_MISSION_ENTITY(e, true, true)
    native.poke(buf, "i32", e)
    N[fn](buf)
  end
end

local buang = {}   -- entitas yang dihapus nanti: { e, fn, at }
local function buangNanti(e, fn, ms) if e then buang[#buang + 1] = { e = e, fn = fn, at = GetGameTimer() + ms } end end

local function muatModel(nama)
  local model = native.joaat(nama)
  if not ya(N.IS_MODEL_IN_CDIMAGE(model)) then return nil end
  N.REQUEST_MODEL(model)
  local t = GetGameTimer()
  while not ya(N.HAS_MODEL_LOADED(model)) and GetGameTimer() - t < 5000 do Wait(0) end
  if not ya(N.HAS_MODEL_LOADED(model)) then return nil end
  return model
end

local function tanahZ(x, y, z)
  N.REQUEST_COLLISION_AT_COORD(x, y, z)
  if ya(N.GET_GROUND_Z_FOR_3D_COORD(x, y, z + 20.0, buf, false)) then return native.peek(buf, "f32") end
  return z
end

-- kursi penumpang pertama yang kosong (kursi sopir tidak pernah dipilih), nil = penuh
local function kursiKosong(v)
  local maks = N.GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS(v) or 0
  for k = 0, maks - 1 do
    local p = N.GET_PED_IN_VEHICLE_SEAT(v, k)
    if p == 0 or p == nil then return k end
  end
  return nil
end

---------------------------------------------------------------- data pemain
local state = { job = 0, duty = false, uang = 0 }
JOB = {}

local function simpan() ROLEPLAY.simpanJob(state.job, state.uang) end
local function jobAktif() return JOBS[state.job] end
local function bekerja(id) return state.job == id and state.duty end

function JOB.uang() return state.uang end
function JOB.job() return state.job end
function JOB.duty() return state.duty end
function JOB.tambahUang(n) state.uang = state.uang + math.max(0, math.floor(n)); simpan() end
-- mengurangi sebanyak mungkin sampai n; return jumlah yang benar-benar terpotong
function JOB.kurangUang(n)
  local k = math.min(state.uang, math.max(0, math.floor(n)))
  state.uang = state.uang - k; simpan()
  return k
end

---------------------------------------------------------------- blip
local blips, blipPasien = {}, nil

local function buatBlip(x, y, z, sprite, warna, nama)
  local b = N.ADD_BLIP_FOR_COORD(x, y, z)
  N.SET_BLIP_SPRITE(b, sprite)
  N.SET_BLIP_COLOUR(b, warna)
  N.SET_BLIP_AS_SHORT_RANGE(b, false)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(nama)
  N.END_TEXT_COMMAND_SET_BLIP_NAME(b)
  BLIP_AMAN[b] = true
  return b
end

local function hapusBlip(b)
  if b and ya(N.DOES_BLIP_EXIST(b)) then N.REMOVE_BLIP(b) end
  if b then BLIP_AMAN[b] = nil end
end

local function pasangBlip()
  for _, b in ipairs(blips) do hapusBlip(b) end
  blips = {}
  if not aktif() then return end
  blips[1] = buatBlip(JOBCENTER.x, JOBCENTER.y, JOBCENTER.z, JOBCENTER.sprite, 0, "Job Center")
  local j = jobAktif()
  if j then blips[2] = buatBlip(j.base.x, j.base.y, j.base.z, j.sprite, j.warna, "Markas " .. j.nama) end
end

---------------------------------------------------------------- menu
local menu = nil   -- { judul, item = { {label, fn} }, sel }

local function bukaMenu(judul, item) menu = { judul = judul, item = item, sel = 1 } end

local function gambarMenu()
  local m = menu
  local n = #m.item
  N.DRAW_RECT(0.17, 0.5, 0.28, 0.1 + n * 0.05, 15, 15, 15, 210)
  teks(m.judul, 0.17, 0.5 - (0.1 + n * 0.05) / 2 + 0.008, 0.55, 255)
  for i, it in ipairs(m.item) do
    local y = 0.5 - (n * 0.05) / 2 + (i - 1) * 0.05 + 0.02
    local pilih = i == m.sel
    if pilih then N.DRAW_RECT(0.17, y + 0.018, 0.27, 0.045, 240, 240, 240, 255) end
    teks(it[1], 0.17, y, 0.38, pilih and 10 or 230)
  end
end

local function jalankanMenu()
  N.DISABLE_ALL_CONTROL_ACTIONS(0)
  local m = menu
  if tekan(172) then m.sel = (m.sel - 2) % #m.item + 1 end
  if tekan(173) then m.sel = m.sel % #m.item + 1 end
  gambarMenu()
  if tekan(202) then menu = nil
  elseif tekan(201) then
    local it = m.item[m.sel]
    menu = nil
    CreateThread(function() it[2]() end)       -- aksi boleh menunggu (Wait) tanpa menahan gambar
  end
end

---------------------------------------------------------------- kendaraan, animasi, progres
local kendaraanKerja
local sibuk = false

local function hapusKendaraan()
  hapusEntitas(kendaraanKerja, "DELETE_VEHICLE")
  kendaraanKerja = nil
end

-- k = { model, nama }; titik (opsional) = { x, y, z, h } untuk helikopter di helipad
local function ambilKendaraan(j, k, titik)
  local model = muatModel(k[1])
  if not model then lapor("kendaraan tidak tersedia / gagal dimuat"); return end
  hapusKendaraan()
  local ped = me()
  local x, y, z, h
  if titik then x, y, z, h = titik.x, titik.y, titik.z, titik.h
  else
    x, y, z = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(ped, 0.0, 5.0, 0.0)
    h = N.GET_ENTITY_HEADING(ped)
  end
  local v = N.CREATE_VEHICLE(model, x, y, z, h, false, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if not ada(v) then lapor("kendaraan gagal dibuat"); return end
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v, 5.0)
  N.SET_PED_INTO_VEHICLE(ped, v, -1)
  kendaraanKerja = v
  lapor(k[2] .. " siap")
end

local function animasi(dict, anim, flag)
  N.REQUEST_ANIM_DICT(dict)
  local t = GetGameTimer()
  while not ya(N.HAS_ANIM_DICT_LOADED(dict)) and GetGameTimer() - t < 2000 do Wait(0) end
  if ya(N.HAS_ANIM_DICT_LOADED(dict)) then
    N.TASK_PLAY_ANIM(me(), dict, anim, 8.0, -8.0, -1, flag, 0.0, false, false, false)
  end
end

-- return true kalau selesai, false kalau dibatalkan (tombol O, sekarat, keluar roleplay)
local function progres(label, ms, dict, anim)
  sibuk = true
  if dict then animasi(dict, anim, 1) end
  local t0 = GetGameTimer()
  local selesai = true
  while GetGameTimer() - t0 < ms do
    if not aktif() or sekarat() then selesai = false; break end
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    if tekan(202) then selesai = false; break end
    local f = (GetGameTimer() - t0) / ms
    N.DRAW_RECT(0.5, 0.9, 0.22, 0.02, 0, 0, 0, 190)
    N.DRAW_RECT(0.39 + 0.11 * f, 0.9, 0.22 * f, 0.012, 240, 240, 240, 255)
    teks(label, 0.5, 0.855, 0.42, 255)
    Wait(0)
  end
  N.CLEAR_PED_TASKS(me())
  sibuk = false
  return selesai
end

---------------------------------------------------------------- objek jalan (kerucut, barikade, paku ban)
local objek = {}        -- { e, kode, x, y, z }
local pakuCek = 0       -- jeda antar ban pecah

local function hapusObjek(i)
  local o = objek[i]
  if not o then return end
  hapusEntitas(o.e, "DELETE_OBJECT")
  table.remove(objek, i)
end

local function hapusSemuaObjek() while #objek > 0 do hapusObjek(1) end end

local function taruhObjek(kode, x, y, z, h)
  local d = OBJEK_DEF[kode]
  if not d then return end
  while #objek >= OBJEK_MAKS do hapusObjek(1) end
  local model = muatModel(d[1])
  if not model then lapor("objek gagal dimuat"); return end
  local o = N.CREATE_OBJECT(model, x, y, z, false, false, true)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if not ada(o) then return end
  N.SET_ENTITY_HEADING(o, h)
  N.PLACE_OBJECT_ON_GROUND_PROPERLY(o)
  N.FREEZE_ENTITY_POSITION(o, true)
  objek[#objek + 1] = { e = o, kode = kode, x = x, y = y, z = z }
end

local function objekTerdekat(x, y, z, maks)
  local ib, jb = nil, maks
  for i, o in ipairs(objek) do
    local d = jarak(x, y, z, o.x, o.y, o.z)
    if d <= jb then ib, jb = i, d end
  end
  return ib
end

local function bulat(v) return math.floor(v * 10 + 0.5) end

---------------------------------------------------------------- duty
local diseret = false
local borgol, borgolSampai = false, 0
local muatan = nil          -- mechanic: kendaraan yang sedang dinaikkan ke flatbed

local function dutyOff()
  if not state.duty then return end
  state.duty = false
  if state.job == 1 then
    for _, w in ipairs(ARSENAL) do N.REMOVE_WEAPON_FROM_PED(me(), native.joaat(w[1])) end
  end
  if ada(muatan) then N.DETACH_ENTITY(muatan, true, true) end
  muatan = nil
  hapusKendaraan()
end

local MI = {}               -- modul misi NPC (diisi di bawah)

local function ambilJob(id)
  dutyOff()
  if MI.batal then MI.batal("misi dibatalkan") end
  state.job = id
  simpan()
  pasangBlip()
  local j = JOBS[id]
  lapor(j and ("kamu sekarang " .. j.nama .. "\nmarkas ditandai di peta") or "kamu sekarang pengangguran")
end

function JOB.jumlah() return #JOBS end
function JOB.namaJob(id) return JOBS[id] and JOBS[id].nama or "?" end

-- dipanggil jisung_admin.lua: admin menetapkan job (0 = pengangguran)
function JOB.setJob(id, dariAdmin)
  id = math.tointeger(tonumber(id))
  if id == nil or (id ~= 0 and not JOBS[id]) then return false end
  ambilJob(id)
  if dariAdmin then lapor("job ditetapkan admin") end
  return true
end

local function beriSenjata(kode, peluru, pesan)
  N.GIVE_WEAPON_TO_PED(me(), native.joaat(kode), peluru, false, false)
  if pesan then lapor(pesan) end
end

---------------------------------------------------------------- pesan dari teman (status)
local sekaratTeman                 -- { x, y, z } pasien yang menunggu medis
local tawaran                      -- tawaran untuk kita: { jenis = barang | rekrut | tagihan, at, ... }
local meter                        -- taxi: { tarif, x, y, z }
local penumpang = false            -- kita sedang naik taxi teman
local servisTerakhir = {}          -- handle kendaraan -> waktu terakhir dibayar

local function cariBarang(kode)
  for _, b in ipairs(BARANG) do if b.kode == kode then return b end end
end

local function lepasBorgol()
  diseret = false
  if not borgol then return end
  borgol = false
  N.STOP_ANIM_TASK(me(), "mp_arresting", "idle", 1.0)
  N.REMOVE_ANIM_DICT("mp_arresting")
end

local function kabarkan(msg) ROLEPLAY.kirimJob(msg) end

local function dekatTeman(maks)
  local r = ROLEPLAY.teman()
  if not r then return nil end
  local x, y, z = N.GET_ENTITY_COORDS(me(), true)
  if jarak(x, y, z, r.x, r.y, r.z) <= maks then return r end
end

-- kirim ke teman hanya kalau dia ada di dekat kita
local function kePemainDekat(msg, maks)
  if not ROLEPLAY.teman() then lapor("teman belum ada"); return false end
  if not dekatTeman(maks or 6.0) then lapor("dekati temanmu dulu"); return false end
  kabarkan(msg)
  return true
end

-- dipanggil kematian.lua: pemain sendiri mulai sekarat / pulih
function JOB.kabar(apa, x, y, z)
  if apa == "sekarat" then kabarkan(string.format("sekarat %d %d %d", math.floor(x + 0.5), math.floor(y + 0.5), math.floor(z + 0.5)))
  elseif apa == "kritis" then kabarkan("kritis")
  else kabarkan("pulih") end
end

local function perbaikiKendaraanku()
  local ped = me()
  if not ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return false end
  local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
  local rusak = (N.GET_VEHICLE_BODY_HEALTH(v) or 1000.0) < 950.0 or (N.GET_VEHICLE_ENGINE_HEALTH(v) or 1000.0) < 950.0
  N.SET_VEHICLE_FIXED(v)
  N.SET_VEHICLE_DEFORMATION_FIXED(v)
  N.SET_VEHICLE_DIRT_LEVEL(v, 0.0)
  return rusak
end

-- polisi / medis memasukkan kita ke kendaraan terdekat, hanya kalau kita diborgol atau sekarat
local function masukMobil()
  if not (borgol or sekarat()) then return end
  local ped = me()
  if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return end
  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  local v = N.GET_CLOSEST_VEHICLE(x, y, z, 8.0, 0, 70)
  if not ada(v) then lapor("tidak ada kendaraan di dekatmu"); return end
  local k = kursiKosong(v)
  if not k then lapor("kendaraan penuh"); return end
  N.SET_PED_INTO_VEHICLE(ped, v, k)
  diseret = false
end

local function keluarMobil()
  if not (borgol or sekarat()) then return end
  local ped = me()
  if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then
    N.TASK_LEAVE_VEHICLE(ped, N.GET_VEHICLE_PED_IS_IN(ped, false), 16)
  end
end

local function obati(level)
  if sekarat() then kabarkan("heal_ok " .. level .. " 0"); return end
  local ped = me()
  local hp, mx = N.GET_ENTITY_HEALTH(ped), N.GET_ENTITY_MAX_HEALTH(ped)
  local perlu = hp < mx - 10
  if perlu then
    local baru = level == 2 and mx or math.min(mx, hp + math.floor((mx - 100) * HEAL_KECIL))
    N.SET_ENTITY_HEALTH(ped, baru)
    lapor("kamu diobati medis")
  end
  kabarkan("heal_ok " .. level .. " " .. (perlu and "1" or "0"))
end

function JOB.pesan(isi)
  if not aktif() then return end
  local t = {}
  for w in isi:gmatch("%S+") do t[#t + 1] = w end
  local cmd = t[1]
  if cmd == "sekarat" then
    local x, y, z = tonumber(t[2]), tonumber(t[3]), tonumber(t[4])
    if not (x and y and z) then return end
    sekaratTeman = { x = x + 0.0, y = y + 0.0, z = z + 0.0 }
    if bekerja(3) then                                  -- sinyal dari pasien: hanya medis yang sedang duty
      hapusBlip(blipPasien)
      blipPasien = buatBlip(x + 0.0, y + 0.0, z + 0.0, 1, 1, "Pasien sekarat")
      N.SET_NEW_WAYPOINT(x + 0.0, y + 0.0)
      lapor("SINYAL DARURAT!\npasien sekarat, waypoint dipasang")
      kabarkan("sinyal_diterima")
    end
  elseif cmd == "kritis" then
    sekaratTeman = sekaratTeman or { x = 0.0, y = 0.0, z = 0.0 }   -- tanpa alarm; cukup supaya medis di dekatnya bisa menolong
  elseif cmd == "sinyal_diterima" then
    if KEMATIAN and KEMATIAN.sinyalDiterima then KEMATIAN.sinyalDiterima() end
  elseif cmd == "pulih" then
    sekaratTeman = nil
    hapusBlip(blipPasien); blipPasien = nil
  elseif cmd == "revive" then
    if KEMATIAN and KEMATIAN.tolong and KEMATIAN.tolong() then lapor("medis menolongmu") end
  elseif cmd == "heal" then
    obati(t[2] == "2" and 2 or 1)
  elseif cmd == "heal_ok" then
    if t[3] == "1" then JOB.tambahUang(UPAH_HEAL); lapor("pasien diobati\n+" .. rupiah(UPAH_HEAL))
    else lapor("pasien tidak perlu diobati") end
  elseif cmd == "masuk_mobil" then
    masukMobil()
  elseif cmd == "keluar_mobil" then
    keluarMobil()
  elseif cmd == "borgol" then
    if t[2] == "1" then
      borgol, borgolSampai = true, GetGameTimer() + BORGOL_MAKS_MS
      lapor("kamu diborgol")
    else
      if borgol then lapor("borgol dilepas") end
      lepasBorgol()
    end
  elseif cmd == "seret" then
    if t[2] == "1" and borgol then diseret = true; lapor("kamu diseret polisi")
    else diseret = false end
  elseif cmd == "cekid" then
    kabarkan("idinfo " .. state.job .. " " .. (ROLEPLAY.nama() or "Warga"))
  elseif cmd == "idinfo" then
    local id = angka(t[2], 99) or 0
    local nama = #t >= 3 and table.concat(t, " ", 3) or "Warga"
    lapor("KARTU ID\nnama: " .. nama .. "\npekerjaan: " .. (JOBS[id] and JOBS[id].nama or "pengangguran"))
  elseif cmd == "denda" then
    local n = angka(t[2], 5000)
    if n and n > 0 then
      local k = JOB.kurangUang(n)
      lapor("kamu didenda " .. rupiah(k))
    end
  elseif cmd == "objek" then
    local d = OBJEK_DEF[t[2] or ""]
    local x, y, z, h = tonumber(t[3]), tonumber(t[4]), tonumber(t[5]), tonumber(t[6])
    if d and x and y and z and h then taruhObjek(t[2], x / 10.0, y / 10.0, z / 10.0, h + 0.0) end
  elseif cmd == "objek_hapus" then
    local x, y, z = tonumber(t[2]), tonumber(t[3]), tonumber(t[4])
    if x and y and z then
      local i = objekTerdekat(x / 10.0, y / 10.0, z / 10.0, 1.5)
      if i then hapusObjek(i) end
    end
  elseif cmd == "jual" then
    local b = cariBarang(t[2])
    if b and not tawaran then tawaran = { jenis = "barang", barang = b, at = GetGameTimer() } end
  elseif cmd == "rekrut" then
    local id = angka(t[2], 99)
    local j = id and JOBS[id]
    if j then
      if state.job == id then kabarkan("rekrut_tolak 1")
      elseif tawaran then kabarkan("rekrut_tolak 2")
      else tawaran = { jenis = "rekrut", job = j, at = GetGameTimer() } end
    end
  elseif cmd == "rekrut_ok" then
    lapor("temanmu menerima rekrutan")
  elseif cmd == "rekrut_tolak" then
    lapor(t[2] == "1" and "temanmu sudah di job itu" or t[2] == "2" and "temanmu sedang sibuk" or "rekrutan ditolak")
  elseif cmd == "tagih" then
    local n = angka(t[2], 5000)
    if n and n > 0 then
      if tawaran then kabarkan("tagih_tolak 2")
      else tawaran = { jenis = "tagihan", jumlah = n, at = GetGameTimer() } end
    end
  elseif cmd == "tagih_ok" then
    local n = angka(t[2], 5000)
    if n and n > 0 then JOB.tambahUang(n); lapor("tagihan dibayar\n+" .. rupiah(n))
    else lapor("tagihan tidak dibayar (uang kosong)") end
  elseif cmd == "tagih_tolak" then
    lapor(t[2] == "2" and "temanmu sedang sibuk" or "tagihan ditolak")
  elseif cmd == "terima" then
    local b = cariBarang(t[2])
    if b then JOB.tambahUang(b.harga); lapor("terjual: " .. b.nama .. "\n+" .. rupiah(b.harga)) end
  elseif cmd == "tolak" then
    lapor("tawaranmu ditolak")
  elseif cmd == "perbaiki" then
    local rusak = perbaikiKendaraanku()
    kabarkan("perbaiki_ok " .. (rusak and "1" or "0"))
    if rusak then lapor("kendaraanmu diperbaiki mechanic") end
  elseif cmd == "perbaiki_ok" then
    if t[2] == "1" then JOB.tambahUang(UPAH_SERVIS); lapor("servis selesai\n+" .. rupiah(UPAH_SERVIS))
    else lapor("kendaraan tidak rusak") end
  elseif cmd == "tx_naik" then
    if bekerja(4) and ya(N.IS_PED_IN_ANY_VEHICLE(me(), false)) then
      local x, y, z = N.GET_ENTITY_COORDS(me(), true)
      meter = { tarif = TARIF_DASAR + 0.0, x = x, y = y, z = z }
      lapor("penumpang naik\nargo dimulai")
    end
  elseif cmd == "tx_turun" then
    if meter then
      local tarif = math.floor(meter.tarif)
      meter = nil
      kabarkan("tx_bayar " .. tarif)
      lapor("penumpang turun\ntarif " .. rupiah(tarif))
    end
  elseif cmd == "tx_bayar" then
    local n = angka(t[2], 5000)
    if n then
      local k = JOB.kurangUang(n)
      kabarkan("tx_dibayar " .. k)
      lapor("kamu membayar taxi " .. rupiah(k))
    end
  elseif cmd == "tx_dibayar" then
    local n = angka(t[2], 5000)
    if n and n > 0 then JOB.tambahUang(n); lapor("tarif diterima\n+" .. rupiah(n)) end
  end
end

---------------------------------------------------------------- misi NPC (esx_taxijob, lucky_pedagang, esx_mechanicjob)
local misi = nil              -- { jenis, tahap, x, y, z, blip, npc, veh, teks, ... }
local misiOn = true           -- bisa dimatikan di menu job
local misiTunggu = 0

local function pilihLokasi(minJ, maxJ, dx, dy)
  local kandidat = {}
  for _, p in ipairs(LOKASI) do
    local d = jarak(dx, dy, 0.0, p[1], p[2], 0.0)
    if d >= minJ and d <= maxJ then kandidat[#kandidat + 1] = p end
  end
  if #kandidat == 0 then
    for _, p in ipairs(LOKASI) do
      if jarak(dx, dy, 0.0, p[1], p[2], 0.0) >= minJ then kandidat[#kandidat + 1] = p end
    end
  end
  if #kandidat == 0 then kandidat = LOKASI end
  return kandidat[math.random(#kandidat)]
end

local function buatNpc(x, y, z)
  local model = muatModel(MODEL_NPC[math.random(#MODEL_NPC)])
  if not model then return nil end
  local p = N.CREATE_PED(26, model, x, y, z, math.random(0, 359) + 0.0, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if not ada(p) then return nil end
  N.SET_ENTITY_AS_MISSION_ENTITY(p, true, true)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, true)
  N.TASK_STAND_STILL(p, 600000)
  return p
end

local function lepasNpc(p)
  if not ada(p) then return end
  N.CLEAR_PED_TASKS(p)
  N.TASK_WANDER_STANDARD(p, 10.0, 10)
  buangNanti(p, "DELETE_PED", 60000)
end

local function pasangBlipMisi(m, nama)
  hapusBlip(m.blip)
  m.blip = buatBlip(m.x, m.y, m.z, 1, 2, nama)
  N.SET_BLIP_ROUTE(m.blip, true)
end

-- NPC yang masih di dalam kendaraan dibiarkan turun dulu (CLEAR_PED_TASKS akan membatalkannya)
local function lepasNpcMisi(m)
  if not ada(m.npc) then return end
  if ada(m.veh) and ya(N.IS_PED_IN_VEHICLE(m.npc, m.veh, false)) then
    N.TASK_LEAVE_VEHICLE(m.npc, m.veh, 0)
    buangNanti(m.npc, "DELETE_PED", 60000)
  else
    lepasNpc(m.npc)
  end
end

function MI.batal(alasan)
  local m = misi
  if not m then return end
  misi = nil
  hapusBlip(m.blip)
  lepasNpcMisi(m)
  if m.jenis == 2 and ada(m.veh) and m.veh ~= muatan then buangNanti(m.veh, "DELETE_VEHICLE", 60000) end
  misiTunggu = GetGameTimer() + MISI_JEDA_MS
  if alasan then lapor(alasan) end
end

local function misiSelesai(upah, pesan)
  local m = misi
  misi = nil
  hapusBlip(m.blip)
  lepasNpcMisi(m)
  if m.jenis == 2 and ada(m.veh) then
    if m.veh == muatan then N.DETACH_ENTITY(m.veh, true, true); muatan = nil end
    buangNanti(m.veh, "DELETE_VEHICLE", 60000)
  end
  JOB.tambahUang(upah)
  lapor(pesan .. "\n+" .. rupiah(upah))
  misiTunggu = GetGameTimer() + MISI_JEDA_MS
end

local function misiMulai(jenis)
  local x, y = N.GET_ENTITY_COORDS(me(), true)
  local p
  if jenis == 5 then p = pilihLokasi(150.0, 900.0, x, y)
  else p = pilihLokasi(200.0, 1800.0, x, y) end
  local m = { jenis = jenis, tahap = 1, x = p[1] + 0.0, y = p[2] + 0.0, z = p[3] + 0.0 }
  misi = m
  if jenis == 4 then
    m.teks = "Misi: jemput penumpang (ikuti rute)"
    pasangBlipMisi(m, "Penumpang")
    lapor("ada penumpang menunggu\nikuti rute di peta")
  elseif jenis == 5 then
    m.teks = "Misi: datangi pelanggan"
    pasangBlipMisi(m, "Pelanggan")
    lapor("ada pelanggan menunggu\nikuti rute di peta")
  else
    m.teks = "Misi: datangi kendaraan rusak"
    pasangBlipMisi(m, "Kendaraan rusak")
    lapor("ada kendaraan mogok\nperbaiki di tempat, atau derek ke markas")
  end
end

-- pelanggan pedagang di dekat kita (untuk aksi lapangan)
function MI.dekatPelanggan()
  local m = misi
  if not (m and m.jenis == 5 and m.tahap == 1 and ada(m.npc)) then return nil end
  local x, y, z = N.GET_ENTITY_COORDS(me(), true)
  local nx, ny, nz = N.GET_ENTITY_COORDS(m.npc, true)
  if jarak(x, y, z, nx, ny, nz) <= 3.5 then return m.npc end
end

function MI.layani()
  local m = misi
  if not (m and m.jenis == 5 and ada(m.npc)) then return end
  if not progres("Melayani pelanggan...", 5000, "mp_common", "givetake1_a") then return end
  if misi == m then misiSelesai(acak(UPAH_PELANGGAN), "pelanggan puas") end
end

-- mechanic: kendaraan misi selesai diperbaiki di tempat
function MI.derekSelesaiDiTempat(v)
  if misi and misi.jenis == 2 and v == misi.veh then
    misiSelesai(acak(UPAH_DEREK), "kendaraan mogok diperbaiki")
    return true
  end
  return false
end

local function tickTaxi(m, now, px, py, pz)
  local ped = me()
  local veh = ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) and N.GET_VEHICLE_PED_IS_IN(ped, false) or nil
  if m.tahap == 1 then
    if not ada(m.npc) then
      if jarak(px, py, 0.0, m.x, m.y, 0.0) < MUNCUL_JARAK then
        m.npc = buatNpc(m.x, m.y, tanahZ(m.x, m.y, m.z))
        if not m.npc then MI.batal("penumpang tidak muncul, misi dibatalkan") end
      end
      return
    end
    if ya(N.IS_PED_DEAD_OR_DYING(m.npc, true)) then MI.batal("penumpang tidak selamat, misi dibatalkan"); return end
    if veh and N.GET_PED_IN_VEHICLE_SEAT(veh, -1) == ped then
      local nx, ny, nz = N.GET_ENTITY_COORDS(m.npc, true)
      if jarak(px, py, pz, nx, ny, nz) < 12.0 and N.GET_ENTITY_SPEED(veh) < 6.0 then
        local k = kursiKosong(veh)
        if k then
          m.veh, m.kursi, m.tahap, m.naikAt = veh, k, 2, now
          m.teks = "Misi: penumpang sedang naik..."
          N.CLEAR_PED_TASKS(m.npc)
          N.TASK_ENTER_VEHICLE(m.npc, veh, 10000, k, 1.0, 1, 0)
        end
      end
    end
  elseif m.tahap == 2 then
    if not ada(m.npc) or not ada(m.veh) then MI.batal("misi dibatalkan"); return end
    local didalam = ya(N.IS_PED_IN_VEHICLE(m.npc, m.veh, false))
    if not didalam and now - m.naikAt > 12000 then
      N.SET_PED_INTO_VEHICLE(m.npc, m.veh, m.kursi)
      didalam = true
    end
    if didalam then
      local t = pilihLokasi(MISI_MIN_JARAK, 2500.0, m.x, m.y)
      m.tx, m.ty, m.tz = t[1] + 0.0, t[2] + 0.0, t[3] + 0.0
      hapusBlip(m.blip)
      m.x, m.y, m.z = m.tx, m.ty, m.tz
      pasangBlipMisi(m, "Tujuan penumpang")
      m.tahap, m.teks, m.hilang = 3, "Misi: antar penumpang ke tujuan", 0
      lapor("penumpang naik\nantar ke tujuan di peta")
    end
  elseif m.tahap == 3 then
    if not ada(m.npc) or not ada(m.veh) or ya(N.IS_PED_DEAD_OR_DYING(m.npc, true)) then
      MI.batal("penumpang hilang, misi dibatalkan"); return
    end
    if not ya(N.IS_PED_IN_VEHICLE(m.npc, m.veh, false)) then
      m.hilang = m.hilang + 1
      if m.hilang > 8 then MI.batal("penumpang turun, misi dibatalkan") end
      return
    end
    m.hilang = 0
    local vx, vy = N.GET_ENTITY_COORDS(m.veh, true)
    if jarak(vx, vy, 0.0, m.tx, m.ty, 0.0) < 14.0 and N.GET_ENTITY_SPEED(m.veh) < 6.0 then
      misiSelesai(acak(UPAH_TAXI), "penumpang sampai")
    end
  end
end

local function tickPelanggan(m, now, px, py, pz)
  if not ada(m.npc) then
    if jarak(px, py, 0.0, m.x, m.y, 0.0) < MUNCUL_JARAK then
      m.npc = buatNpc(m.x, m.y, tanahZ(m.x, m.y, m.z))
      if not m.npc then MI.batal("pelanggan tidak muncul, misi dibatalkan") end
    end
    return
  end
  if ya(N.IS_PED_DEAD_OR_DYING(m.npc, true)) then MI.batal("pelanggan tidak selamat, misi dibatalkan"); return end
  m.teks = MI.dekatPelanggan() and "Misi: layani pelanggan (SEGITIGA)" or "Misi: datangi pelanggan"
end

local function tickDerek(m, now, px, py, pz)
  if not ada(m.veh) then
    if m.veh then MI.batal("kendaraan mogok hilang, misi dibatalkan"); return end
    if jarak(px, py, 0.0, m.x, m.y, 0.0) < MUNCUL_JARAK + 20.0 then
      local model = muatModel(MODEL_RUSAK[math.random(#MODEL_RUSAK)])
      if not model then MI.batal("kendaraan mogok tidak muncul, misi dibatalkan"); return end
      local v = N.CREATE_VEHICLE(model, m.x, m.y, tanahZ(m.x, m.y, m.z) + 0.5, math.random(0, 359) + 0.0, false, false, false)
      N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
      if not ada(v) then MI.batal("kendaraan mogok tidak muncul, misi dibatalkan"); return end
      N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
      N.SET_VEHICLE_ON_GROUND_PROPERLY(v, 5.0)
      N.SET_VEHICLE_ENGINE_HEALTH(v, 150.0)
      N.SET_VEHICLE_BODY_HEALTH(v, 300.0)
      N.SET_VEHICLE_TYRE_BURST(v, 0, true, 1000.0)
      N.SET_VEHICLE_ENGINE_ON(v, false, true, true)
      m.veh = v
      m.teks = "Misi: perbaiki kendaraan, atau derek ke markas"
    end
    return
  end
  if ya(N.IS_ENTITY_DEAD(m.veh)) then MI.batal("kendaraan hancur, misi dibatalkan"); return end
  local j = JOBS[2]
  if m.veh == muatan then
    local vx, vy = N.GET_ENTITY_COORDS(m.veh, true)
    if jarak(vx, vy, 0.0, j.base.x, j.base.y, 0.0) < 25.0 then
      misiSelesai(math.floor(acak(UPAH_DEREK) * 1.5), "kendaraan diderek ke markas")
    end
  end
end

function MI.tick(now)
  local ped = me()
  local px, py, pz = N.GET_ENTITY_COORDS(ped, true)
  local m = misi
  if not m then
    if not misiOn or now < misiTunggu or sibuk or menu or sekarat() then return end
    if bekerja(4) then
      if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) and not meter and not penumpang then
        local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
        if samaModel(N.GET_ENTITY_MODEL(v), native.joaat("taxi")) and N.GET_PED_IN_VEHICLE_SEAT(v, -1) == ped then misiMulai(4) end
      end
    elseif bekerja(5) then misiMulai(5)
    elseif bekerja(2) then misiMulai(2) end
    return
  end
  if not bekerja(m.jenis) then MI.batal("misi dibatalkan"); return end
  if m.jenis == 4 then tickTaxi(m, now, px, py, pz)
  elseif m.jenis == 5 then tickPelanggan(m, now, px, py, pz)
  else tickDerek(m, now, px, py, pz) end
end

---------------------------------------------------------------- aksi lapangan
local function aksiMedis()
  local ok = progres("Menolong pasien...", 6000, "mini@cpr@char_a@cpr_str", "cpr_pumpchest")
  if ok and dekatTeman(4.0) and sekaratTeman then
    kabarkan("revive")
    JOB.tambahUang(UPAH_REVIVE)
    lapor("pasien ditolong\n+" .. rupiah(UPAH_REVIVE))
  end
end

local function aksiObati(level)
  if not dekatTeman(4.0) then lapor("dekati pasien dulu"); return end
  if not progres(level == 2 and "Mengobati luka berat..." or "Mengobati luka ringan...", level == 2 and 7000 or 4000,
                 "amb@medic@standing@tendtodead@idle_a", "idle_a") then return end
  if dekatTeman(5.0) then kabarkan("heal " .. level) end
end

local function kendaraanTerdekat()
  local ped = me()
  if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return nil end
  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  local v = N.GET_CLOSEST_VEHICLE(x, y, z, 5.0, 0, 70)
  if ada(v) and v ~= kendaraanKerja then return v end
end

local function milikTeman(v)
  local r = ROLEPLAY.teman()
  if not r then return false end
  local vx, vy, vz = N.GET_ENTITY_COORDS(v, true)
  return r.veh > 0 and jarak(vx, vy, vz, r.x, r.y, r.z) < 6.0
end

local function aksiServis(v)
  local punyaTeman = milikTeman(v)
  if not progres("Memperbaiki kendaraan...", 6000, "mini@repair", "fixing_a_ped") then return end
  if punyaTeman then
    kabarkan("perbaiki")
    return
  end
  local sekarang = GetGameTimer()
  local rusak = (N.GET_VEHICLE_BODY_HEALTH(v) or 1000.0) < 950.0 or (N.GET_VEHICLE_ENGINE_HEALTH(v) or 1000.0) < 950.0
  N.SET_VEHICLE_FIXED(v)
  N.SET_VEHICLE_DEFORMATION_FIXED(v)
  N.SET_VEHICLE_DIRT_LEVEL(v, 0.0)
  if MI.derekSelesaiDiTempat(v) then return end
  if rusak and sekarang - (servisTerakhir[v] or -JEDA_SERVIS_MS) >= JEDA_SERVIS_MS then
    servisTerakhir[v] = sekarang
    JOB.tambahUang(UPAH_SERVIS)
    lapor("servis selesai\n+" .. rupiah(UPAH_SERVIS))
  else
    lapor("kendaraan sudah diperbaiki")
  end
end

local function aksiBersih(v)
  if not progres("Membersihkan kendaraan...", 4000, "timetable@floyd@clean_kitchen@base", "base") then return end
  N.SET_VEHICLE_DIRT_LEVEL(v, 0.0)
  lapor("kendaraan bersih")
end

local function aksiBukaKunci(v)
  if not progres("Membuka kunci kendaraan...", 6000, "mini@repair", "fixing_a_ped") then return end
  N.SET_VEHICLE_DOORS_LOCKED(v, 1)
  lapor("kendaraan terbuka")
end

local function aksiSita(v)
  if milikTeman(v) then lapor("kendaraan milik pemain lain tidak bisa disita"); return end
  if not progres("Menyita kendaraan...", 8000, "mini@repair", "fixing_a_ped") then return end
  if v == muatan then muatan = nil end
  hapusEntitas(v, "DELETE_VEHICLE")
  lapor("kendaraan disita")
end

local function aksiFlatbed()
  local ped = me()
  if not ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return end
  local fb = N.GET_VEHICLE_PED_IS_IN(ped, false)
  if not samaModel(N.GET_ENTITY_MODEL(fb), native.joaat("flatbed")) then lapor("hanya untuk truk flatbed"); return end
  if ada(muatan) then
    N.DETACH_ENTITY(muatan, true, true)
    local x, y, z = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(fb, -0.5, -12.0, 0.0)
    N.SET_ENTITY_COORDS_NO_OFFSET(muatan, x, y, z, false, false, false)
    N.SET_VEHICLE_ON_GROUND_PROPERLY(muatan, 5.0)
    muatan = nil
    lapor("kendaraan diturunkan")
  else
    local x, y, z = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(fb, 0.0, -7.0, 0.0)
    local v = N.GET_CLOSEST_VEHICLE(x, y, z, 6.0, 0, 70)
    if not ada(v) or v == fb then lapor("tidak ada kendaraan di belakang flatbed"); return end
    N.ATTACH_ENTITY_TO_ENTITY(v, fb, 20, -0.5, -5.0, 1.0, 0.0, 0.0, 0.0, false, false, false, false, 20, true)
    muatan = v
    lapor("kendaraan dinaikkan ke flatbed")
  end
end

local function dalamFlatbed()
  local ped = me()
  if not ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return false end
  local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
  return samaModel(N.GET_ENTITY_MODEL(v), native.joaat("flatbed")) and N.GET_PED_IN_VEHICLE_SEAT(v, -1) == ped
end

---------------------------------------------------------------- menu job
local menuJobCenter, menuMarkas, menuUmum, menuPolisi, menuWarga, menuKendaraanPolisi, menuObjek
local menuMedis, menuMekanik, menuTagih, menuJual, menuArmada, menuArsenal

function menuJobCenter()
  local item = {}
  for _, j in ipairs(JOBS) do
    local tanda = state.job == j.id and "  (job-mu)" or ""
    item[#item + 1] = { j.nama .. "  gaji " .. rupiah(j.gaji) .. tanda, function()
      lapor(j.nama .. " itu whitelist.\nminta admin menetapkannya,\natau direkrut anggota " .. j.nama)
    end }
  end
  if state.job > 0 then item[#item + 1] = { "Berhenti kerja", function() ambilJob(0) end } end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("JOB CENTER (WHITELIST)", item)
end

function menuArmada(j)
  local item = {}
  for _, k in ipairs(j.armada) do
    item[#item + 1] = { k[2], function()
      if not state.duty then lapor("nyalakan duty dulu"); return end
      ambilKendaraan(j, k)
    end }
  end
  item[#item + 1] = { "Kembali", function() menuMarkas() end }
  bukaMenu(j.kendaraan and j.kendaraan:upper() or "PILIH KENDARAAN", item)
end

function menuArsenal()
  local item = {}
  item[#item + 1] = { "Paket standar (stun, tongkat, pistol)", function()
    if not state.duty then lapor("nyalakan duty dulu"); return end
    for _, w in ipairs(PAKET_STANDAR) do
      for _, a in ipairs(ARSENAL) do if a[1] == w then beriSenjata(a[1], a[3]) end end
    end
    lapor("paket standar polisi diambil")
  end }
  for _, a in ipairs(ARSENAL) do
    item[#item + 1] = { a[2], function()
      if not state.duty then lapor("nyalakan duty dulu"); return end
      beriSenjata(a[1], a[3], a[2] .. " diambil")
    end }
  end
  item[#item + 1] = { "Kembalikan semua senjata", function()
    for _, a in ipairs(ARSENAL) do N.REMOVE_WEAPON_FROM_PED(me(), native.joaat(a[1])) end
    lapor("senjata dikembalikan")
  end }
  item[#item + 1] = { "Kembali", function() menuMarkas() end }
  bukaMenu("ARMORY POLISI", item)
end

function menuMarkas()
  local j = jobAktif()
  if not j then return end
  local item = {}
  item[#item + 1] = { state.duty and "Duty: ON  (matikan)" or "Duty: OFF  (nyalakan)", function()
    if state.duty then dutyOff(); MI.batal("duty selesai"); lapor("duty selesai")
    else state.duty = true; misiTunggu = GetGameTimer() + MISI_JEDA_MS; lapor("duty mulai\ngaji tiap 10 menit") end
  end }
  if j.armada then
    item[#item + 1] = { "Ambil kendaraan", function()
      if not state.duty then lapor("nyalakan duty dulu"); return end
      if #j.armada == 1 then ambilKendaraan(j, j.armada[1]) else menuArmada(j) end
    end }
    item[#item + 1] = { "Simpan kendaraan", function()
      if ada(kendaraanKerja) then hapusKendaraan(); lapor("kendaraan disimpan") else lapor("tidak ada kendaraan kerja") end
    end }
  end
  if j.id == 1 then
    item[#item + 1] = { "Armory", function() menuArsenal() end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("MARKAS " .. j.nama:upper(), item)
end

function menuTagih()
  local item = {}
  for _, n in ipairs(TAGIHAN) do
    item[#item + 1] = { "Tagih " .. rupiah(n), function()
      if kePemainDekat("tagih " .. n, 6.0) then lapor("tagihan dikirim") end
    end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("KIRIM TAGIHAN", item)
end

function menuObjek(daftar)
  local item = {}
  for _, kode in ipairs(daftar) do
    local d = OBJEK_DEF[kode]
    item[#item + 1] = { "Taruh " .. d[2]:lower(), function()
      local ped = me()
      local x, y, z = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(ped, 0.0, 2.0, 0.0)
      local h = N.GET_ENTITY_HEADING(ped)
      z = z - 0.9
      taruhObjek(kode, x, y, z, h)
      kabarkan(string.format("objek %s %d %d %d %d", kode, bulat(x), bulat(y), bulat(z), math.floor(h + 0.5)))
    end }
  end
  item[#item + 1] = { "Hapus objek terdekat", function()
    local x, y, z = N.GET_ENTITY_COORDS(me(), true)
    local i = objekTerdekat(x, y, z, 5.0)
    if not i then lapor("tidak ada objek di dekatmu"); return end
    local o = objek[i]
    kabarkan(string.format("objek_hapus %d %d %d", bulat(o.x), bulat(o.y), bulat(o.z)))
    hapusObjek(i)
  end }
  item[#item + 1] = { "Hapus semua objek", function()
    local n = #objek
    local salin = {}
    for i, o in ipairs(objek) do salin[i] = { o.x, o.y, o.z } end
    for _, c in ipairs(salin) do kabarkan(string.format("objek_hapus %d %d %d", bulat(c[1]), bulat(c[2]), bulat(c[3]))) end
    hapusSemuaObjek()
    lapor(n .. " objek dihapus")
  end }
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("OBJEK JALAN", item)
end

function menuWarga()
  local item = {}
  item[#item + 1] = { "Cek kartu ID", function() kePemainDekat("cekid", 6.0) end }
  item[#item + 1] = { "Borgol", function() if kePemainDekat("borgol 1", 6.0) then lapor("borgol dipasang") end end }
  item[#item + 1] = { "Lepas borgol", function() kePemainDekat("borgol 0", 6.0) end }
  item[#item + 1] = { "Seret", function() kePemainDekat("seret 1", 6.0) end }
  item[#item + 1] = { "Berhenti seret", function() kabarkan("seret 0") end }
  item[#item + 1] = { "Masukkan ke mobil", function() kePemainDekat("masuk_mobil", 8.0) end }
  item[#item + 1] = { "Keluarkan dari mobil", function() kePemainDekat("keluar_mobil", 8.0) end }
  for _, d in ipairs(DENDA) do
    item[#item + 1] = { "Denda " .. rupiah(d[2]) .. " (" .. d[1]:lower() .. ")", function()
      if kePemainDekat("denda " .. d[2], 10.0) then lapor("denda dikirim") end
    end }
  end
  item[#item + 1] = { "Kembali", function() menuPolisi() end }
  bukaMenu("INTERAKSI WARGA", item)
end

function menuKendaraanPolisi()
  local v = kendaraanTerdekat()
  local item = {}
  item[#item + 1] = { "Buka kunci kendaraan", function()
    local t = kendaraanTerdekat()
    if t then aksiBukaKunci(t) else lapor("dekati kendaraan dulu") end
  end }
  item[#item + 1] = { "Sita kendaraan", function()
    local t = kendaraanTerdekat()
    if t then aksiSita(t) else lapor("dekati kendaraan dulu") end
  end }
  item[#item + 1] = { "Kembali", function() menuPolisi() end }
  bukaMenu(v and "INTERAKSI KENDARAAN" or "KENDARAAN (DEKATI MOBIL)", item)
end

function menuPolisi()
  local item = {}
  item[#item + 1] = { "Interaksi warga", function() menuWarga() end }
  item[#item + 1] = { "Interaksi kendaraan", function() menuKendaraanPolisi() end }
  item[#item + 1] = { "Taruh objek (kerucut, paku ban)", function() menuObjek({ "kerucut", "barikade", "paku" }) end }
  item[#item + 1] = { "Kirim tagihan", function() menuTagih() end }
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("POLISI", item)
end

function menuMedis()
  local item = {}
  if sekaratTeman then item[#item + 1] = { "Tolong pasien (revive)", function() aksiMedis() end } end
  item[#item + 1] = { "Obati luka ringan", function() aksiObati(1) end }
  item[#item + 1] = { "Obati luka berat", function() aksiObati(2) end }
  item[#item + 1] = { "Masukkan ke ambulans", function() kePemainDekat("masuk_mobil", 8.0) end }
  item[#item + 1] = { "Keluarkan dari ambulans", function() kePemainDekat("keluar_mobil", 8.0) end }
  item[#item + 1] = { "Kirim tagihan", function() menuTagih() end }
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("MEDIS", item)
end

function menuMekanik(v)
  local item = {}
  if v and ada(v) then
    item[#item + 1] = { "Perbaiki kendaraan", function() aksiServis(v) end }
    item[#item + 1] = { "Bersihkan kendaraan", function() aksiBersih(v) end }
    item[#item + 1] = { "Buka kunci kendaraan", function() aksiBukaKunci(v) end }
    item[#item + 1] = { "Sita kendaraan", function() aksiSita(v) end }
  end
  item[#item + 1] = { "Taruh objek (kerucut, barikade)", function() menuObjek({ "kerucut", "barikade" }) end }
  item[#item + 1] = { "Kirim tagihan", function() menuTagih() end }
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("MEKANIK", item)
end

function menuJual()
  local item = {}
  for _, b in ipairs(BARANG) do
    item[#item + 1] = { b.nama .. "  " .. rupiah(b.harga), function()
      kabarkan("jual " .. b.kode)
      lapor("menawarkan " .. b.nama)
    end }
  end
  item[#item + 1] = { "Kirim tagihan", function() menuTagih() end }
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("JUAL KE TEMAN", item)
end

function menuUmum()
  local j = jobAktif()
  local item = {}
  item[#item + 1] = { "Job: " .. (j and j.nama or "pengangguran") .. (state.duty and " (duty)" or ""), function()
    lapor("job: " .. (j and j.nama or "pengangguran") .. "\nuang: " .. rupiah(state.uang))
  end }
  if j then
    if bekerja(1) then item[#item + 1] = { "Menu polisi", function() menuPolisi() end } end
    if bekerja(2) then item[#item + 1] = { "Menu mekanik", function() menuMekanik(kendaraanTerdekat()) end } end
    if bekerja(3) then item[#item + 1] = { "Menu medis", function() menuMedis() end } end
    if state.duty and (j.id == 2 or j.id == 4 or j.id == 5) then
      item[#item + 1] = { "Misi NPC otomatis: " .. (misiOn and "ON (matikan)" or "OFF (nyalakan)"), function()
        misiOn = not misiOn
        if not misiOn then MI.batal("misi NPC dimatikan") else lapor("misi NPC dinyalakan") end
      end }
      if misi then item[#item + 1] = { "Batalkan misi sekarang", function() MI.batal("misi dibatalkan") end } end
    end
    item[#item + 1] = { "Rekrut teman jadi " .. j.nama, function()
      local r = ROLEPLAY.teman()
      if not r then lapor("teman belum ada"); return end
      local x, y, z = N.GET_ENTITY_COORDS(me(), true)
      if jarak(x, y, z, r.x, r.y, r.z) > 6.0 then lapor("dekati temanmu dulu"); return end
      ROLEPLAY.kirimJob("rekrut " .. j.id)
      lapor("tawaran rekrut dikirim")
    end }
    item[#item + 1] = { "Kirim tagihan ke teman", function() menuTagih() end }
    item[#item + 1] = { "Berhenti kerja", function() ambilJob(0) end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("MENU JOB", item)
end

---------------------------------------------------------------- tawaran (sisi penerima)
local function jawabTawaran(terima)
  local tw = tawaran
  tawaran = nil
  if tw.jenis == "rekrut" then
    if terima then ambilJob(tw.job.id); kabarkan("rekrut_ok") else kabarkan("rekrut_tolak 0") end
    return
  end
  if tw.jenis == "tagihan" then
    if not terima then kabarkan("tagih_tolak 0"); return end
    local k = JOB.kurangUang(tw.jumlah)
    if k < tw.jumlah then lapor("uang tidak cukup, hanya terbayar " .. rupiah(k)) else lapor("kamu membayar tagihan " .. rupiah(k)) end
    kabarkan("tagih_ok " .. k)
    return
  end
  local b = tw.barang
  if not terima then kabarkan("tolak " .. b.kode); return end
  if state.uang < b.harga then
    lapor("uang tidak cukup")
    kabarkan("tolak " .. b.kode)
    return
  end
  JOB.kurangUang(b.harga)
  if STATUS then
    if b.lapar > 0 then STATUS.tambah("lapar", b.lapar) end
    if b.haus > 0 then STATUS.tambah("haus", b.haus) end
  end
  lapor("kamu membeli " .. b.nama .. "\n-" .. rupiah(b.harga))
  kabarkan("terima " .. b.kode)
end

---------------------------------------------------------------- loop utama (tiap frame)
local function titikDekat()
  local x, y, z = N.GET_ENTITY_COORDS(me(), true)
  local daftar = { { JOBCENTER, "Job Center", menuJobCenter, 80, 160, 255 } }
  local j = jobAktif()
  if j then
    daftar[2] = { j.base, "Markas " .. j.nama, menuMarkas, 255, 200, 60 }
    if j.heli then
      daftar[3] = { j.heli.ambil, "Helipad", function()
        if not state.duty then lapor("nyalakan duty dulu"); return end
        ambilKendaraan(j, { j.heli.model, j.heli.nama }, j.heli.spawn)
      end, 120, 255, 160 }
    end
  end
  local dekat
  for _, d in ipairs(daftar) do
    local p = d[1]
    local jr = jarak(x, y, 0.0, p.x, p.y, 0.0)
    if jr < 30.0 then
      N.DRAW_MARKER(1, p.x, p.y, p.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.6, 1.6, 0.8, d[4], d[5], d[6], 110,
        false, false, 2, false, nil, nil, false)
    end
    if jr < RADIUS and math.abs(z - p.z) < 3.0 then dekat = d end
  end
  return dekat
end

local function gambarHud()
  local j = jobAktif()
  local label = (j and j.nama or "Pengangguran") .. (state.duty and " [duty]" or "")
  teks(label, POS_HUD_X, POS_HUD_Y, 0.4, state.duty and 120 or 230, state.duty and 255 or 230, state.duty and 120 or 230)
  teks(rupiah(state.uang), POS_HUD_X, POS_HUD_Y + 0.03, 0.4, 120, 220, 120)
  if meter then teks("Argo " .. rupiah(meter.tarif), 0.5, 0.05, 0.55, 255, 220, 80) end
  if borgol then teks("Kamu diborgol", 0.5, 0.05, 0.55, 255, 90, 90) end
  if misi and misi.teks then teks(misi.teks, 0.5, 0.11, 0.36, 255, 255, 140) end
end

local function tindakanLapangan()
  -- return label prompt, fungsi yang dijalankan saat SEGITIGA; nil kalau tidak ada aksi
  if bekerja(3) and dekatTeman(3.0) then
    if sekaratTeman then return "[Segitiga] Tolong pasien", aksiMedis end
    return "[Segitiga] Menu medis", menuMedis
  end
  if bekerja(1) then
    if dekatTeman(3.0) or kendaraanTerdekat() then return "[Segitiga] Menu polisi", menuPolisi end
  end
  if bekerja(5) then
    if MI.dekatPelanggan() then return "[Segitiga] Layani pelanggan", MI.layani end
    if dekatTeman(3.0) then return "[Segitiga] Jual ke teman", menuJual end
  end
  if bekerja(2) then
    if dalamFlatbed() then return "[Segitiga] Flatbed: " .. (ada(muatan) and "turunkan" or "naikkan"), aksiFlatbed end
    local v = kendaraanTerdekat()
    if v then return "[Segitiga] Menu mekanik", function() menuMekanik(v) end end
  end
end

CreateThread(function()
  local dulu = false
  while true do
    if aktif() then
      if not dulu then
        dulu = true
        local awal = ROLEPLAY.jobAwal()
        state.job = awal and awal.job or 0
        if not JOBS[state.job] then state.job = 0 end
        state.uang = awal and awal.uang or START_UANG
        state.duty = false
        simpan()
        pasangBlip()
        log("job: dimuat job=" .. state.job .. " uang=" .. state.uang)
      end
      gambarHud()
      if sekarat() then
        menu = nil
      elseif menu then
        jalankanMenu()
      elseif tawaran then
        N.DISABLE_CONTROL_ACTION(0, 22, true)
        local judul, tombol
        if tawaran.jenis == "rekrut" then
          judul = "Direkrut jadi " .. tawaran.job.nama .. (state.job > 0 and " (ganti job)" or "")
          tombol = "X terima     O tolak"
        elseif tawaran.jenis == "tagihan" then
          judul = "Tagihan " .. rupiah(tawaran.jumlah)
          tombol = "X bayar     O tolak"
        else
          judul = "Pedagang: " .. tawaran.barang.nama .. " " .. rupiah(tawaran.barang.harga)
          tombol = "X beli     O tolak"
        end
        N.DRAW_RECT(0.5, 0.86, 0.4, 0.09, 0, 0, 0, 200)
        teks(judul, 0.5, 0.825, 0.45, 255)
        teks(tombol, 0.5, 0.86, 0.4, 220)
        if tekan(201) then jawabTawaran(true)
        elseif tekan(202) then jawabTawaran(false)
        elseif GetGameTimer() - tawaran.at > TAWARAN_MS then jawabTawaran(false) end
      elseif not sibuk then
        if tahan(205) and tekan(TOMBOL) then
          menuUmum()
        else
          local titik = titikDekat()
          if titik then
            N.DISABLE_CONTROL_ACTION(0, 23, true)
            teks("[Segitiga] " .. titik[2], 0.5, 0.9, 0.42, 255)
            if tekan(TOMBOL) then titik[3]() end
          else
            local label, fn = tindakanLapangan()
            if label then
              N.DISABLE_CONTROL_ACTION(0, 23, true)
              teks(label, 0.5, 0.9, 0.42, 255)
              if tekan(TOMBOL) then CreateThread(fn) end
            end
          end
        end
      end

      if borgol then
        N.DISABLE_ALL_CONTROL_ACTIONS(0)
        for _, c in ipairs({ 1, 2, 30, 31 }) do N.ENABLE_CONTROL_ACTION(0, c, true) end   -- boleh jalan dan melihat
        if GetGameTimer() > borgolSampai then lepasBorgol() end
      end
    elseif dulu then
      dulu = false
      menu, tawaran, meter, penumpang = nil, nil, nil, false
      state.duty = false
      lepasBorgol()
      MI.batal(nil)
      if ada(muatan) then N.DETACH_ENTITY(muatan, true, true) end
      muatan = nil
      hapusKendaraan()
      hapusSemuaObjek()
      pasangBlip()
      hapusBlip(blipPasien); blipPasien = nil
    end
    Wait(0)
  end
end)

---------------------------------------------------------------- pencatat waktu (gaji, argo, penumpang, misi, seret, paku ban, animasi borgol)
CreateThread(function()
  local gajiTerakhir = GetGameTimer()
  local cekPenumpang = 0
  local misiCek, seretAt = 0, 0
  while true do
    if aktif() then
      local now = GetGameTimer()

      if state.duty and state.job > 0 then
        if now - gajiTerakhir >= GAJI_MS then
          gajiTerakhir = now
          local j = jobAktif()
          JOB.tambahUang(j.gaji)
          lapor("gaji " .. j.nama .. "\n+" .. rupiah(j.gaji))
        end
      else
        gajiTerakhir = now
      end

      if meter then                                       -- argo taxi: tambah sesuai jarak tempuh
        local x, y, z = N.GET_ENTITY_COORDS(me(), true)
        meter.tarif = meter.tarif + jarak(x, y, z, meter.x, meter.y, meter.z) * TARIF_METER
        meter.x, meter.y, meter.z = x, y, z
        if not ya(N.IS_PED_IN_ANY_VEHICLE(me(), false)) then meter = nil end   -- sopir keluar: argo batal
      end

      if now - cekPenumpang >= 500 then                   -- kita naik taxi milik teman?
        cekPenumpang = now
        local ped = me()
        local naik = false
        if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then
          local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
          naik = samaModel(N.GET_ENTITY_MODEL(v), native.joaat("taxi")) and N.GET_PED_IN_VEHICLE_SEAT(v, -1) ~= ped
                 and ROLEPLAY.teman() ~= nil
        end
        if naik and not penumpang then penumpang = true; kabarkan("tx_naik")
        elseif not naik and penumpang then penumpang = false; kabarkan("tx_turun") end
      end

      if now - misiCek >= 500 then                        -- misi NPC; galat di sini tidak boleh mematikan pencatat waktu
        misiCek = now
        local ok, err = pcall(MI.tick, now)
        if not ok then
          log("job: galat misi: " .. tostring(err))
          misi = nil
          misiTunggu = now + 30000
        end
      end

      for i = #buang, 1, -1 do                            -- entitas yang sudah waktunya dihapus
        local b = buang[i]
        if now >= b.at then hapusEntitas(b.e, b.fn); table.remove(buang, i) end
      end

      if borgol and diseret and now - seretAt >= 1000 then   -- polisi menyeret kita: ikut berjalan ke arahnya
        seretAt = now
        local r = ROLEPLAY.teman()
        if not r or r.veh > 0 then diseret = false
        else
          local x, y, z = N.GET_ENTITY_COORDS(me(), true)
          if jarak(x, y, z, r.x, r.y, r.z) > 2.5 then
            N.TASK_GO_TO_COORD_ANY_MEANS(me(), r.x, r.y, r.z, 2.0, 0, false, 0, 0.0)
          end
        end
      end

      if #objek > 0 and now - pakuCek >= 200 then         -- paku ban memecahkan ban kendaraan yang melindasnya
        pakuCek = now
        local ped = me()
        if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then
          local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
          local vx, vy, vz = N.GET_ENTITY_COORDS(v, true)
          for _, o in ipairs(objek) do
            if o.kode == "paku" and jarak(vx, vy, vz, o.x, o.y, o.z) < 3.0 then
              for ban = 0, 5 do N.SET_VEHICLE_TYRE_BURST(v, ban, true, 1000.0) end
              pakuCek = now + 4000
              break
            end
          end
        end
      end

      if borgol and not ya(N.IS_ENTITY_PLAYING_ANIM(me(), "mp_arresting", "idle", 3)) then
        N.REQUEST_ANIM_DICT("mp_arresting")
        if ya(N.HAS_ANIM_DICT_LOADED("mp_arresting")) then
          N.TASK_PLAY_ANIM(me(), "mp_arresting", "idle", 8.0, -8.0, -1, 49, 0.0, false, false, false)
        end
      end
    end
    Wait(250)
  end
end)
