-- job.lua: sistem job untuk mode Roleplay. Jadwal, uang, dan lima job:
--   1 Polisi   2 Mechanic   3 Medis   4 Taxi   5 Pedagang
--
-- Cara pakai di game (tombol PS4):
--   * Semua job WHITELIST: didapat dari admin (menu jisung_admin > Player List > Atur job) atau direkrut oleh
--     pemain yang sudah ada di job itu (L1 + SEGITIGA dekat teman > "Rekrut teman"). Job Center hanya untuk berhenti kerja.
--   * Markas job (ikon di peta): berdiri di lingkaran, tekan SEGITIGA: duty ON/OFF, ambil kendaraan/perlengkapan.
--   * L1 + SEGITIGA di mana saja: menu job (info, berhenti kerja).
--   * Di lapangan, SEGITIGA dekat teman / kendaraan = aksi job (menolong, borgol, jual, servis).
--   * Menu: atas/bawah pilih, X ok, O kembali.
--
-- Uang dan job tersimpan di database PC (players.json) bersama karakter lewat roleplay.lua.
-- Pesan antar pemain lewat relay (paket "J"). Semua angka dan lokasi ada di bagian pengaturan di bawah.

local N = Native

---------------------------------------------------------------- pengaturan
local START_UANG     = 500        -- uang pemain baru
local GAJI_MS        = 600000     -- gaji dibayar tiap ini selama duty (10 menit)
local TOMBOL         = 204        -- SEGITIGA
local RADIUS         = 1.8        -- jarak berdiri di lingkaran
local TARIF_DASAR    = 50         -- taxi: argo awal
local TARIF_METER    = 0.08       -- taxi: tambahan per meter ($8 per 100 m)
local UPAH_REVIVE    = 300        -- medis: upah menolong pasien sekarat
local UPAH_SERVIS    = 150        -- mechanic: upah memperbaiki kendaraan rusak
local JEDA_SERVIS_MS = 120000     -- kendaraan yang sama baru bisa dibayar lagi setelah ini
local BORGOL_MAKS_MS = 600000     -- borgol lepas sendiri setelah ini
local TAWARAN_MS     = 25000      -- tawaran pedagang hangus setelah ini
local POS_HUD_X, POS_HUD_Y = 0.90, 0.075    -- tulisan job dan uang di layar

local JOBCENTER = { x = -265.0, y = -963.6, z = 31.2, sprite = 351 }

-- id = urutan. base = lingkaran markas. model = kendaraan job.
local JOBS = {
  { id = 1, nama = "Polisi",   gaji = 400, sprite = 60,  warna = 3,  base = { x = 454.6,  y = -1017.4, z = 28.4 }, model = "police",    kendaraan = "Mobil polisi" },
  { id = 2, nama = "Mechanic", gaji = 300, sprite = 446, warna = 47, base = { x = -347.3, y = -133.4,  z = 39.0 }, model = "flatbed",   kendaraan = "Truk derek" },
  { id = 3, nama = "Medis",    gaji = 400, sprite = 61,  warna = 1,  base = { x = 307.7,  y = -1433.4, z = 28.9 }, model = "ambulance", kendaraan = "Ambulans" },
  { id = 4, nama = "Taxi",     gaji = 250, sprite = 198, warna = 5,  base = { x = 909.5,  y = -177.0,  z = 74.2 }, model = "taxi",      kendaraan = "Taxi" },
  { id = 5, nama = "Pedagang", gaji = 150, sprite = 52,  warna = 2,  base = { x = 195.2,  y = -934.0,  z = 30.7 } },
}

