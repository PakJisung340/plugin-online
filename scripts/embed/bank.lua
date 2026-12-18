-- bank.lua: ATM dan bank untuk mode Roleplay. Port dari resource new_banking (FiveM/ESX), disesuaikan untuk PS4/Velora:
-- tanpa NPC teller dan tanpa NUI. Lokasi ATM dan bank diambil dari resource aslinya. Pengganti ATM/toko bawaan GTA
-- (yang dimatikan di roleplay.lua).
--
-- Cara pakai: berdiri di dekat ATM (lingkaran hijau) atau loket bank (lingkaran biru, ikon Bank di peta), tekan SEGITIGA.
--   Menu: atas/bawah pilih, X ok, O kembali.
--   Saldo bank | Setor uang | Tarik uang | Transfer ke teman (pemain lain yang online)
-- Saldo bank tersimpan di database PC bersama karakter (baris "bank=" di players.json), terpisah dari uang tunai (job.lua).
--
-- Skrip lain: BANK.saldo()  BANK.tambah(n)  BANK.kurang(n)  BANK.terbuka()

local N = Native

---------------------------------------------------------------- pengaturan
local TOMBOL       = 204      -- SEGITIGA
local RADIUS_ATM   = 1.6
local RADIUS_BANK  = 2.2
local TAMPIL_JARAK = 14.0     -- lingkaran penanda digambar kalau sedekat ini
local BATAS_UANG   = 100000000
local PILIHAN      = { 100, 500, 1000, 5000, 10000, 50000 }   -- jumlah cepat di menu setor / tarik / transfer
local TUNGGU_TF_MS = 6000     -- transfer dibatalkan dan dikembalikan kalau teman tidak membalas selama ini
local DICT_ATM, ANIM_ATM = "amb@prop_human_atm@male@idle_a", "idle_b"

-- { x, y, z } ATM (dari resource new_banking)
local ATM = {
  { -386.73, 6045.95, 31.50 }, { 23.76, 6537.09, 32.93 }, { 265.40, -985.99, 29.37 },
  { -284.04, 6224.39, 31.19 }, { -425.39, 1207.80, 325.76 }, { -694.53, 5787.05, 17.96 },
  { -694.01, 5800.79, 17.96 }, { -1390.95, -590.35, 30.32 }, { -135.16, 6365.74, 31.10 },
  { -110.75, 6467.70, 31.78 }, { -97.30, 6455.42, 31.78 }, { -95.49, 6457.15, 31.78 },
  { 155.89, 6642.87, 31.78 }, { 174.67, 6637.22, 31.78 }, { 1703.14, 6426.78, 32.73 },
  { 1735.11, 6411.03, 35.16 }, { 1702.84, 4933.59, 42.05 }, { 1967.33, 3744.29, 32.27 },
  { 1822.63, 3683.03, 34.24 }, { 1174.53, 2705.28, 38.03 }, { 540.04, 2671.01, 42.18 },
  { 2564.40, 2585.10, 38.02 }, { 2558.68, 349.60, 108.05 }, { 2558.05, 389.48, 108.66 },
  { 1768.31, 3331.26, 42.68 }, { 1770.13, 3332.07, 42.68 }, { 1077.69, -775.80, 58.22 },
  { 1139.02, -469.89, 66.79 }, { 1168.97, -457.24, 66.64 }, { 1153.88, -326.54, 69.25 },
  { 381.28, 323.25, 103.27 }, { 236.46, 217.47, 106.84 }, { 265.00, 212.17, 106.78 },
  { 285.20, 143.57, 104.97 }, { 157.77, 233.54, 106.45 }, { -164.57, 233.51, 94.92 },
  { -1827.04, 785.52, 138.02 }, { -1409.39, -99.26, 52.47 }, { -1205.35, -325.58, 37.87 },
  { -1215.64, -332.23, 37.88 }, { -2072.41, -316.96, 13.35 }, { -2975.72, 379.77, 14.99 },
  { -2962.60, 482.19, 15.76 }, { -2955.70, 488.72, 15.49 }, { -3044.22, 595.24, 7.59 },
  { -3144.13, 1127.41, 20.87 }, { -3241.10, 996.69, 12.50 }, { -3241.11, 1009.15, 12.88 },
  { -1305.40, -706.24, 25.35 }, { -538.23, -854.42, 29.23 }, { -711.16, -818.96, 23.77 },
  { -717.61, -915.88, 19.27 }, { -526.57, -1222.90, 18.43 }, { -256.83, -719.65, 33.44 },
  { -203.55, -861.59, 30.20 }, { 112.41, -776.16, 31.43 }, { 112.93, -818.71, 31.39 },
  { 119.90, -883.83, 31.19 }, { 149.46, -1038.95, 29.37 }, { -846.30, -340.40, 38.69 },
  { -1204.35, -324.39, 37.88 }, { -1216.27, -331.46, 37.77 }, { -56.19, -1752.53, 29.45 },
  { -261.69, -2012.64, 30.12 }, { -273.00, -2025.60, 30.20 }, { 314.19, -278.62, 54.17 },
  { -351.53, -49.53, 49.04 }, { 24.59, -946.06, 29.36 }, { -254.11, -692.48, 33.62 },
  { -1570.20, -546.65, 34.95 }, { -1415.91, -211.82, 46.50 }, { -1430.11, -211.01, 46.50 },
  { 33.23, -1347.85, 29.50 }, { 129.22, -1292.35, 29.27 }, { 287.64, -1282.65, 29.66 },
  { 289.01, -1256.55, 29.44 }, { 295.84, -895.64, 29.22 }, { 1686.75, 4815.81, 42.01 },
  { -302.41, -829.95, 32.42 }, { 5.13, -919.95, 29.56 }, { -1110.99, -836.29, 19.00 },
  { 903.59, -163.91, 74.17 }, { 315.10, -593.68, 43.28 }, { 953.62, -968.45, 39.51 },
  { 2683.11, 3286.56, 55.24 }, { 1836.22, 3681.06, 34.27 }, { -1074.07, -827.74, 19.04 },
  { 1968.08, 3743.53, 32.34 }, { 1701.23, 6426.57, 32.76 },
}

