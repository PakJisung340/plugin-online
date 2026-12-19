-- obrolan.lua: port iklanDanBisik (FiveM /bisik dan /iklan) untuk PS4. PS4 tidak punya chat, jadi pesan diketik lewat
-- keyboard layar dan tampil sebagai kotak pesan di kiri layar (warna sama dengan aslinya).
--
--   Bisik : L1 + R1  -> ketik pesan, dikirim ke pemain dalam 20 meter   ("Membisikan | nama : pesan", oranye)
--   Iklan : L1 + O   -> ketik pesan, dikirim ke semua pemain           ("Iklan | nama : pesan", kuning)
--   (tidak bentrok: L1+X admin, L1+D-pad scoreboard/inventory/angkat tangan/menunjuk, L1+Segitiga job, L1+Kotak gendong)
--
-- Catatan: di resource aslinya perintah /iklan di server.lua dimatikan (dikomentari). Di sini dua-duanya aktif,
-- sesuai README-nya. Kalau iklan tidak mau dipakai, ubah IKLAN_AKTIF di bawah menjadi false.
-- Relay membatasi 1 pesan per 2 detik per pemain dan panjang pesan maks 90 karakter.
--
-- Skrip lain: OBROLAN.tambah(jenis, nama, pesan)   jenis: "b" bisik, "i" iklan (hanya menampilkan di layar sendiri)

local N = Native
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end
local function sekarat() return KEMATIAN ~= nil and KEMATIAN.sekarat end
local function tekan(c) return ya(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c)) end
local function tahan(c) return ya(N.IS_DISABLED_CONTROL_PRESSED(0, c)) end

---------------------------------------------------------------- pengaturan
local TOMBOL_MOD   = 205     -- L1 (ditahan)
local TOMBOL_BISIK = 206     -- R1
local TOMBOL_IKLAN = 202     -- O
local IKLAN_AKTIF  = true
local MAKS_PESAN   = 90      -- karakter (sama dengan batas relay)
local JEDA_MS      = 2000    -- jeda antar pesan (relay juga membatasi)
local MAKS_TAMPIL  = 6       -- pesan yang tampil sekaligus
local LAMA_MS      = 12000   -- lama tampil, 2 detik terakhir memudar
local PUDAR_MS     = 2000
local X, Y, LEBAR  = 0.012, 0.30, 0.30    -- kotak pesan: kiri layar, di atas minimap
local SKALA        = 0.30
local KARAKTER_BARIS = 50    -- batas karakter per baris sebelum dibungkus
local TINGGI_BARIS = 0.0215
local PAD          = 0.006

-- warna latar sama dengan aslinya: bisik rgba(255,83,19,0.4), iklan rgba(255,202,19,0.4)
local WARNA = { b = { 255, 83, 19, 102 }, i = { 255, 202, 19, 102 } }
local JUDUL = { b = "Membisikan", i = "Iklan" }

---------------------------------------------------------------- pesan di layar
OBROLAN = {}
local daftar = {}                       -- { baris = {...}, jenis =, at = }
local terakhirKirim = -100000

-- hapus karakter yang bukan teks biasa: yang tersisa hanya ASCII 0x20-0x7D, tanpa "~" (kode warna GTA)
local function bersihkan(s)
  s = tostring(s or ""):gsub("~[%w_]-~", ""):gsub("[^\32-\125]", ""):gsub("%s+", " ")
  s = s:gsub("^ ", ""):gsub(" $", "")
  return s:sub(1, MAKS_PESAN)
end

