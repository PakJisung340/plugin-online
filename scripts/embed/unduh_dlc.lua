-- unduh_dlc.lua: unduh paket DLC (dlc.rpf) dari relay.py lalu pasang ke game saat masuk Roleplay.
-- Dipakai untuk gambar kartu HD (texture dictionary "kartu_id"), tapi bisa dipakai untuk paket lain: tambah di DAFTAR.
--
-- Server : taruh file di  <folder relay.py>/unduhan/<nama>/dlc.rpf
-- PS4    : disimpan di    /data/GoldHEN/Roleplay/dlc/<nama>/dlc.rpf   (versi tercatat di scripthook/cinema/dlc_<nama>_ver.txt)
-- Alur   : masuk Roleplay -> kalau paket sudah ada di PS4, langsung dipasang (tanpa menunggu server) -> minta potongan 0 ke server
--          -> CRC beda / belum punya -> unduh semua potongan -> CRC dicek di C -> simpan -> pasang.
-- Paket yang baru diperbarui saat paket lama sudah terpasang baru terpakai setelah game dijalankan ulang (engine tidak bisa melepas pack).
-- Saklar darurat: buat file scripthook/cinema/dlc_off.txt -> script ini tidak melakukan apa pun.

local N = Native

local DAFTAR = { "kartu" }                      -- nama paket (sama dengan nama folder di server)
local PROSES = true                             -- true = panggil dlc_proses() setelah dlc_tambah() (tanpa ini pack tidak di-mount)
local CEK_MS = 60000                            -- cek versi di server tiap segini
local TICK_MS = 30                              -- jeda antar gelombang permintaan potongan
local GELOMBANG = 6                             -- potongan diminta per gelombang (~ 200 potongan/detik)
local TIMEOUT_MS = 20000                        -- unduhan tanpa kemajuan selama ini = dibatalkan, coba lagi nanti
local MAKS_POTONG = 17000

UNDUH_DLC = { terpasang = {}, versi = 0 }       -- terpasang[nama] = true setelah pack diterima engine; versi naik tiap ada yang terpasang

local st = {}   -- st[nama] = { lokal = crc hex tersimpan, mount = bool, coba = n, tCoba = ms, unduh = {...}, lastCek = ms }

local function berkasVer(nama) return "dlc_" .. nama .. "_ver" end

local function pasang(nama)
  local s = st[nama]
  if s.mount then return end
  local okAda, ada = pcall(native.dlc_ada, nama)
  if not okAda then log("unduh_dlc: native.dlc_ada tidak ada - PRX belum dibuild ulang dari shv_lua.c terbaru") s.mount = true return end
  if not ada then return end
  if GetGameTimer() - s.tCoba < 5000 then return end
  s.tCoba, s.coba = GetGameTimer(), s.coba + 1
  local awalan = "/data/GoldHEN/Roleplay/dlc/" .. nama .. "/"
  local ok, pesan = native.dlc_tambah(awalan)
  log("unduh_dlc: tambah " .. nama .. " -> " .. tostring(ok) .. " | " .. tostring(pesan))
  if not ok then
    if s.coba >= 12 then s.mount = true; native.notify("dlc " .. nama .. ": gagal dipasang (" .. tostring(pesan) .. ")") end   -- berhenti mencoba
    return
  end
  s.mount = true
  if PROSES then
    log("unduh_dlc: memproses pack " .. nama .. " (kalau game mati setelah baris ini: periksa format dlc.rpf)")
    local ok2, pesan2 = native.dlc_proses()
    log("unduh_dlc: proses -> " .. tostring(ok2) .. " | " .. tostring(pesan2))
    if not ok2 then return end
  end
  UNDUH_DLC.terpasang[nama] = true
  UNDUH_DLC.versi = UNDUH_DLC.versi + 1
  native.notify("dlc " .. nama .. " terpasang")
end

