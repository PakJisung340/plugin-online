-- status.lua: port esx_status + esx_basicneeds (lapar dan haus) untuk PS4.
-- Nilai 0..100, turun terus selama di Roleplay, disimpan ke database PC (lewat roleplay.lua,
-- bersama data karakter) tiap 10 detik, dan dimuat lagi saat masuk Roleplay.
-- Bar-nya digambar hud.lua di samping bar armor.
--
-- API untuk skrip lain (toko, kulkas, dan sebagainya):
--   STATUS.tambah("lapar", 30)   STATUS.tambah("haus", 40)   STATUS.kurang("haus", 10)
--   STATUS.set("lapar", 100)     STATUS.get("haus")          STATUS.isi()  -- isi keduanya penuh
-- Nama yang diterima: lapar/makan/hunger dan haus/minum/thirst.

local N = Native

local LAPAR_MENIT = 45      -- lama bar lapar dari penuh sampai kosong
local HAUS_MENIT  = 30      -- lama bar haus dari penuh sampai kosong
local SIMPAN_MS   = 10000   -- simpan ke database PC tiap ini
local HP_MIN      = 120     -- saat lapar/haus habis, darah turun 1 per detik sampai batas ini (tidak sampai mati)

STATUS = { lapar = 100.0, haus = 100.0, tampil = false }

local function truthy(v) return v == true or (type(v) == "number" and v ~= 0) end
local function jepit(v) return math.max(0.0, math.min(100.0, v)) end

local function kunci(n)
  n = tostring(n):lower()
  if n == "lapar" or n == "makan" or n == "hunger" then return "lapar" end
  if n == "haus" or n == "minum" or n == "thirst" then return "haus" end
end

function STATUS.get(n) local k = kunci(n); return k and STATUS[k] end
function STATUS.set(n, v) local k = kunci(n); if k then STATUS[k] = jepit(tonumber(v) or 0.0) end end
function STATUS.tambah(n, v) local k = kunci(n); if k then STATUS[k] = jepit(STATUS[k] + (tonumber(v) or 0.0)) end end
function STATUS.kurang(n, v) STATUS.tambah(n, -(tonumber(v) or 0.0)) end
function STATUS.isi() STATUS.lapar, STATUS.haus = 100.0, 100.0 end

CreateThread(function()
  local aktifTadi, terakhir, simpan, luka, mati = false, 0, 0, 0, false
  while true do
    local now = GetGameTimer()
    if ROLEPLAY and ROLEPLAY.aktif() then
      if not aktifTadi then
        aktifTadi = true
        local awal = ROLEPLAY.statusAwal()                     -- dari database PC (nil = pemain baru: penuh)
        STATUS.lapar = awal and (awal.lapar + 0.0) or 100.0
        STATUS.haus  = awal and (awal.haus + 0.0) or 100.0
        terakhir, simpan, luka = now, now, now
        STATUS.tampil = true
        log("status: dimuat lapar=" .. math.floor(STATUS.lapar) .. " haus=" .. math.floor(STATUS.haus))
      end
      local dt = math.min(now - terakhir, 2000) / 1000.0   -- batasi supaya lonjakan waktu tidak menguras bar
      terakhir = now
      local ped = N.PLAYER_PED_ID()
      if truthy(N.IS_ENTITY_DEAD(ped)) then
        mati = true
      else
        if mati then mati = false; STATUS.isi() end        -- hidup lagi: lapar dan haus penuh (seperti esx_basicneeds)
        STATUS.lapar = jepit(STATUS.lapar - 100.0 / (LAPAR_MENIT * 60) * dt)
        STATUS.haus  = jepit(STATUS.haus  - 100.0 / (HAUS_MENIT  * 60) * dt)
        if (STATUS.lapar <= 0.0 or STATUS.haus <= 0.0) and now - luka >= 1000 then
          luka = now
          local hp = N.GET_ENTITY_HEALTH(ped)
          if type(hp) == "number" and hp > HP_MIN then N.SET_ENTITY_HEALTH(ped, hp - 1) end
        end
      end
      if now - simpan >= SIMPAN_MS then
        simpan = now
        ROLEPLAY.simpanStatus(STATUS.lapar, STATUS.haus)
      end
    elseif aktifTadi then
      aktifTadi = false
      STATUS.tampil = false
    end
    Wait(250)
  end
end)