local function bungkus(str)
  local baris, cur = {}, ""
  for kata0 in str:gmatch("%S+") do
    local kata = kata0
    while #kata > KARAKTER_BARIS do                 -- kata terlalu panjang: potong
      if cur ~= "" then baris[#baris + 1] = cur; cur = "" end
      baris[#baris + 1] = kata:sub(1, KARAKTER_BARIS)
      kata = kata:sub(KARAKTER_BARIS + 1)
    end
    if cur == "" then cur = kata
    elseif #cur + 1 + #kata <= KARAKTER_BARIS then cur = cur .. " " .. kata
    else baris[#baris + 1] = cur; cur = kata end
  end
  if cur ~= "" then baris[#baris + 1] = cur end
  return baris
end

function OBROLAN.tambah(jenis, nama, pesan)
  if not WARNA[jenis] then return end
  pesan = bersihkan(pesan)
  if pesan == "" then return end
  nama = bersihkan(nama):gsub("|", "")
  if nama == "" then nama = "Warga" end
  daftar[#daftar + 1] = { baris = bungkus(JUDUL[jenis] .. " | " .. nama .. " : " .. pesan), jenis = jenis, at = GetGameTimer() }
  while #daftar > MAKS_TAMPIL do table.remove(daftar, 1) end
end

-- paket dari relay: "<b|i>|<nama>|<pesan>"
function OBROLAN.terima(raw)
  local jenis, nama, pesan = tostring(raw or ""):match("^([bi])|([^|]*)|(.*)$")
  if jenis then OBROLAN.tambah(jenis, nama, pesan) end
end

local function teks(str, x, y)
  N.SET_TEXT_FONT(4)
  N.SET_TEXT_SCALE(SKALA, SKALA)
  N.SET_TEXT_COLOUR(255, 255, 255, 255)
  N.SET_TEXT_CENTRE(false)
  N.SET_TEXT_OUTLINE()
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(str)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x, y)
end

local function gambar()
  local now = GetGameTimer()
  local i = 1
  while i <= #daftar do                            -- buang yang sudah habis waktunya
    if now - daftar[i].at > LAMA_MS then table.remove(daftar, i) else i = i + 1 end
  end
  local y = Y
  for _, m in ipairs(daftar) do
    local sisa = LAMA_MS - (now - m.at)
    local f = sisa < PUDAR_MS and math.max(0.0, sisa / PUDAR_MS) or 1.0
    local w = WARNA[m.jenis]
    local h = #m.baris * TINGGI_BARIS + PAD * 2
    N.DRAW_RECT(X + LEBAR / 2, y + h / 2, LEBAR, h, w[1], w[2], w[3], math.floor(w[4] * f))
    for k, b in ipairs(m.baris) do
      N.SET_TEXT_COLOUR(255, 255, 255, math.floor(255 * f))
      teks(b, X + PAD, y + PAD + (k - 1) * TINGGI_BARIS)
    end
    y = y + h + 0.004
  end
end

---------------------------------------------------------------- ketik dan kirim
local mengetik = false

local function bisaKetik()
  if mengetik or sekarat() then return false end
  if ya(N.IS_PAUSE_MENU_ACTIVE()) then return false end
  if JOB and JOB.menuTerbuka and JOB.menuTerbuka() then return false end
  if JISUNG_ADMIN and JISUNG_ADMIN.terbuka and JISUNG_ADMIN.terbuka() then return false end
  if BANK and BANK.terbuka and BANK.terbuka() then return false end
  if INVENTORY and INVENTORY.terbuka and INVENTORY.terbuka() then return false end
  if VEHICLESHOP and VEHICLESHOP.terbuka and VEHICLESHOP.terbuka() then return false end
  return true
end

local function ketik(jenis)
  mengetik = true
  N.DISPLAY_ONSCREEN_KEYBOARD(0, "FMMC_KEY_TIP8", "", "", "", "", "", MAKS_PESAN)
  local status = 0
  while status == 0 do
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    Wait(0)
    status = N.UPDATE_ONSCREEN_KEYBOARD()
  end
  if status == 1 then
    local pesan = bersihkan(N.GET_ONSCREEN_KEYBOARD_RESULT())
    if pesan ~= "" and ROLEPLAY and ROLEPLAY.kirimChat then
      terakhirKirim = GetGameTimer()
      ROLEPLAY.kirimChat(jenis, pesan)
      OBROLAN.tambah(jenis, (ROLEPLAY.nama and ROLEPLAY.nama()) or "Warga", pesan)    -- pengirim juga melihat pesannya
    end
  end
  mengetik = false
end

CreateThread(function()
  while true do
    if aktif() then
      if bisaKetik() and tahan(TOMBOL_MOD) then
        local jenis = tekan(TOMBOL_BISIK) and "b" or (IKLAN_AKTIF and tekan(TOMBOL_IKLAN) and "i" or nil)
        if jenis then
          if GetGameTimer() - terakhirKirim < JEDA_MS then
            native.notify("obrolan: tunggu sebentar")
          else
            ketik(jenis)
          end
        end
      end
      if not ya(N.IS_PAUSE_MENU_ACTIVE()) then gambar() end
    elseif #daftar > 0 then
      daftar = {}
    end
    Wait(0)
  end
end)