local function selesai(nama)
  local s = st[nama]
  local u = s.unduh
  local bagian = {}
  for i = 0, u.total - 1 do bagian[#bagian + 1] = u.bagian[i] end
  local data = table.concat(bagian)
  s.unduh = nil
  local ok, pesan = native.dlc_simpan(nama, data, u.crc)
  log("unduh_dlc: simpan " .. nama .. " -> " .. tostring(ok) .. " | " .. tostring(pesan))
  if not ok then native.notify("dlc " .. nama .. ": " .. tostring(pesan)) return end
  native.writefile(berkasVer(nama), u.crc)
  s.lokal = u.crc
  if s.mount then
    native.notify("dlc " .. nama .. " diperbarui - jalankan ulang game untuk memakai versi baru")
  else
    native.notify("dlc " .. nama .. " selesai diunduh")
    pasang(nama)
  end
end

-- paket "F" dari relay (roleplay.lua): "<nama> <crc> <nomor>/<total> " + isi biner
function UNDUH_DLC.paket(isi)
  local nama, crc, i, total, pos = isi:match("^([%w_%-]+) (%x+) (%d+)/(%d+) ()")
  local s = nama and st[nama]
  if not s then return end
  i, total = tonumber(i), tonumber(total)
  if not (i and total) or total < 1 or total > MAKS_POTONG or i >= total then return end
  if not s.logTerima then s.logTerima = true; log("unduh_dlc: server menjawab " .. nama .. " crc " .. crc .. ", potongan " .. total .. ", lokal " .. tostring(s.lokal)) end
  if crc == s.lokal then return end                          -- sudah terbaru
  local u = s.unduh
  if not u or u.crc ~= crc or u.total ~= total then
    u = { crc = crc, total = total, bagian = {}, punya = 0, minta = 0, kemajuan = GetGameTimer() }
    s.unduh = u
    native.notify("dlc " .. nama .. ": mengunduh " .. total .. " potongan")
  end
  if not u.bagian[i] then
    u.bagian[i] = isi:sub(pos)
    u.punya = u.punya + 1
    u.kemajuan = GetGameTimer()
    if u.punya == total then selesai(nama) end
  end
end

CreateThread(function()
  log("unduh_dlc: script jalan")
  for _, nama in ipairs(DAFTAR) do
    st[nama] = { lokal = native.readfile(berkasVer(nama)), mount = false, coba = 0, tCoba = -100000, lastCek = -100000 }
  end
  while true do
    local now = GetGameTimer()
    if ROLEPLAY and ROLEPLAY.aktif() and ROLEPLAY.kirimFile and not native.readfile("dlc_off") then
      if not UNDUH_DLC.logAktif then UNDUH_DLC.logAktif = true; log("unduh_dlc: roleplay aktif, mulai") end
      for _, nama in ipairs(DAFTAR) do
        local s = st[nama]
        if not s.mount then pasang(nama) end                -- file sudah ada di PS4 (diunduh / disalin lewat FTP): pasang dulu, tidak perlu menunggu server
        local u = s.unduh
        if u then
          if now - u.kemajuan > TIMEOUT_MS then
            s.unduh = nil; s.lastCek = now
            log("unduh_dlc: " .. nama .. " tidak ada kemajuan, dibatalkan")
          else
            local kirim, i, cari = 0, u.minta, 0           -- minta potongan yang belum datang, berputar
            while kirim < GELOMBANG and cari < u.total do
              if not u.bagian[i] then ROLEPLAY.kirimFile(nama, i); kirim = kirim + 1 end
              i = (i + 1) % u.total; cari = cari + 1
            end
            u.minta = i
          end
        elseif now - s.lastCek >= CEK_MS then
          s.lastCek = now
          if not s.logMinta then s.logMinta = true; log("unduh_dlc: minta " .. nama .. " ke server (versi lokal " .. tostring(s.lokal) .. ")") end
          ROLEPLAY.kirimFile(nama, 0)                       -- jawaban pertama menentukan: sama = diam, beda = unduh
        end
      end
    end
    Wait(TICK_MS)
  end
end)
