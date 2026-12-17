-- scoreboard.lua: port esx_scoreboard untuk PS4. Daftar warga di sesi Roleplay.
-- Buka/tutup: tahan L1 lalu tekan D-pad atas.
--   L1 + X (menu admin) tidak dipakai di sini; D-pad atas tanpa L1 dibiarkan untuk menu lain.
-- Hanya tampil di Roleplay (setelah roleplay.lua aktif). Tutup otomatis saat menu pause terbuka.
-- Ganti tombol di bawah kalau bentrok dengan skrip lain (kode kontrol GTA V).

local N = Native

local TOMBOL_MOD   = 205   -- L1 (ditahan)
local TOMBOL_UTAMA = 172   -- D-pad atas

local terbuka = false

local function truthy(v) return v == true or (type(v) == "number" and v ~= 0) end

local function tahan(c) return truthy(N.IS_DISABLED_CONTROL_PRESSED(0, c)) or truthy(N.IS_CONTROL_PRESSED(0, c)) end
local function tekan(c) return truthy(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c)) or truthy(N.IS_CONTROL_JUST_PRESSED(0, c)) end

local function teks(s, x, y, skala, r, g, b, tengah)
  N.SET_TEXT_FONT(4)
  N.SET_TEXT_SCALE(skala, skala)
  N.SET_TEXT_COLOUR(r, g, b, 255)
  N.SET_TEXT_CENTRE(tengah ~= false)
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(s)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x, y)
end

local function jam(ms)
  local m = math.floor(ms / 60000)
  return string.format("%02dj %02dm", math.floor(m / 60), m % 60)
end

local function gambar()
  local ada = ROLEPLAY.teman() ~= nil
  local jumlah = ada and 2 or 1
  local tinggi = 0.20 + jumlah * 0.045
  local top = 0.5 - tinggi / 2 - 0.05
  local x0 = 0.5

  N.SET_SCRIPT_GFX_DRAW_ORDER(6)
  N.DRAW_RECT(x0, top + tinggi / 2, 0.46, tinggi, 0, 0, 0, 190)
  teks("DAFTAR WARGA", x0, top + 0.01, 0.6, 255, 255, 255)

  -- kolom: Nama | ID | Status
  local yh = top + 0.075
  N.DRAW_RECT(x0, yh + 0.016, 0.44, 0.004, 255, 255, 255, 200)
  teks("Nama",   0.33, yh - 0.012, 0.36, 200, 200, 200)
  teks("ID",     0.50, yh - 0.012, 0.36, 200, 200, 200)
  teks("Status", 0.65, yh - 0.012, 0.36, 200, 200, 200)

  local y = yh + 0.03
  teks(ROLEPLAY.nama() or "Kamu",        0.33, y, 0.38, 255, 255, 255)
  teks(tostring(ROLEPLAY.id() or "-"),  0.50, y, 0.38, 255, 255, 255)
  teks("Online",                     0.65, y, 0.38, 120, 255, 120)
  if ada then
    y = y + 0.045
    local jeda = ROLEPLAY.temanJeda()
    teks("Teman",                       0.33, y, 0.38, 255, 255, 255)
    teks("-",                           0.50, y, 0.38, 255, 255, 255)
    teks(jeda and "Jeda" or "Online",   0.65, y, 0.38, jeda and 255 or 120, jeda and 220 or 255, jeda and 100 or 120)
  end

  -- info server (Warga | Di Kota | Ping)
  local mulai = ROLEPLAY.mulai()
  local main = mulai and (GetGameTimer() - mulai) or 0
  local ping = ROLEPLAY.ping()
  local info = string.format("Warga: %d   |   Anda di Kota: %s   |   Ping: %s",
    jumlah, jam(main), ping and (ping .. " ms") or "-")
  teks(info, x0, top + tinggi - 0.045, 0.36, 255, 255, 255)
end

CreateThread(function()
  while true do
    if ROLEPLAY and ROLEPLAY.aktif() then
      local mod = tahan(TOMBOL_MOD)
      if mod and tekan(TOMBOL_UTAMA) then terbuka = not terbuka end
      if mod and tekan(201) then terbuka = false end         -- L1 + X membuka menu admin: tutup scoreboard
      if terbuka then
        if truthy(N.IS_PAUSE_MENU_ACTIVE()) then terbuka = false else gambar() end
      end
    elseif terbuka then
      terbuka = false
    end
    Wait(0)
  end
end)