-- loket bank (Maze, Fleeca, Pacific Standard, dst). Pengganti NPC teller di resource aslinya.
local BANK_LOKET = {
  { 150.27, -1040.20, 29.37 }, { -1212.98, -330.84, 37.79 }, { -2962.58, 482.63, 15.70 },
  { -112.20, 6469.30, 31.63 }, { 314.19, -278.62, 54.17 }, { -351.53, -49.53, 49.04 },
  { 237.39, 217.81, 106.29 }, { 1175.06, 2706.64, 38.09 },
}

---------------------------------------------------------------- alat bantu
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end
local function sekarat() return KEMATIAN ~= nil and KEMATIAN.sekarat end
local function tekan(c) return ya(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c)) end
local function lapor(s) native.notify(s) end
local function me() return N.PLAYER_PED_ID() end

local function rupiah(n)
  local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1."):reverse()
  return "$" .. (s:gsub("^%.", ""))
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

---------------------------------------------------------------- saldo
BANK = {}
local saldo = 0
local menu = nil          -- { judul, item = { {label, fn} }, sel }
local transfer = nil      -- transfer yang menunggu balasan teman: { n, at }
local lokasiAktif = nil   -- nama tempat menu dibuka ("ATM" / "BANK")

local function simpan() if ROLEPLAY and ROLEPLAY.simpanBank then ROLEPLAY.simpanBank(saldo) end end

function BANK.saldo() return saldo end
function BANK.terbuka() return menu ~= nil end
function BANK.tambah(n) saldo = math.min(BATAS_UANG, saldo + math.max(0, math.floor(n))); simpan() end
function BANK.kurang(n)
  local k = math.min(saldo, math.max(0, math.floor(n)))
  saldo = saldo - k; simpan()
  return k
end