local SENJATA_POLISI = { "weapon_stungun", "weapon_nightstick", "weapon_combatpistol" }
local DENDA = { 200, 500, 1000 }
local BARANG = {   -- yang dijual pedagang
  { kode = "roti",   nama = "Roti",        harga = 40, lapar = 35, haus = 0 },
  { kode = "burger", nama = "Burger",      harga = 70, lapar = 60, haus = 0 },
  { kode = "air",    nama = "Air mineral", harga = 25, lapar = 0,  haus = 40 },
  { kode = "soda",   nama = "Soda",        harga = 45, lapar = 5,  haus = 30 },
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
  if ada(kendaraanKerja) then
    N.SET_ENTITY_AS_MISSION_ENTITY(kendaraanKerja, true, true)
    native.poke(buf, "i32", kendaraanKerja)
    N.DELETE_VEHICLE(buf)
  end
  kendaraanKerja = nil
end

local function ambilKendaraan(j)
  if not j.model then return end
  local model = native.joaat(j.model)
  if not ya(N.IS_MODEL_IN_CDIMAGE(model)) then lapor("kendaraan tidak tersedia"); return end
  N.REQUEST_MODEL(model)
  local t = GetGameTimer()
  while not ya(N.HAS_MODEL_LOADED(model)) and GetGameTimer() - t < 6000 do Wait(0) end
  if not ya(N.HAS_MODEL_LOADED(model)) then lapor("kendaraan gagal dimuat"); return end
  hapusKendaraan()
  local ped = me()
  local x, y, z = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(ped, 0.0, 5.0, 0.0)
  local v = N.CREATE_VEHICLE(model, x, y, z, N.GET_ENTITY_HEADING(ped), false, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if not ada(v) then lapor("kendaraan gagal dibuat"); return end
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v, 5.0)
  N.SET_PED_INTO_VEHICLE(ped, v, -1)
  kendaraanKerja = v
  lapor(j.kendaraan .. " siap")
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

---------------------------------------------------------------- duty
local function dutyOff()
  if not state.duty then return end
  state.duty = false
  if state.job == 1 then
    for _, w in ipairs(SENJATA_POLISI) do N.REMOVE_WEAPON_FROM_PED(me(), native.joaat(w)) end
  end
  hapusKendaraan()
end

local function ambilJob(id)
  dutyOff()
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

local function beriSenjataPolisi()
  for _, w in ipairs(SENJATA_POLISI) do
    N.GIVE_WEAPON_TO_PED(me(), native.joaat(w), 120, false, false)
  end
  lapor("perlengkapan polisi diambil")
end

local function menuJobCenter()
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

local function menuMarkas()
  local j = jobAktif()
  local item = {}
  item[#item + 1] = { state.duty and "Duty: ON  (matikan)" or "Duty: OFF  (nyalakan)", function()
    if state.duty then dutyOff(); lapor("duty selesai") else state.duty = true; lapor("duty mulai\ngaji tiap 10 menit") end
  end }
  if j.model then
    item[#item + 1] = { "Ambil " .. j.kendaraan:lower(), function()
      if not state.duty then lapor("nyalakan duty dulu"); return end
      ambilKendaraan(j)
    end }
  end
  if j.id == 1 then
    item[#item + 1] = { "Ambil perlengkapan", function()
      if not state.duty then lapor("nyalakan duty dulu"); return end
      beriSenjataPolisi()
    end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("MARKAS " .. j.nama:upper(), item)
end

local function menuUmum()
  local j = jobAktif()
  local item = {}
  item[#item + 1] = { "Job: " .. (j and j.nama or "pengangguran") .. (state.duty and " (duty)" or ""), function()
    lapor("job: " .. (j and j.nama or "pengangguran") .. "\nuang: " .. rupiah(state.uang))
  end }
  if j then
    item[#item + 1] = { "Rekrut teman jadi " .. j.nama, function()
      local r = ROLEPLAY.teman()
      if not r then lapor("teman belum ada"); return end
      local x, y, z = N.GET_ENTITY_COORDS(me(), true)
      if jarak(x, y, z, r.x, r.y, r.z) > 6.0 then lapor("dekati temanmu dulu"); return end
      ROLEPLAY.kirimJob("rekrut " .. j.id)
      lapor("tawaran rekrut dikirim")
    end }
    item[#item + 1] = { "Berhenti kerja", function() ambilJob(0) end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("MENU JOB", item)
end

---------------------------------------------------------------- pesan dari teman
local sekaratTeman                 -- { x, y, z } pasien yang menunggu medis
local borgol, borgolSampai = false, 0
local tawaran                      -- tawaran pedagang untuk kita: { barang, at }
local meter                        -- taxi: { tarif, x, y, z }
local penumpang = false            -- kita sedang naik taxi teman
local servisTerakhir = {}          -- handle kendaraan -> waktu terakhir dibayar

local function cariBarang(kode)
  for _, b in ipairs(BARANG) do if b.kode == kode then return b end end
end

local function lepasBorgol()
  if not borgol then return end
  borgol = false
  N.STOP_ANIM_TASK(me(), "mp_arresting", "idle", 1.0)
  N.REMOVE_ANIM_DICT("mp_arresting")
end

local function kabarkan(msg) ROLEPLAY.kirimJob(msg) end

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
  elseif cmd == "borgol" then
    if t[2] == "1" then
      borgol, borgolSampai = true, GetGameTimer() + BORGOL_MAKS_MS
      lapor("kamu diborgol")
    else
      if borgol then lapor("borgol dilepas") end
      lepasBorgol()
    end
  elseif cmd == "denda" then
    local n = angka(t[2], 5000)
    if n and n > 0 then
      local k = JOB.kurangUang(n)
      lapor("kamu didenda " .. rupiah(k))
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

---------------------------------------------------------------- aksi lapangan
local function dekatTeman(maks)
  local r = ROLEPLAY.teman()
  if not r then return nil end
  local x, y, z = N.GET_ENTITY_COORDS(me(), true)
  if jarak(x, y, z, r.x, r.y, r.z) <= maks then return r end
end

local function aksiMedis()
  sibuk = true
  local ok = progres("Menolong pasien...", 6000, "mini@cpr@char_a@cpr_str", "cpr_pumpchest")
  if ok and dekatTeman(4.0) and sekaratTeman then
    kabarkan("revive")
    JOB.tambahUang(UPAH_REVIVE)
    lapor("pasien ditolong\n+" .. rupiah(UPAH_REVIVE))
  end
end

local function menuPolisi()
  local item = {}
  item[#item + 1] = { borgol and "Borgol (sudah)" or "Borgol teman", function() kabarkan("borgol 1") end }
  item[#item + 1] = { "Lepas borgol teman", function() kabarkan("borgol 0") end }
  for _, n in ipairs(DENDA) do
    item[#item + 1] = { "Denda " .. rupiah(n), function() kabarkan("denda " .. n); lapor("denda dikirim") end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("POLISI", item)
end

local function menuJual()
  local item = {}
  for _, b in ipairs(BARANG) do
    item[#item + 1] = { b.nama .. "  " .. rupiah(b.harga), function()
      kabarkan("jual " .. b.kode)
      lapor("menawarkan " .. b.nama)
    end }
  end
  item[#item + 1] = { "Tutup", function() end }
  bukaMenu("JUAL KE TEMAN", item)
end

local function kendaraanTerdekat()
  local ped = me()
  if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return nil end
  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  local v = N.GET_CLOSEST_VEHICLE(x, y, z, 5.0, 0, 70)
  if ada(v) and v ~= kendaraanKerja then return v end
end

local function aksiServis(v)
  local r = ROLEPLAY.teman()
  local vx, vy, vz = N.GET_ENTITY_COORDS(v, true)
  local punyaTeman = r and r.veh ~= 0 and jarak(vx, vy, vz, r.x, r.y, r.z) < 6.0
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
  if rusak and sekarang - (servisTerakhir[v] or -JEDA_SERVIS_MS) >= JEDA_SERVIS_MS then
    servisTerakhir[v] = sekarang
    JOB.tambahUang(UPAH_SERVIS)
    lapor("servis selesai\n+" .. rupiah(UPAH_SERVIS))
  else
    lapor("kendaraan sudah diperbaiki")
  end
end

---------------------------------------------------------------- tawaran pedagang (sisi pembeli)
local function jawabTawaran(terima)
  local tw = tawaran
  tawaran = nil
  if tw.jenis == "rekrut" then
    if terima then ambilJob(tw.job.id); kabarkan("rekrut_ok") else kabarkan("rekrut_tolak 0") end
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
  if j then daftar[2] = { j.base, "Markas " .. j.nama, menuMarkas, 255, 200, 60 } end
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
end

local function tindakanLapangan()
  -- return label prompt, fungsi yang dijalankan saat SEGITIGA; nil kalau tidak ada aksi
  if bekerja(3) and sekaratTeman and dekatTeman(3.0) then
    return "[Segitiga] Tolong pasien", aksiMedis
  end
  if bekerja(1) and dekatTeman(3.0) then
    return "[Segitiga] Menu polisi", menuPolisi
  end
  if bekerja(5) and dekatTeman(3.0) then
    return "[Segitiga] Jual ke teman", menuJual
  end
  if bekerja(2) then
    local v = kendaraanTerdekat()
    if v then return "[Segitiga] Perbaiki kendaraan", function() aksiServis(v) end end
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
      hapusKendaraan()
      pasangBlip()
      hapusBlip(blipPasien); blipPasien = nil
    end
    Wait(0)
  end
end)

---------------------------------------------------------------- pencatat waktu (gaji, argo, penumpang, animasi borgol)
CreateThread(function()
  local gajiTerakhir = GetGameTimer()
  local cekPenumpang = 0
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