---------------------------------------------------------------- blip bank (ikon Bank di peta, tampil sejak masuk server)
local blipBank = {}
local function pasangBlipBank()
  for _, b in ipairs(blipBank) do
    if b and ya(N.DOES_BLIP_EXIST(b)) then N.REMOVE_BLIP(b) end
    if b then BLIP_AMAN[b] = nil end
  end
  blipBank = {}
  for _, p in ipairs(BANK_LOKET) do
    local b = N.ADD_BLIP_FOR_COORD(p[1], p[2], p[3])
    N.SET_BLIP_SPRITE(b, 108)
    N.SET_BLIP_COLOUR(b, 2)
    N.SET_BLIP_DISPLAY(b, 2)
    N.SET_BLIP_SCALE(b, 0.7)
    N.SET_BLIP_AS_SHORT_RANGE(b, true)
    N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
    N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME("Bank")
    N.END_TEXT_COMMAND_SET_BLIP_NAME(b)
    BLIP_AMAN[b] = true
    blipBank[#blipBank + 1] = b
  end
end

local function blipBankLengkap()
  if #blipBank == 0 then return false end
  for _, b in ipairs(blipBank) do
    if not (b and ya(N.DOES_BLIP_EXIST(b))) then return false end
  end
  return true
end

---------------------------------------------------------------- menu
local function bukaMenu(judul, item) menu = { judul = judul, item = item, sel = 1 } end

local function tutupMenu()
  menu = nil
  local ped = me()
  if ya(N.IS_ENTITY_PLAYING_ANIM(ped, DICT_ATM, ANIM_ATM, 3)) then N.CLEAR_PED_TASKS(ped) end
end

local function gambarMenu()
  local m = menu
  local n = #m.item
  local tinggi = 0.13 + n * 0.05
  N.DRAW_RECT(0.17, 0.5, 0.30, tinggi, 15, 15, 15, 215)
  N.DRAW_RECT(0.17, 0.5 - tinggi / 2 + 0.004, 0.30, 0.008, 80, 170, 100, 255)
  teks(m.judul, 0.17, 0.5 - tinggi / 2 + 0.014, 0.55, 255)
  for i, it in ipairs(m.item) do
    local y = 0.5 - (n * 0.05) / 2 + (i - 1) * 0.05 + 0.03
    local pilih = i == m.sel
    if pilih then N.DRAW_RECT(0.17, y + 0.018, 0.29, 0.045, 240, 240, 240, 255) end
    teks(it[1], 0.17, y, 0.38, pilih and 10 or 230)
  end
end

local function jalankanMenu()
  N.DISABLE_ALL_CONTROL_ACTIONS(0)
  local m = menu
  if tekan(172) then m.sel = (m.sel - 2) % #m.item + 1 end
  if tekan(173) then m.sel = m.sel % #m.item + 1 end
  gambarMenu()
  if tekan(202) then tutupMenu()
  elseif tekan(201) then
    local it = m.item[m.sel]
    menu = nil
    CreateThread(function() it[2]() end)
  end
end

---------------------------------------------------------------- aksi bank
local menuUtama

local function ringkas()
  return "Saldo bank: " .. rupiah(saldo) .. "   Tunai: " .. rupiah(JOB and JOB.uang and JOB.uang() or 0)
end

local function setor(n)
  local tunai = JOB and JOB.uang and JOB.uang() or 0
  if n == "semua" then n = tunai end
  if n < 1 then lapor("tidak ada uang tunai untuk disetor"); return end
  if tunai < n then lapor("uang tunai tidak cukup"); return end
  if saldo + n > BATAS_UANG then lapor("saldo bank sudah penuh"); return end
  JOB.kurangUang(n)
  BANK.tambah(n)
  lapor("kamu menyetor " .. rupiah(n) .. "\nsaldo bank " .. rupiah(saldo))
end

local function tarik(n)
  if n == "semua" then n = saldo end
  if n < 1 then lapor("saldo bank kosong"); return end
  if saldo < n then lapor("saldo bank tidak cukup"); return end
  BANK.kurang(n)
  JOB.tambahUang(n)
  lapor("kamu menarik " .. rupiah(n) .. "\nsaldo bank " .. rupiah(saldo))
end

local function kirim(n)
  if n == "semua" then n = saldo end
  if n < 1 then lapor("saldo bank kosong"); return end
  if saldo < n then lapor("saldo bank tidak cukup"); return end
  if transfer then lapor("transfer sebelumnya masih diproses"); return end
  if not (ROLEPLAY and ROLEPLAY.teman and ROLEPLAY.teman()) then lapor("tidak ada pemain lain online"); return end
  BANK.kurang(n)                               -- dipotong dulu; dikembalikan kalau teman tidak membalas
  transfer = { n = n, at = GetGameTimer() }
  ROLEPLAY.kirimJob("bank_tf " .. n)
  lapor("mentransfer " .. rupiah(n) .. "...")
end

local function menuJumlah(judul, fn, semua)
  local item = {}
  for _, n in ipairs(PILIHAN) do
    item[#item + 1] = { rupiah(n), function() fn(n); menuUtama() end }
  end
  item[#item + 1] = { semua, function() fn("semua"); menuUtama() end }
  item[#item + 1] = { "Kembali", function() menuUtama() end }
  bukaMenu(judul, item)
end

function menuUtama()
  local item = {
    { ringkas(), function() menuUtama() end },
    { "Setor uang",  function() menuJumlah("SETOR UANG", setor, "Setor semua tunai") end },
    { "Tarik uang",  function() menuJumlah("TARIK UANG", tarik, "Tarik semua saldo") end },
    { "Transfer ke teman", function() menuJumlah("TRANSFER KE TEMAN", kirim, "Transfer semua saldo") end },
    { "Tutup", function() tutupMenu() end },
  }
  bukaMenu(lokasiAktif or "BANK", item)
end

local function bukaBank(nama)
  if sekarat() or menu then return end
  if (JOB and JOB.menuTerbuka and JOB.menuTerbuka()) or (INVENTORY and INVENTORY.terbuka and INVENTORY.terbuka()) then return end
  lokasiAktif = nama
  local ped = me()
  if ya(N.IS_PED_ON_FOOT(ped)) and not ya(N.IS_PED_RAGDOLL(ped)) then
    N.REQUEST_ANIM_DICT(DICT_ATM)
    local t = GetGameTimer()
    while not ya(N.HAS_ANIM_DICT_LOADED(DICT_ATM)) and GetGameTimer() - t < 1500 do Wait(0) end
    if ya(N.HAS_ANIM_DICT_LOADED(DICT_ATM)) then
      N.TASK_PLAY_ANIM(ped, DICT_ATM, ANIM_ATM, 1.0, 1.0, -1, 49, 0.0, false, false, false)
    end
  end
  menuUtama()
end

---------------------------------------------------------------- transfer antar pemain (lewat relay, paket "J"; dipanggil JOB.pesan)
function BANK.terima(n)
  n = math.tointeger(tonumber(n))
  if not n or n < 1 or n > BATAS_UANG then return end
  BANK.tambah(n)
  lapor("transfer masuk\n+" .. rupiah(n) .. "\nsaldo bank " .. rupiah(saldo))
  ROLEPLAY.kirimJob("bank_ok " .. n)
end

function BANK.balasan(n)
  n = math.tointeger(tonumber(n))
  if transfer and n == transfer.n then
    lapor("transfer " .. rupiah(n) .. " berhasil\nsaldo bank " .. rupiah(saldo))
    transfer = nil
  end
end

---------------------------------------------------------------- loop
local function titikDekat()
  local x, y, z = N.GET_ENTITY_COORDS(me(), true)
  local dekat
  for _, p in ipairs(BANK_LOKET) do
    local dx, dy = x - p[1], y - p[2]
    local d2 = dx * dx + dy * dy
    if d2 < TAMPIL_JARAK * TAMPIL_JARAK then
      N.DRAW_MARKER(1, p[1], p[2], p[3] - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.8, 1.8, 0.6, 80, 140, 255, 110,
        false, false, 2, false, nil, nil, false)
      if d2 < RADIUS_BANK * RADIUS_BANK and math.abs(z - p[3]) < 3.0 then dekat = "BANK" end
    end
  end
  for _, p in ipairs(ATM) do
    local dx, dy = x - p[1], y - p[2]
    local d2 = dx * dx + dy * dy
    if d2 < TAMPIL_JARAK * TAMPIL_JARAK then
      N.DRAW_MARKER(1, p[1], p[2], p[3] - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.7, 0.7, 0.5, 90, 220, 110, 110,
        false, false, 2, false, nil, nil, false)
      if d2 < RADIUS_ATM * RADIUS_ATM and math.abs(z - p[3]) < 2.0 then dekat = dekat or "ATM" end
    end
  end
  return dekat
end

CreateThread(function()
  local dulu, blipCek = false, 0
  while true do
    if aktif() then
      if not dulu then
        dulu = true
        saldo = (ROLEPLAY.bankAwal and ROLEPLAY.bankAwal()) or 0
        transfer = nil
        log("bank: dimuat saldo=" .. saldo)
      end
      if not blipBankLengkap() and GetGameTimer() >= blipCek then
        blipCek = GetGameTimer() + 3000
        pasangBlipBank()
      end
      if transfer and GetGameTimer() - transfer.at > TUNGGU_TF_MS then   -- teman tidak membalas: kembalikan
        BANK.tambah(transfer.n)
        lapor("transfer gagal\nuang " .. rupiah(transfer.n) .. " dikembalikan")
        transfer = nil
      end
      if sekarat() then
        if menu then tutupMenu() end
      elseif menu then
        jalankanMenu()
      elseif not (JOB and JOB.menuTerbuka and JOB.menuTerbuka()) and not (INVENTORY and INVENTORY.terbuka and INVENTORY.terbuka()) then
        local tempat = titikDekat()
        if tempat then
          N.DISABLE_CONTROL_ACTION(0, 23, true)
          teks(tempat == "BANK" and "[Segitiga] Akses Bank" or "[Segitiga] Pakai ATM", 0.5, 0.9, 0.42, 255)
          if tekan(TOMBOL) then CreateThread(function() bukaBank(tempat) end) end
        end
      end
    elseif dulu then
      dulu, menu, transfer = false, nil, nil
      saldo = 0
      for _, b in ipairs(blipBank) do
        if b and ya(N.DOES_BLIP_EXIST(b)) then N.REMOVE_BLIP(b) end
        if b then BLIP_AMAN[b] = nil end
      end
      blipBank = {}
    end
    Wait(0)
  end
end)
