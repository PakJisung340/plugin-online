-- roleplay.lua: sesi banyak pemain lewat relay.py, plus jalanan kosong dari NPC.
-- Ganti SERVER_IP kalau IP PC berubah. Kedua PS4 memakai IP PC yang sama.

local SERVER_IP = "147.185.221.24"
local PORT      = 23973
local SEND_MS   = 50      -- kirim 20x per detik
local LOST_MS   = 120000  -- teman dianggap keluar setelah diam selama ini (panjang, supaya pause/buka map tidak dianggap keluar)
local FREEZE_MS = 700     -- data teman berhenti selama ini = dia sedang pause/buka map: tahan di tempat
local KOSONGKAN = true    -- false = lalu lintas normal
local BLOKIR_MOD = true   -- true = pemain yang memuat PRX di DAFTAR_BLOKIR tidak bisa Roleplay
-- Nama modul yang diblokir, TANPA .prx/.sprx, huruf besar/kecil bebas. Modul lain dibiarkan.
local DAFTAR_BLOKIR = { "scripthook", "beachmenu156", "velora", "oxagon_156", "dimz", "lsoplugin" }
local CEK_MOD_MS = 5000   -- periksa ulang selama roleplay (PRX yang dimuat belakangan ikut tertangkap)
local TANPA_PAUSE = true  -- true = pause/map tidak membekukan dunia (seperti GTA Online). Matikan kalau game error
local PING_MS   = 1000    -- cek server tiap 1 detik saat roleplay
local MATI_MS   = 5000    -- server dianggap mati setelah diam selama ini
local AFK_MS     = 60000  -- diam (tidak bergerak dan tidak menekan tombol) selama ini = di-kick dari server
local AFK_PERINGATAN_MS = 45000   -- peringatan muncul saat sudah diam selama ini
local AFK_KECUALI_ADMIN = true    -- true = admin (server.cfg) tidak di-kick karena AFK

local MAGIC = "MABAR1"
local FMT   = "<c7 i4 ffff fff i4 fff"   -- tag, model, x y z h, vx vy vz, model_mobil, rx ry rz
local SIZE  = string.packsize(FMT)
-- posisi dari relay: tag, ID pengirim (16 karakter hex), lalu isi yang sama dengan FMT
local FMT_IN  = "<c7 c16 i4 ffff fff i4 fff"
local SIZE_IN = string.packsize(FMT_IN)

local N = Native
local idbuf = native.alloc(4)

-- Banyak pemain: tiap pemain lain punya satu tabel di sini, kuncinya ID pemain (16 hex dari relay).
-- Isi: id, remote (posisi terakhir), ped, veh, pedModel, vehModel (entity di game ini), skinRaw, skinTerapan, gerakRaw,
--      lastRecv, lastTask, lastSeatTask, frozen (dia pause), jarak (ke aku), pergi (waktu hilang dari jangkauan)
local pemain = {}
local terdekat                                -- pemain terdekat: dipakai semua script lama yang bicara soal "teman"
local MAKS_TAMPIL = 16                        -- paling banyak segini ped pemain lain yang dibuat sekaligus (yang terdekat dulu)
local balasKe                                 -- ID pengirim pesan job yang sedang diproses: balasan otomatis ke dia
local penuhAt = -100000                       -- terakhir kali diberi tahu server penuh
local terapkanSkinTeman                       -- fungsi pemasang baju/wajah (diisi di bawah)
local SKIN_MS = 3000                          -- kirim ulang tampilan karakterku ke pemain lain paling jarang tiap 3 detik
local SKIN_CEK_MS = 500                       -- cek tiap ini: kalau pakaianku berubah, langsung dikirim
local akum = {}                               -- potongan daftar (papan skor / daftar admin) yang sedang dikumpulkan
local friendBlip
BLIP_AMAN = BLIP_AMAN or {}                  -- blip milik job.lua: tidak boleh disembunyikan hideBlips
local aktif = false                           -- true selama berada di roleplay
local lastServer = 0                          -- terakhir kali ada balasan dari server

local dikick = false
local afk = false                             -- true = di-kick otomatis karena diam terlalu lama
local modMasuk                                -- diisi kalau PRX terlarang muncul di tengah sesi
local namaPemain                              -- nama karakter (diisi sekali saat pertama masuk Roleplay)
local curMale, curSkin                        -- karakter saat ini (dipakai untuk menyimpan status ke PC)
local jobAwal, jobNow                         -- {job=,uang=}: dari database PC / nilai terakhir (diatur job.lua)
local statusAwal, statusNow                   -- {lapar=,haus=}: dari database PC / nilai terakhir
local invAwal, invNow                         -- inventory {kode=jumlah}: dari database PC / nilai terakhir (diatur inventory.lua)
local senjataAwal, senjataNow                 -- senjata yang dibawa {kode pendek=peluru}, mis. pistol=120: dari database PC / nilai terakhir (diatur inventory.lua)
local karakterSiap = false                    -- true setelah model + skin karakter terpasang (senjata baru boleh dipulihkan / dipantau)
local bankAwal, bankNow                       -- saldo bank (angka): dari database PC / nilai terakhir (diatur bank.lua)
local kendAwal, kendNow                       -- kendaraan milik pemain { {model=,plat=,warna=}, ... }: dari database PC / nilai terakhir (diatur vehicleshop.lua)
local idPemain
ROLEPLAY = { admin = false }                     -- jembatan ke jisung_admin.lua
-- Selama keluar sesi (keStoryMode) script lain TETAP melihat aktif() = true, jadi pembersihan mereka tidak jalan:
-- dunia dimuat ulang oleh save, dan log menunjukkan game mati saat pembersihan itu berjalan (langkah 5).
local sedangKeluar = false
function ROLEPLAY.aktif() return aktif or sedangKeluar end
local pingMs, pingKirim, mulaiMain = nil, nil, nil   -- ping server (perkiraan), waktu kirim "L" terakhir, waktu masuk Roleplay
function ROLEPLAY.id() return idPemain end
function ROLEPLAY.nama() return namaPemain end
function ROLEPLAY.statusAwal() return statusAwal end
function ROLEPLAY.ping() return pingMs end
function ROLEPLAY.mulai() return mulaiMain end
-- API "teman" lama = pemain terdekat. Untuk semua pemain: ROLEPLAY.semua()
function ROLEPLAY.temanJeda() local p = terdekat; return p ~= nil and p.remote ~= nil and (GetGameTimer() - p.lastRecv) > FREEZE_MS end
function ROLEPLAY.teman() return terdekat and terdekat.remote or nil end       -- data posisi pemain terdekat (ada .id)
function ROLEPLAY.temanId() return terdekat and terdekat.remote and terdekat.id or nil end
function ROLEPLAY.gerakTeman() return terdekat and terdekat.gerakRaw or nil end
function ROLEPLAY.semua() return pemain end                                   -- id -> data pemain (lihat daftar field di atas)
-- kirim perintah admin ke satu pemain (target = ID) atau ke semua pemain lain (kirim / target "*")
function ROLEPLAY.kirimKe(target, cmd) if aktif then native.udp_send(MAGIC .. "C" .. idPemain .. " " .. target .. " " .. cmd) end end
function ROLEPLAY.kirim(cmd) ROLEPLAY.kirimKe("*", cmd) end
function ROLEPLAY.kick(target) if aktif then native.udp_send(MAGIC .. "X" .. idPemain .. (target and (" " .. target) or "")) end end

-- daftar pemain online (khusus admin): { {id=, nama=, x=, y=, z=}, ... }, diisi balasan relay
local nomorSaya = nil                      -- nomor ID di kota milikku (dari server, urut dari 1)
function ROLEPLAY.nomor() return nomorSaya end
local daftarPemain, versiDaftar = {}, 0
function ROLEPLAY.daftar() return daftarPemain end
function ROLEPLAY.versiDaftar() return versiDaftar end
function ROLEPLAY.mintaDaftar() if aktif and idPemain then native.udp_send(MAGIC .. "P" .. idPemain) end end

-- papan skor (semua pemain): relay membalas "id|nama|job|duty|ping" per pemain lain.
-- nama = nama karakter yang dibuat waktu pertama masuk; job/duty/ping dilaporkan tiap PS4 lewat lapor().
local papanPemain, versiPapan = {}, 0
function ROLEPLAY.papan() return papanPemain end
function ROLEPLAY.versiPapan() return versiPapan end
function ROLEPLAY.mintaPapan() if aktif and idPemain then native.udp_send(MAGIC .. "B" .. idPemain) end end
-- lapor job (angka, 0 = pengangguran), duty (true/false) dan pingku ke relay
function ROLEPLAY.lapor(job, duty, ping)
  if aktif and idPemain then
    native.udp_send(MAGIC .. "O" .. idPemain .. " " .. (math.tointeger(job) or 0) .. " " .. (duty and 1 or 0) .. " " .. (ping and math.floor(ping) or -1))
  end
end

local function exists(e) return e ~= nil and e ~= 0 and N.DOES_ENTITY_EXIST(e) end
function ROLEPLAY.pedTeman() if terdekat and terdekat.ped and exists(terdekat.ped) then return terdekat.ped end end   -- ped pemain terdekat (untuk carry.lua)

local function delete(fn, e)
  if not exists(e) then return end
  N.SET_ENTITY_AS_MISSION_ENTITY(e, true, true)
  native.poke(idbuf, "i32", e)
  fn(idbuf)
end

local function dropPed(P) if not P then return end; delete(N.DELETE_PED, P.ped);     P.ped, P.pedModel, P.skinTerapan = nil, nil, nil end
local function dropVeh(P) if not P then return end; delete(N.DELETE_VEHICLE, P.veh); P.veh, P.vehModel = nil, nil; if PVP and PVP.lepasMobil then PVP.lepasMobil(P) end end
ROLEPLAY.dropPed = dropPed                     -- dipakai pvp.lua: ped tiruan yang mati dibuat ulang

local function ambilPemain(id)
  local P = pemain[id]
  if not P then
    P = { id = id, lastRecv = GetGameTimer(), lastTask = 0, lastSeatTask = 0, frozen = false, pergi = GetGameTimer() }
    pemain[id] = P
  end
  return P
end

-- pemain keluar jangkauan (atau keluar server): model dan mobilnya dihapus. Skin dan status gerak disimpan sebentar
-- supaya langsung benar kalau dia kembali.
local function lepasPemain(id)
  local P = pemain[id]
  if not P then return end
  dropPed(P); dropVeh(P)
  P.remote, P.frozen, P.pergi = nil, false, GetGameTimer()
  if terdekat == P then terdekat = nil end
end

-- pemain benar-benar hilang (tidak ada kabar terlalu lama)
local function temanKeluar(id)
  local P = pemain[id]
  if not P then return end
  dropPed(P); dropVeh(P)
  pemain[id] = nil
  if terdekat == P then terdekat = nil end
  log("roleplay: pemain " .. tostring(id) .. " hilang")
end

local function loaded(model)
  if not N.IS_MODEL_IN_CDIMAGE(model) then return false end
  N.REQUEST_MODEL(model)
  return N.HAS_MODEL_LOADED(model)
end

local function protect(e)
  N.SET_ENTITY_AS_MISSION_ENTITY(e, true, true)
  N.SET_ENTITY_INVINCIBLE(e, true)
end

local function dist(ax, ay, az, bx, by, bz)
  return math.sqrt((ax-bx)^2 + (ay-by)^2 + (az-bz)^2)
end

-- penanda di kolom model_mobil: pengirim adalah PENUMPANG di mobil yang sedang disetir pemain lain
local PENUMPANG = -1

-- kursi penumpang (0, 1, 2, ...) pertama yang kosong; kursi sopir (-1) tidak pernah dipilih. nil = penuh.
local function kursiKosong(v, kecuali)
  local maks = N.GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS(v) or 0
  for k = 0, maks - 1 do
    local p = N.GET_PED_IN_VEHICLE_SEAT(v, k)
    if p == 0 or p == nil or p == kecuali then return k end
  end
  return nil
end

---------------------------------------------------------------- jalanan kosong
local lastBersih = 0
local function emptyFrame()
  N.SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_RANDOM_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_PARKED_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_PED_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME(0.0, 0.0)
  -- pengganda kepadatan hanya mencegah NPC BARU; mobil yang sudah terlanjur muncul (area baru yang
  -- ter-stream saat kamu berpindah) harus dihapus. Sapu sekitar pemain tiap 2 detik.
  local t = GetGameTimer()
  if t - lastBersih >= 2000 then
    lastBersih = t
    local x, y, z = N.GET_ENTITY_COORDS(N.PLAYER_PED_ID(), true)
    -- JANGAN menyapu kalau ada mobil pribadi di dekat sini: sapuan ini ikut menghapus mobil yang ditinggal pemiliknya
    -- (inilah yang membuat mobil "hilang sendiri" begitu pemain turun). Lalu lintas NPC tetap nol lewat pengganda
    -- kepadatan di atas, jadi sapuan hanya cadangan.
    -- kendaraan dinas (job) juga dilindungi: kalau tidak, dia hilang begitu pemain turun
    local dinasDekat = false
    if JOB and JOB.kendaraanDinas then
      for _, v in ipairs(JOB.kendaraanDinas()) do
        local vx, vy, vz = N.GET_ENTITY_COORDS(v, true)
        if vx and math.sqrt((vx - x) ^ 2 + (vy - y) ^ 2 + (vz - z) ^ 2) < 275.0 then dinasDekat = true; break end
      end
    end
    if not dinasDekat and not (DUNIA and DUNIA.adaDekat and DUNIA.adaDekat(x, y, z, 275.0)) then
      N.CLEAR_AREA_OF_VEHICLES(x, y, z, 250.0, false, false, false, false, false, false)
    end
    N.CLEAR_AREA_OF_PEDS(x, y, z, 250.0, 1)
  end
end

local function emptyOnce()
  local x, y, z = N.GET_ENTITY_COORDS(N.PLAYER_PED_ID(), true)
  N.SET_GARBAGE_TRUCKS(false)
  N.SET_RANDOM_BOATS(false)
  N.SET_RANDOM_TRAINS(false)
  N.SET_CREATE_RANDOM_COPS(false)
  N.SET_ALL_VEHICLE_GENERATORS_ACTIVE(false)      -- mobil parkir dari generator
  N.SET_VEHICLE_POPULATION_BUDGET(0)
  N.SET_PED_POPULATION_BUDGET(0)
  N.DELETE_ALL_TRAINS()
  N.CLEAR_AREA_OF_VEHICLES(x, y, z, 1000.0, false, false, false, false, false, false)
  N.CLEAR_AREA_OF_PEDS(x, y, z, 1000.0, 1)
end

---------------------------------------------------------------- kirim
local function sendState()
  local me = N.PLAYER_PED_ID()
  local ent, vm, rx, ry, rz = me, 0, 0.0, 0.0, 0.0
  if N.IS_PED_IN_ANY_VEHICLE(me, false) then
    local v = N.GET_VEHICLE_PED_IS_IN(me, false)
    if N.GET_PED_IN_VEHICLE_SEAT(v, -1) == me then     -- hanya pengemudi yang mengirim mobil
      ent, vm = v, N.GET_ENTITY_MODEL(v)
      rx, ry, rz = N.GET_ENTITY_ROTATION(v, 2)
    else
      for _, P in pairs(pemain) do
        if exists(P.veh) and v == P.veh then vm = PENUMPANG; break end   -- penumpang di mobil pemain lain: jangan kirim mobil, cukup tanda
      end
    end
  end
  local x, y, z    = N.GET_ENTITY_COORDS(ent, true)
  local vx, vy, vz = N.GET_ENTITY_VELOCITY(ent)
  native.udp_send(string.pack(FMT, MAGIC .. "S", N.GET_ENTITY_MODEL(me),
    x, y, z, N.GET_ENTITY_HEADING(ent), vx, vy, vz, vm, rx, ry, rz))
end

---------------------------------------------------------------- terima
-- daftar panjang dari relay datang dalam beberapa paket "@nomor/total\n<baris>"; gabungkan, kembalikan teks utuh
-- setelah semua potongan masuk (nil kalau belum lengkap atau ada yang hilang)
local function kumpulPotong(huruf, isi)
  local i, t, badan = isi:match("^@(%d+)/(%d+)\n?(.*)$")
  if not i then return isi end                         -- format lama: utuh
  i, t = tonumber(i), tonumber(t)
  if i == 1 or not akum[huruf] then akum[huruf] = {} end
  local a = akum[huruf]
  a[#a + 1] = badan
  if i < t then return nil end
  akum[huruf] = nil
  if #a ~= t then return nil end                       -- ada potongan hilang: tunggu pengiriman berikutnya
  return table.concat(a, "\n")
end

local function receive(now, maxPkt)
  for _ = 1, maxPkt or 32 do
    local d = native.udp_recv()
    if not d then return end
    if d:sub(1, 6) == MAGIC then lastServer = now end   -- balasan apa pun = server hidup
    -- ping server: selisih kirim "L" sampai balasan pertama yang bukan posisi teman
    if pingKirim and d:sub(1, 6) == MAGIC and d:sub(1, 7) ~= MAGIC .. "S" and d:sub(1, 7) ~= MAGIC .. "P" and d:sub(1, 7) ~= MAGIC .. "V" and d:sub(1, 7) ~= MAGIC .. "G" and d:sub(1, 7) ~= MAGIC .. "R" and d:sub(1, 7) ~= MAGIC .. "f" and d:sub(1, 7) ~= MAGIC .. "B" and d:sub(1, 7) ~= MAGIC .. "T" and d:sub(1, 7) ~= MAGIC .. "U" and d:sub(1, 7) ~= MAGIC .. "d" and d:sub(1, 7) ~= MAGIC .. "k" and d:sub(1, 7) ~= MAGIC .. "b" then
      pingMs = now - pingKirim; pingKirim = nil
    end
    local jenis = d:sub(1, 7)
    if jenis == MAGIC .. "A" then ROLEPLAY.admin = d:sub(8, 8) == "1" end      -- dari server.cfg
    if jenis == MAGIC .. "Q" then dikick = true end
    if jenis == MAGIC .. "Y" then lepasPemain(d:sub(8)) end         -- server: pemain itu keluar / di luar jangkauan
    if jenis == MAGIC .. "H" and now - penuhAt > 10000 then penuhAt = now; native.notify("roleplay: server penuh") end
    if jenis == MAGIC .. "V" then                                   -- tampilan karakter pemain lain
      local id, raw = d:sub(8):match("^(%x+) (.*)$")
      if id then ambilPemain(id).skinRaw = raw end
    end
    if jenis == MAGIC .. "G" then                                   -- status gerak pemain lain (pincang / angkat tangan / menunjuk)
      local id, raw = d:sub(8):match("^(%x+) (.*)$")
      if id then ambilPemain(id).gerakRaw = raw end
    end
    local isiDaftar = (jenis == MAGIC .. "B" or jenis == MAGIC .. "P") and kumpulPotong(jenis:sub(7), d:sub(8)) or nil
    if jenis == MAGIC .. "P" and isiDaftar then
      local baru = {}
      for baris in isiDaftar:gmatch("[^\n]+") do
        local id, nama, x, y, z, no = baris:match("^(%x+)|([^|]*)|(%-?[%d%.]+)|(%-?[%d%.]+)|(%-?[%d%.]+)|?(%d*)$")
        if id and tonumber(x) and tonumber(y) and tonumber(z) then
          baru[#baru + 1] = { id = id, nama = nama ~= "" and nama or "Warga", x = tonumber(x), y = tonumber(y), z = tonumber(z), no = tonumber(no) }
        end
      end
      daftarPemain, versiDaftar = baru, versiDaftar + 1
    end
    if jenis == MAGIC .. "B" and isiDaftar then
      local baru = {}
      for baris in isiDaftar:gmatch("[^\n]+") do
        local sendiri = baris:match("^#(%d+)$")
        if sendiri then nomorSaya = tonumber(sendiri) end
        local id, nama, job, duty, ping, no = baris:match("^(%x+)|([^|]*)|(%d+)|([01])|(%-?%d+)|?(%d*)$")
        if id then
          baru[#baru + 1] = { id = id, nama = nama ~= "" and nama or "Warga", job = tonumber(job), duty = duty == "1",
                              ping = tonumber(ping) >= 0 and tonumber(ping) or nil, no = tonumber(no) }
        end
      end
      papanPemain, versiPapan = baru, versiPapan + 1
    end
    if jenis == MAGIC .. "k" then                                   -- kondisi mobil pemain lain (mesin, bodi, tangki): asap / rusak ikut terlihat
      local id, e, b, t = d:sub(8):match("^(%x+) (%d+) (%d+) (%d+)$")
      if id then ambilPemain(id).kond = { e = tonumber(e) + 0.0, b = tonumber(b) + 0.0, t = tonumber(t) + 0.0 } end
    end
    if jenis == MAGIC .. "d" and PVP and PVP.terima then            -- aku kena damage dari pemain lain
      local atk, jn, a, b, c = d:sub(8):match("^(%x+) ([pv]) (%d+) (%d+) (%d+)$")
      if atk then
        local ok, e = pcall(PVP.terima, atk, jn, tonumber(a), tonumber(b), tonumber(c))
        if not ok then log("roleplay: PVP.terima error: " .. tostring(e)) end
      end
    end
    if jenis == MAGIC .. "U" then                                   -- snapshot mobil pribadi di sekitar (mobil_dunia.lua)
      local isiMobil = kumpulPotong("U", d:sub(8))
      if isiMobil and DUNIA and DUNIA.snapshot then
        local ok, e = pcall(DUNIA.snapshot, isiMobil)
        if not ok then log("roleplay: DUNIA.snapshot error: " .. tostring(e)) end
      end
    end
    if jenis == MAGIC .. "b" and INVENTORY and INVENTORY.bagasiPaket then            -- bagasi kendaraan: balasan / dorongan dari relay
      local ok, e = pcall(INVENTORY.bagasiPaket, d:sub(8))
      if not ok then log("roleplay: INVENTORY.bagasiPaket error: " .. tostring(e)) end
    end
    if jenis == MAGIC .. "C" and ROLEPLAY.perintah then ROLEPLAY.perintah(d:sub(8)) end
    if jenis == MAGIC .. "T" and OBROLAN and OBROLAN.terima then OBROLAN.terima(d:sub(8)) end   -- bisik / iklan dari pemain lain
    if jenis == MAGIC .. "J" and JOB and JOB.pesan then             -- pesan job: "<id pengirim> <pesan>"
      local dari, isi = d:sub(8):match("^(%x+) (.*)$")
      if dari then
        balasKe = dari                                              -- balasan otomatis ke pengirimnya
        local ok, e = pcall(JOB.pesan, isi, dari)
        balasKe = nil
        if not ok then log("roleplay: JOB.pesan error: " .. tostring(e)) end
      end
    end
    if jenis == MAGIC .. "R" and RESOURCE and RESOURCE.paket then RESOURCE.paket(d:sub(8)) end   -- potongan resource server
    if jenis == MAGIC .. "f" and UNDUH_DLC and UNDUH_DLC.paket then UNDUH_DLC.paket(d:sub(8)) end   -- potongan file DLC dari server
    if #d == SIZE_IN and d:sub(1, 7) == MAGIC .. "S" then
      local _, id, m, x, y, z, h, vx, vy, vz, vm, rx, ry, rz = string.unpack(FMT_IN, d)
      local P = ambilPemain(id)
      if not P.remote then log("roleplay: pemain terlihat " .. id) end
      P.remote = { id=id, model=m, x=x, y=y, z=z, h=h, vx=vx, vy=vy, vz=vz, veh=vm, rx=rx, ry=ry, rz=rz, at=now }
      P.lastRecv, P.pergi = now, nil
    end
  end
end

---------------------------------------------------------------- karakter roleplay
local MODEL_PRIA   = native.joaat("mp_m_freemode_01")
local MODEL_WANITA = native.joaat("mp_f_freemode_01")
local BANDARA = { x = -1037.7, y = -2737.8, z = 20.17, h = 328.0 }   -- depan terminal LSIA

local function signed(h) return h >= 0x80000000 and h - 0x100000000 or h end

-- ped freemode wajib diberi head blend, kalau tidak wajahnya rusak
local function dressFreemode(p, model)
  N.SET_PED_DEFAULT_COMPONENT_VARIATION(p)
  if signed(model & 0xFFFFFFFF) == signed(MODEL_PRIA) then
    N.SET_PED_HEAD_BLEND_DATA(p, 0, 0, 0, 0, 0, 0, 0.0, 0.0, 0.0, false)
  elseif signed(model & 0xFFFFFFFF) == signed(MODEL_WANITA) then
    N.SET_PED_HEAD_BLEND_DATA(p, 21, 21, 0, 21, 21, 0, 0.0, 0.0, 0.0, false)
  end
end

---------------------------------------------------------------- tampilkan teman
local function updateSatu(now, P, dekat)
  local r = P.remote
  if now - P.lastRecv > LOST_MS then
    temanKeluar(P.id)
    return
  end

  -- pemain pause / buka map: kirimannya berhenti. Tahan dia di tempat, jangan hilang dan jangan meluncur.
  if now - P.lastRecv > FREEZE_MS then
    if not P.frozen then
      P.frozen = true
      if exists(P.veh) then
        N.SET_ENTITY_VELOCITY(P.veh, 0.0, 0.0, 0.0)
        N.FREEZE_ENTITY_POSITION(P.veh, true)
      elseif exists(P.ped) then
        N.CLEAR_PED_TASKS(P.ped)
        N.FREEZE_ENTITY_POSITION(P.ped, true)
      end
    end
    return
  elseif P.frozen then                        -- data masuk lagi: lepas
    P.frozen = false
    if exists(P.veh) then N.FREEZE_ENTITY_POSITION(P.veh, false) end
    if exists(P.ped) then N.FREEZE_ENTITY_POSITION(P.ped, false) end
  end

  -- perkirakan posisi sekarang dari kecepatan (maks 0,25 detik ke depan)
  local age = math.min(now - r.at, 250) / 1000.0
  local tx, ty, tz = r.x + r.vx*age, r.y + r.vy*age, r.z + r.vz*age

  if P.ped and (not exists(P.ped) or P.pedModel ~= r.model) then dropPed(P) end
  if not P.ped then
    if not loaded(r.model) then return end
    local p = N.CREATE_PED(26, r.model, tx, ty, tz, r.h, false, false)
    if not p or p == 0 then return end
    P.ped, P.pedModel = p, r.model
    if PVP and PVP.lindungiPed then PVP.lindungiPed(P.ped) else protect(P.ped) end     -- pvp.lua: bisa dilukai pemain lain
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(P.ped, true)
    dressFreemode(P.ped, r.model)
    -- tidak ada blip (ikon merah) untuk pemain lain
    N.SET_MODEL_AS_NO_LONGER_NEEDED(r.model)
  end

  -- pasang baju/wajah pemain itu sesuai datanya (ulang kalau datanya berubah atau ped dibuat ulang)
  if exists(P.ped) and P.skinRaw and P.skinTerapan ~= P.skinRaw and terapkanSkinTeman then
    local ok = pcall(terapkanSkinTeman, P.ped, P.pedModel, P.skinRaw)
    P.skinTerapan = P.skinRaw                  -- sukses atau data rusak: jangan diulang tiap frame
    if not ok then log("roleplay: tampilan pemain gagal dipasang") end
  end

  if P.veh and (not exists(P.veh) or P.vehModel ~= r.veh) then dropVeh(P) end
  if dekat and CARRY and CARRY.temanDigendong and CARRY.temanDigendong() then return end   -- sedang kugendong: posisinya diatur carry.lua

  -- penumpang: dudukkan di kursi penumpang mobil yang dia naiki (mobil yang kusetir, atau mobil pemain lain di dekatnya)
  if r.veh == PENUMPANG then
    local me = N.PLAYER_PED_ID()
    local tujuan
    if N.IS_PED_IN_ANY_VEHICLE(me, false) then
      local mv = N.GET_VEHICLE_PED_IS_IN(me, false)
      local mx, my, mz = N.GET_ENTITY_COORDS(mv, true)
      if dist(mx, my, mz, r.x, r.y, r.z) < 12.0 then tujuan = mv end
    end
    if not tujuan then
      local terbaik = 12.0
      for _, Q in pairs(pemain) do
        if Q ~= P and Q.veh and exists(Q.veh) then
          local qx, qy, qz = N.GET_ENTITY_COORDS(Q.veh, true)
          local dd = dist(qx, qy, qz, r.x, r.y, r.z)
          if dd < terbaik then terbaik, tujuan = dd, Q.veh end
        end
      end
    end
    if tujuan then
      if N.GET_VEHICLE_PED_IS_IN(P.ped, false) ~= tujuan then
        local k = kursiKosong(tujuan, P.ped)
        if k then N.SET_PED_INTO_VEHICLE(P.ped, tujuan, k) end
      end
      return
    end
  end

  if r.veh > 0 then
    if not P.veh then
      if not loaded(r.veh) then return end
      local v = N.CREATE_VEHICLE(r.veh, tx, ty, tz, r.h, false, false, false)
      if not v or v == 0 then return end
      P.veh, P.vehModel = v, r.veh
      if PVP and PVP.lindungiMobil then PVP.lindungiMobil(P.veh) else protect(P.veh) end   -- pvp.lua: bisa rusak karena tembakan
      N.SET_MODEL_AS_NO_LONGER_NEEDED(r.veh)
    end

    -- sopir tidak boleh direbut: pemain yang menyusul otomatis duduk di kursi penumpang
    local me = N.PLAYER_PED_ID()
    N.SET_PED_CAN_BE_DRAGGED_OUT(P.ped, false)
    N.SET_PED_STAY_IN_VEHICLE_WHEN_JACKED(P.ped, true)
    if N.GET_PED_IN_VEHICLE_SEAT(P.veh, -1) == me then        -- terlanjur duduk di kursi sopir: pindah
      local k = kursiKosong(P.veh, P.ped)
      if k then N.SET_PED_INTO_VEHICLE(me, P.veh, k) end
    elseif N.GET_VEHICLE_PED_IS_TRYING_TO_ENTER(me) == P.veh  -- baru menuju pintu sopir: belokkan ke kursi penumpang
       and N.GET_SEAT_PED_IS_TRYING_TO_ENTER(me) == -1
       and now - P.lastSeatTask > 500 then
      local k = kursiKosong(P.veh, P.ped)
      if k then
        P.lastSeatTask = now
        N.TASK_ENTER_VEHICLE(me, P.veh, 10000, k, 1.0, 1, 0)
      end
    end
    if N.GET_PED_IN_VEHICLE_SEAT(P.veh, -1) ~= P.ped then N.SET_PED_INTO_VEHICLE(P.ped, P.veh, -1) end
    local x, y, z = N.GET_ENTITY_COORDS(P.veh, true)
    local k = dist(x, y, z, tx, ty, tz) > 8.0 and 1.0 or 0.25
    N.SET_ENTITY_COORDS_NO_OFFSET(P.veh, x+(tx-x)*k, y+(ty-y)*k, z+(tz-z)*k, false, false, false)
    N.SET_ENTITY_ROTATION(P.veh, r.rx, r.ry, r.rz, 2, true)
    N.SET_ENTITY_VELOCITY(P.veh, r.vx, r.vy, r.vz)
    return
  end

  local x, y, z = N.GET_ENTITY_COORDS(P.ped, true)
  local err = dist(x, y, z, tx, ty, tz)
  local speed = math.sqrt(r.vx^2 + r.vy^2)
  if err > 4.0 or N.IS_PED_IN_ANY_VEHICLE(P.ped, false) then
    if N.IS_PED_IN_ANY_VEHICLE(P.ped, false) then N.CLEAR_PED_TASKS_IMMEDIATELY(P.ped) else N.CLEAR_PED_TASKS(P.ped) end
    N.SET_ENTITY_COORDS_NO_OFFSET(P.ped, tx, ty, tz, false, false, false)
  elseif speed > 0.3 then
    if now - P.lastTask > 250 then          -- jalan/lari dengan animasi
      P.lastTask = now
      local gait = speed < 2.2 and 1.0 or (speed < 4.5 and 2.0 or 3.0)
      N.TASK_GO_STRAIGHT_TO_COORD(P.ped, r.x + r.vx*0.6, r.y + r.vy*0.6, r.z, gait, 1000, r.h, 0.1)
    end
  else
    if err > 0.4 then N.SET_ENTITY_COORDS_NO_OFFSET(P.ped, tx, ty, tz, false, false, false) end
    if now - P.lastTask > 250 then N.SET_ENTITY_HEADING(P.ped, r.h) end
  end
end

-- semua pemain lain: pilih yang terdekat, batasi jumlah ped yang dibuat, lalu perbarui satu per satu
local function updateRemote(now)
  local mx, my, mz = N.GET_ENTITY_COORDS(N.PLAYER_PED_ID(), true)
  local daftar = {}
  for id, P in pairs(pemain) do
    if P.remote then
      P.jarak = dist(mx, my, mz, P.remote.x, P.remote.y, P.remote.z)
      daftar[#daftar + 1] = P
    elseif P.pergi and now - P.pergi > 120000 then
      pemain[id] = nil                         -- sudah lama pergi: lupakan
    end
  end
  table.sort(daftar, function(a, b) return a.jarak < b.jarak end)

  -- pemain terdekat; tidak berpindah-pindah kalau selisih kecil, dan terkunci selama gendong
  local kunci = CARRY and CARRY.sedang and CARRY.sedang() and terdekat and terdekat.remote
  if not kunci then
    local calon = daftar[1]
    if not (terdekat and terdekat.remote and (not calon or terdekat.jarak <= calon.jarak + 2.0)) then terdekat = calon end
  end

  for i, P in ipairs(daftar) do
    if i <= MAKS_TAMPIL or P == terdekat then
      updateSatu(now, P, P == terdekat)
      if PVP and PVP.perbarui then
        local ok, e = pcall(PVP.perbarui, now, P)
        if not ok then log("roleplay: PVP.perbarui error: " .. tostring(e)) end
      end
    elseif P.ped or P.veh then
      dropPed(P); dropVeh(P)                   -- terlalu banyak orang: yang paling jauh tidak digambar
    end
  end
end

---------------------------------------------------------------- layar pilihan mode
local function text(str, x, y, scale, shade)
  N.SET_TEXT_FONT(4)
  N.SET_TEXT_SCALE(scale, scale)
  N.SET_TEXT_COLOUR(shade, shade, shade, 255)
  N.SET_TEXT_CENTRE(true)
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(str)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x, y)
end

-- tombol di bar bawah, bergaya loading screen GTA Online
local function button(x, w, label, on)
  local bg, fg = on and 240 or 25, on and 10 or 230
  N.SET_SCRIPT_GFX_DRAW_ORDER(7)
  N.DRAW_RECT(x, 0.945, w, 0.045, bg, bg, bg, 235)
  N.SET_SCRIPT_GFX_DRAW_ORDER(7)
  text(label, x, 0.929, 0.42, fg)
end

-- tampil sejak script pertama jalan (termasuk saat loading screen masih ada);
-- return true kalau Roleplay
local function chooseMode()
  local sel, readyAt, seenLoading = 2, nil, false
  while true do
    local loading = N.GET_IS_LOADING_SCREEN_ACTIVE()
    if loading and not seenLoading then seenLoading = true; log("roleplay: menu digambar saat loading screen") end
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    N.HIDE_HUD_AND_RADAR_THIS_FRAME()
    if not loading then
      if not readyAt then
        readyAt = GetGameTimer()
        log("roleplay: loading selesai, menunggu pilihan")
        N.FREEZE_ENTITY_POSITION(N.PLAYER_PED_ID(), true)
      end
    end
    button(0.805, 0.11, "ROLEPLAY", sel == 1)
    button(0.920, 0.11, "STORY MODE", sel == 2)
    if N.IS_DISABLED_CONTROL_JUST_PRESSED(0, 174) then sel = 1 end
    if N.IS_DISABLED_CONTROL_JUST_PRESSED(0, 175) then sel = 2 end
    if N.IS_DISABLED_CONTROL_JUST_PRESSED(0, 201) and (loading or (readyAt and GetGameTimer() - readyAt > 800)) then break end
    Wait(0)
  end
  -- kalau dipilih saat loading, tunggu loading selesai dulu
  while N.GET_IS_LOADING_SCREEN_ACTIVE() do Wait(0) end
  N.FREEZE_ENTITY_POSITION(N.PLAYER_PED_ID(), false)
  log("roleplay: dipilih " .. (sel == 1 and "Roleplay" or "Story Mode"))
  return sel == 1
end

local function chooseGender()
  local sel, opened = 1, GetGameTimer()
  while true do
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    N.HIDE_HUD_AND_RADAR_THIS_FRAME()
    button(0.805, 0.11, "LAKI-LAKI", sel == 1)
    button(0.920, 0.11, "PEREMPUAN", sel == 2)
    if N.IS_DISABLED_CONTROL_JUST_PRESSED(0, 174) then sel = 1 end
    if N.IS_DISABLED_CONTROL_JUST_PRESSED(0, 175) then sel = 2 end
    if GetGameTimer() - opened > 500 and N.IS_DISABLED_CONTROL_JUST_PRESSED(0, 201) then break end
    Wait(0)
  end
  return sel == 1 and MODEL_PRIA or MODEL_WANITA
end

---------------------------------------------------------------- lokasi terakhir
local FILE_POS  = "mabar_pos"
local SIMPAN_MS = 2000    -- simpan posisi tiap 2 detik
local posTersimpan        -- isi file terakhir, supaya tidak menulis ulang kalau diam

local function savePos()
  local me = N.PLAYER_PED_ID()
  if N.IS_ENTITY_DEAD(me) or N.IS_SCREEN_FADED_OUT() then return end
  if KEMATIAN and KEMATIAN.sekarat then return end     -- jangan simpan posisi saat sekarat
  local ent = me
  if N.IS_PED_IN_ANY_VEHICLE(me, false) then ent = N.GET_VEHICLE_PED_IS_IN(me, false) end
  -- jangan simpan posisi di udara, nanti pemain muncul lalu jatuh
  if N.IS_ENTITY_IN_AIR(ent) or N.IS_PED_FALLING(me) then return end
  local x, y, z = N.GET_ENTITY_COORDS(me, true)
  local data = string.format("%.2f %.2f %.2f %.1f", x, y, z, N.GET_ENTITY_HEADING(me))
  if data ~= posTersimpan and native.writefile(FILE_POS, data) then posTersimpan = data end
end

-- return nil kalau belum pernah disimpan atau file rusak
local function loadPos()
  local d = native.readfile(FILE_POS)
  if not d then return nil end
  local x, y, z, h = d:match("^(%S+) (%S+) (%S+) (%S+)$")
  x, y, z, h = tonumber(x), tonumber(y), tonumber(z), tonumber(h)
  if not (x and y and z and h) then return nil end
  return { x = x, y = y, z = z, h = h }
end

local function spawnRoleplay(model, pos, tunda)
  N.DO_SCREEN_FADE_OUT(500)
  Wait(600)
  N.REQUEST_MODEL(model)
  local t = GetGameTimer()
  while not N.HAS_MODEL_LOADED(model) and GetGameTimer() - t < 10000 do Wait(0) end
  if N.HAS_MODEL_LOADED(model) then
    N.SET_PLAYER_MODEL(N.PLAYER_ID(), model)
    Wait(0)
    dressFreemode(N.PLAYER_PED_ID(), model)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  else
    log("roleplay: model karakter gagal dimuat")
  end

  local me = N.PLAYER_PED_ID()
  N.FREEZE_ENTITY_POSITION(me, true)
  local p = pos or BANDARA
  N.SET_ENTITY_COORDS_NO_OFFSET(me, p.x, p.y, p.z, false, false, false)
  N.SET_ENTITY_HEADING(me, p.h)
  t = GetGameTimer()
  repeat
    N.REQUEST_COLLISION_AT_COORD(p.x, p.y, p.z)
    Wait(0)
  until (GetGameTimer() - t > 1000 and N.HAS_COLLISION_LOADED_AROUND_ENTITY(me))
        or GetGameTimer() - t > 8000
  N.FREEZE_ENTITY_POSITION(me, false)
  if not tunda then N.DO_SCREEN_FADE_IN(800) end   -- tunda = layar tetap hitam sampai karakter selesai dipasang
  log(pos and "roleplay: spawn di lokasi terakhir" or "roleplay: spawn di bandara")
end

---------------------------------------------------------------- bersihkan isi story mode
-- ikon toko yang tetap tampil: pakaian, pangkas rambut, tato, senjata, topeng
-- (Los Santos Customs, sprite 72, dihapus dari peta: tidak ada di daftar ini sehingga ikut disembunyikan hideBlips)
-- (ikon minimarket bawaan GTA, sprite 52, dihapus: yang tampil hanya Warung Umum buatan job.lua, yang masuk BLIP_AMAN)
local TOKO = { [71]=true, [73]=true, [75]=true, [110]=true, [362]=true }
local BIARKAN = { [4]=true, [6]=true, [8]=true }      -- utara, pemain, waypoint
local SCRIPT_STORY = { "mission_triggerer_a", "mission_triggerer_b", "mission_triggerer_c",
  "mission_triggerer_d", "savegame_bed", "autosave_controller" }
local KONTROL_WHEEL = { 12, 13, 14, 15, 16, 17, 37, 99, 100,   -- weapon wheel dan ganti senjata
                        81, 82, 83, 84, 85 }                  -- radio: wheel, stasiun, lagu
local SCRIPT_INTERAKSI = { "am_pi_menu", "pi_menu", "interaction_menu" }
local function hideBlips()
  for sprite = 1, 850 do
    if not TOKO[sprite] and not BIARKAN[sprite] then
      local b = N.GET_FIRST_BLIP_INFO_ID(sprite)
      local n = 0
      while b and b ~= 0 and N.DOES_BLIP_EXIST(b) and n < 200 do
        if b ~= friendBlip and not BLIP_AMAN[b] then N.SET_BLIP_DISPLAY(b, 0) end
        b, n = N.GET_NEXT_BLIP_INFO_ID(sprite), n + 1
      end
    end
  end
end

---------------------------------------------------------------- pintu toko selalu terbuka
local PINTU_TOKO = {
  -- minimarket dan toko minuman
  "v_ilev_247door", "v_ilev_247door_r", "v_ilev_gasdoor", "v_ilev_gasdoor_r", "v_ilev_ml_door1",
  -- toko baju
  "v_ilev_clothmiddoor", "v_ilev_ch_glassdoor", "v_ilev_cs_door", "v_ilev_cs_door01", "v_ilev_cs_door01_r",
  "v_ilev_ch_glassdoor_r", "v_ilev_clothhighdoor", "v_ilev_clothlowdoor",
  -- pangkas rambut dan tato
  "v_ilev_bs_door", "v_ilev_hd_door_l", "v_ilev_hd_door_r", "v_ilev_ta_door", "v_ilev_ta_tatdoor",
  -- toko senjata
  "v_ilev_gc_door03", "v_ilev_gc_door04",
  -- bengkel
  "prop_com_ls_door_01", "v_ilev_carmod3door", "prop_id2_11_gdoor", "v_ilev_spraydoor", "lr_prop_supermod_door_01",
  -- car dealer (Premium Deluxe Motorsport): pintu depan kiri dan kanan
  "v_ilev_csr_door_l", "v_ilev_csr_door_r",
}

-- Pintu MLO buatan sendiri (car dealer dll.) memakai nama model yang tidak ada di daftar atas.
-- Dua cara supaya tetap terbuka:
--   1) PINTU_KUSTOM: tambahkan nama model atau angka hash pintunya (lihat baris "[pintu]" di log saat berdiri di depan pintu).
--   2) Otomatis: di dalam AREA_PINTU_AUTO, benda yang sedang dihadap pemain (sinar 3 m ke depan) dibuka kuncinya
--      walau namanya tidak diketahui. Model, koordinat, dan hash-nya dicatat di log sekali per pintu.
local PINTU_KUSTOM = {
  -- "nama_model_pintu", 123456789,
}
local AREA_PINTU_AUTO = {            -- { x, y, z, radius meter }
  { -33.7, -1102.0, 25.4, 80.0 },    -- car dealer (sama dengan vehicleshop.lua: ShopEntering)
}
local function truthy_ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local pintuTercatat = {}
local ptrPHit, ptrPAkhir, ptrPNormal, ptrPEnt

local function dalamAreaPintu(x, y, z)
  for _, a in ipairs(AREA_PINTU_AUTO) do
    local dx, dy, dz = x - a[1], y - a[2], z - a[3]
    if dx * dx + dy * dy + dz * dz <= a[4] * a[4] then return true end
  end
  return false
end

local function bukaPintuDihadap(ped, x, y, z)
  if not dalamAreaPintu(x, y, z) then return end
  local ok, err = pcall(function()
    if not ptrPHit then
      ptrPHit, ptrPAkhir, ptrPNormal, ptrPEnt = native.alloc(8), native.alloc(16), native.alloc(16), native.alloc(8)
    end
    native.poke(ptrPHit, "i32", 0)
    native.poke(ptrPEnt, "i32", 0)
    local x2, y2, z2 = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(ped, 0.0, 3.0, 0.3)
    local ray = N.START_SHAPE_TEST_CAPSULE(x, y, z + 0.3, x2, y2, z2, 0.6, 16, ped, 7)
    N.GET_SHAPE_TEST_RESULT(ray, ptrPHit, ptrPAkhir, ptrPNormal, ptrPEnt)
    if native.peek(ptrPHit, "i32") == 0 then return end
    local ent = native.peek(ptrPEnt, "i32")
    if not ent or ent == 0 or not truthy_ya(N.IS_ENTITY_AN_OBJECT(ent)) then return end
    local model = N.GET_ENTITY_MODEL(ent)
    local ex, ey, ez = N.GET_ENTITY_COORDS(ent, true)
    N.SET_STATE_OF_CLOSEST_DOOR_OF_TYPE(model, ex, ey, ez, false, 0.0, false)
    if not pintuTercatat[model] then
      pintuTercatat[model] = true
      log(string.format("[pintu] dibuka otomatis: model=%d (0x%08X) di %.2f %.2f %.2f", model, model & 0xFFFFFFFF, ex, ey, ez))
    end
  end)
  if not ok and not pintuTercatat.galat then pintuTercatat.galat = true; log("[pintu] galat: " .. tostring(err)) end
end

local function unlockShops()
  local ped = N.PLAYER_PED_ID()
  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  for _, name in ipairs(PINTU_TOKO) do
    -- membuka kunci pintu jenis ini yang paling dekat dengan pemain
    N.SET_STATE_OF_CLOSEST_DOOR_OF_TYPE(native.joaat(name), x, y, z, false, 0.0, false)
  end
  for _, m in ipairs(PINTU_KUSTOM) do
    N.SET_STATE_OF_CLOSEST_DOOR_OF_TYPE(type(m) == "number" and m or native.joaat(m), x, y, z, false, 0.0, false)
  end
  bukaPintuDihadap(ped, x, y, z)
end

-- Trackpad ditahan = push-to-talk (native.ptt, dibaca langsung dari pad oleh mic.c). Selama ditahan dan 0,6 detik
-- sesudahnya, interaction menu dijaga ketat: skripnya dimatikan TIAP FRAME (biasanya tiap 100 ms), kontrolnya
-- dimatikan, dan kalau menu tetap sempat terbuka (menu pause yang tadinya tidak aktif) langsung ditutup.
local pttAktif, pttSampai, pauseAwal, pttLog = false, 0, false, false
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end

local function penjagaTrackpad()
  local t = GetGameTimer()
  local tekan = native.ptt and native.ptt() and true or false
  if tekan then
    if not pttAktif then pauseAwal = ya(N.IS_PAUSE_MENU_ACTIVE()); pttLog = false end
    pttAktif, pttSampai = true, t + 600
  elseif pttAktif and t > pttSampai then
    pttAktif = false
  end
  if not pttAktif then return end
  for _, name in ipairs(SCRIPT_INTERAKSI) do N.TERMINATE_ALL_SCRIPTS_WITH_THIS_NAME(name) end
  for g = 0, 2 do
    N.DISABLE_CONTROL_ACTION(g, 244, true)
    N.DISABLE_CONTROL_ACTION(g, 217, true)
    N.DISABLE_CONTROL_ACTION(g, 218, true)
  end
  if not pauseAwal and ya(N.IS_PAUSE_MENU_ACTIVE()) then
    if not pttLog then
      pttLog = true
      log("roleplay: menu terbuka saat trackpad ditahan (versi " .. tostring(N.GET_CURRENT_FRONTEND_MENU_VERSION()) .. "), ditutup")
    end
    N.SET_FRONTEND_ACTIVE(false)
  end
end

---------------------------------------------------------------- ATM dan beli di warung bawaan GTA: dimatikan
-- Uang dan belanja hanya lewat sistem job.lua (Warung Umum, Pedagang). Tiga lapis supaya tetap mati walau satu lapis meleset:
--   1) skrip bawaan ATM dihentikan terus-menerus (nama di SCRIPT_ATM_TOKO; tambahkan di sini kalau di game masih ada yang jalan)
--   2) tombol aksi (38, 51, 52) dimatikan saat berdiri dekat ATM (prop ATM) atau dekat minimarket bawaan
--   3) ikon minimarket bawaan disembunyikan (lihat TOKO di atas)
-- Pengganti ATM: bank.lua (ATM dan loket bank dari resource new_banking). Pengganti belanja: Warung Umum di job.lua.
-- Toko pakaian, pangkas rambut, tato, senjata, dan bengkel TIDAK ikut dimatikan.
local SCRIPT_ATM_TOKO = { "atm_trigger" }
local SCRIPT_DIAGNOSA = { "atm_trigger", "shop_controller", "clothes_shop_sp", "clothes_shop_mp", "gunclub_shop", "carmod_shop" }
local MODEL_ATM = { "prop_atm_01", "prop_atm_02", "prop_atm_03", "prop_fleeca_atm" }
local KONTROL_ATM_TOKO = { 38, 51, 52, 175, 190 }   -- 175/190 = D-pad kanan (prompt beli toko bawaan). job.lua membaca IS_DISABLED_CONTROL_*, jadi Warung Umum tetap jalan
local RADIUS_ATM, RADIUS_TOKO = 2.2, 10.0
local TOKO_BAWAAN = {   -- minimarket 24/7, LTD, dan Rob's Liquor: { x, y, z }
  { 25.7, -1347.3, 29.5 }, { -47.0, -1757.5, 29.4 }, { -707.4, -914.3, 19.2 }, { 373.9, 326.9, 103.6 },
  { -1820.5, 792.5, 138.1 }, { -3038.9, 585.9, 7.9 }, { -3241.9, 1001.5, 12.8 }, { 547.4, 2671.7, 42.2 },
  { 1961.5, 3740.7, 32.3 }, { 2678.9, 3280.7, 55.2 }, { 1729.2, 6414.1, 35.0 }, { 1163.4, -323.8, 69.2 },
  { -1222.9, -907.2, 12.3 }, { -1487.5, -379.1, 40.2 }, { -2967.0, 391.5, 15.0 }, { 1135.8, -982.3, 46.4 },
}

local function matikanAtmToko()
  CreateThread(function()                  -- diagnosa sekali: skrip bawaan mana yang sedang jalan (lihat log)
    local ada = {}
    for _, name in ipairs(SCRIPT_DIAGNOSA) do
      local n = N.GET_NUMBER_OF_THREADS_RUNNING_THE_SCRIPT_WITH_THIS_HASH(native.joaat(name))
      if type(n) == "number" and n > 0 then ada[#ada + 1] = name .. "x" .. n end
    end
    log("roleplay: skrip bawaan yang jalan: " .. (#ada > 0 and table.concat(ada, ", ") or "(tidak ada dari daftar)"))
  end)
  CreateThread(function()
    local hashAtm = {}
    for i, nama in ipairs(MODEL_ATM) do hashAtm[i] = native.joaat(nama) end
    local dekat, cek = false, 0
    while aktif do
      local now = GetGameTimer()
      if now - cek >= 250 then
        cek = now
        for _, name in ipairs(SCRIPT_ATM_TOKO) do N.TERMINATE_ALL_SCRIPTS_WITH_THIS_NAME(name) end
        local x, y, z = N.GET_ENTITY_COORDS(N.PLAYER_PED_ID(), true)
        dekat = false
        for _, h in ipairs(hashAtm) do
          local o = N.GET_CLOSEST_OBJECT_OF_TYPE(x, y, z, RADIUS_ATM, h, false, false, false)
          if o and o ~= 0 then dekat = true; break end
        end
        if not dekat then
          for _, t in ipairs(TOKO_BAWAAN) do
            local dx, dy = x - t[1], y - t[2]
            if dx * dx + dy * dy < RADIUS_TOKO * RADIUS_TOKO then dekat = true; break end
          end
        end
      end
      if dekat then
        for _, c in ipairs(KONTROL_ATM_TOKO) do N.DISABLE_CONTROL_ACTION(0, c, true) end
        N.CLEAR_HELP(true)                                  -- hapus tulisan "tekan D-pad kanan" dari toko bawaan
      end
      Wait(0)
    end
  end)
end

local function disableStory()
  matikanAtmToko()
  CreateThread(function() while aktif do unlockShops(); Wait(500) end end)
  CreateThread(function()                  -- misi, tidur/save di rumah, autosave
    while aktif do
      for _, name in ipairs(SCRIPT_STORY) do N.TERMINATE_ALL_SCRIPTS_WITH_THIS_NAME(name) end
      N.SET_RANDOM_EVENT_FLAG(false)
      hideBlips()
      Wait(2000)
    end
  end)
  CreateThread(function()                  -- skrip interaction menu dihentikan terus-menerus
    while aktif do
      for _, name in ipairs(SCRIPT_INTERAKSI) do N.TERMINATE_ALL_SCRIPTS_WITH_THIS_NAME(name) end
      Wait(100)
    end
  end)
  CreateThread(function()                  -- ganti karakter dan HP (quick save) dimatikan
    while aktif do
      N.DISABLE_CONTROL_ACTION(0, 19, true)
      N.DISABLE_CONTROL_ACTION(0, 27, true)
      -- wheel senjata dan wheel radio dimatikan
      for _, c in ipairs(KONTROL_WHEEL) do N.DISABLE_CONTROL_ACTION(0, c, true) end
      N.HIDE_HUD_COMPONENT_THIS_FRAME(19)      -- wheel senjata
      N.HIDE_HUD_COMPONENT_THIS_FRAME(20)
      N.HIDE_HUD_COMPONENT_THIS_FRAME(2)       -- ikon senjata + tulisan peluru bawaan GTA V (pojok kanan atas)
      N.DISPLAY_AMMO_THIS_FRAME(false)
      N.SET_USER_RADIO_CONTROL_ENABLED(false)  -- wheel dan tombol ganti radio
      -- interaction menu (trackpad, tap maupun tahan): matikan di semua grup input
      for g = 0, 2 do
        N.DISABLE_CONTROL_ACTION(g, 244, true)
        N.DISABLE_CONTROL_ACTION(g, 217, true)
        N.DISABLE_CONTROL_ACTION(g, 218, true)
      end
      penjagaTrackpad()
      Wait(0)
    end
  end)
end

---------------------------------------------------------------- menu skin (gaya esx_skin)

-- { kunci, label, default, min, maks (angka/fungsi), jarak kamera, tinggi kamera }
local function last(n) return function() return math.max(n() - 1, 0) end end
local function drawables(c) return last(function() return N.GET_NUMBER_OF_PED_DRAWABLE_VARIATIONS(N.PLAYER_PED_ID(), c) end) end
local function propmax(c) return last(function() return N.GET_NUMBER_OF_PED_PROP_DRAWABLE_VARIATIONS(N.PLAYER_PED_ID(), c) end) end
local function textures(c, key) return function(v)
  return math.max(N.GET_NUMBER_OF_PED_TEXTURE_VARIATIONS(N.PLAYER_PED_ID(), c, v[key]) - 1, 0) end end

local ITEMS = {
  {"face",      "Wajah ibu",          0, 0, 45, 0.7, 0.65},
  {"face2",     "Wajah ayah",         0, 0, 45, 0.7, 0.65},
  {"mix",       "Kemiripan ayah %",  50, 0, 100, 0.7, 0.65},
  {"skin",      "Warna kulit",        0, 0, 45, 0.7, 0.65},
  {"hair_1",    "Rambut",             0, 0, drawables(2), 0.7, 0.65},
  {"hair_2",    "Variasi rambut",     0, 0, textures(2, "hair_1"), 0.7, 0.65},
  {"hair_c1",   "Warna rambut",       0, 0, 63, 0.7, 0.65},
  {"hair_c2",   "Highlight rambut",   0, 0, 63, 0.7, 0.65},
  {"eye",       "Warna mata",         0, 0, 31, 0.5, 0.68},
  {"brow",      "Alis",               0, 0, 33, 0.6, 0.68},
  {"beard",     "Jenggot (-1 = tanpa)", -1, -1, 28, 0.6, 0.65},
  {"age",       "Kerutan (-1 = tanpa)", -1, -1, 14, 0.6, 0.65},
  {"lipstick",  "Lipstik (-1 = tanpa)", -1, -1, 9, 0.6, 0.63},
  {"tshirt_1",  "Kaus dalam",        15, 0, drawables(8), 1.2, 0.25},
  {"tshirt_2",  "Warna kaus",         0, 0, textures(8, "tshirt_1"), 1.2, 0.25},
  {"torso_1",   "Baju / jaket",       0, 0, drawables(11), 1.2, 0.25},
  {"torso_2",   "Warna baju",         0, 0, textures(11, "torso_1"), 1.2, 0.25},
  {"arms",      "Lengan",             0, 0, drawables(3), 1.2, 0.25},
  {"pants_1",   "Celana",             0, 0, drawables(4), 1.3, -0.4},
  {"pants_2",   "Warna celana",       0, 0, textures(4, "pants_1"), 1.3, -0.4},
  {"shoes_1",   "Sepatu",             0, 0, drawables(6), 1.0, -0.8},
  {"shoes_2",   "Warna sepatu",       0, 0, textures(6, "shoes_1"), 1.0, -0.8},
  {"mask_1",    "Topeng",             0, 0, drawables(1), 0.8, 0.65},
  {"bags_1",    "Tas",                0, 0, drawables(5), 1.6, 0.1},
  {"chain_1",   "Kalung / dasi",      0, 0, drawables(7), 1.0, 0.4},
  {"helmet_1",  "Topi (-1 = tanpa)", -1, -1, propmax(0), 0.8, 0.7},
  {"glasses_1", "Kacamata (-1 = tanpa)", -1, -1, propmax(1), 0.6, 0.68},
}

local function defaults()
  local v = {}
  for _, it in ipairs(ITEMS) do v[it[1]] = it[3] end
  return v
end

local function applySkin(v, ped)
  local p = ped or N.PLAYER_PED_ID()
  N.SET_PED_HEAD_BLEND_DATA(p, v.face, v.face2, 0, v.skin, v.skin, 0, v.mix/100.0, v.mix/100.0, 0.0, false)
  local function comp(c, d, t) N.SET_PED_COMPONENT_VARIATION(p, c, d, t or 0, 2) end
  comp(2, v.hair_1, v.hair_2); comp(8, v.tshirt_1, v.tshirt_2); comp(11, v.torso_1, v.torso_2)
  comp(3, v.arms); comp(4, v.pants_1, v.pants_2); comp(6, v.shoes_1, v.shoes_2)
  comp(1, v.mask_1); comp(5, v.bags_1); comp(7, v.chain_1)
  N.SET_PED_HAIR_TINT(p, v.hair_c1, v.hair_c2)
  N.SET_HEAD_BLEND_EYE_COLOR(p, v.eye)
  local function overlay(id, i, colorType)
    N.SET_PED_HEAD_OVERLAY(p, id, i < 0 and 255 or i, 1.0)
    if colorType then N.SET_PED_HEAD_OVERLAY_TINT(p, id, colorType, colorType == 1 and v.hair_c1 or 0, 0) end
  end
  overlay(2, v.brow, 1); overlay(1, v.beard, 1); overlay(3, v.age); overlay(8, v.lipstick, 2)
  for prop, value in pairs({ [0] = v.helmet_1, [1] = v.glasses_1 }) do
    if value < 0 then N.CLEAR_PED_PROP(p, prop) else N.SET_PED_PROP_INDEX(p, prop, value, 0, true) end
  end
end

local function encodeSkin(male, v)
  local out = { "male=" .. (male and 1 or 0) }
  for _, it in ipairs(ITEMS) do out[#out+1] = it[1] .. "=" .. v[it[1]] end
  if namaPemain and namaPemain ~= "" then out[#out+1] = "name=" .. namaPemain end   -- dibaca decodeSkin: diabaikan, aman
  if statusNow then out[#out+1] = "lapar=" .. statusNow.lapar; out[#out+1] = "haus=" .. statusNow.haus end
  if jobNow then out[#out+1] = "job=" .. jobNow.job; out[#out+1] = "uang=" .. jobNow.uang end
  if bankNow then out[#out+1] = "bank=" .. bankNow end
  if kendNow then                                                  -- kendaraan milik (vehicleshop.lua): kend_N=model, plat_N=plat, wrn_N=warna
    for i, k in ipairs(kendNow) do
      out[#out+1] = "kend_" .. i .. "=" .. k.model
      out[#out+1] = "plat_" .. i .. "=" .. k.plat
      out[#out+1] = "wrn_" .. i .. "=" .. k.warna
      if (k.luar or 0) == 1 then out[#out+1] = "luar_" .. i .. "=1" end   -- mobil sedang di luar garasi; kalau server mati, masuk Asuransi
    end
  end
  if invNow then                                                   -- inventory: satu baris "inv_<kode>=<jumlah>" per item
    local kode = {}
    for k, n in pairs(invNow) do if n > 0 and k:match("^[a-z0-9]+$") then kode[#kode+1] = k end end
    table.sort(kode)
    for _, k in ipairs(kode) do out[#out+1] = "inv_" .. k .. "=" .. math.min(invNow[k], 9999) end
  end
  if senjataNow then                                               -- senjata: satu baris "wp_<nama>=<peluru>" per senjata (maks 3)
    local kode = {}
    for k in pairs(senjataNow) do if k:match("^[a-z0-9_]+$") then kode[#kode+1] = k end end
    table.sort(kode)
    for i, k in ipairs(kode) do
      if i > 3 then break end
      out[#out+1] = "wp_" .. k .. "=" .. math.max(0, math.min(math.floor(senjataNow[k]), 9999))
    end
  end
  return table.concat(out, "\n")
end

local function decodeSkin(d)
  if not d then return nil end
  local v, male = defaults(), d:match("male=(%d)")
  if not male then return nil end
  for k, n in d:gmatch("([%w_]+)=(%-?%d+)") do if v[k] then v[k] = math.tointeger(tonumber(n)) end end
  return male == "1", v
end

-- bentuk ringkas untuk dikirim ke teman: "male,nilai1,nilai2,..." sesuai urutan ITEMS
local function ringkasSkin(male, v)
  local out = { male and 1 or 0 }
  for _, it in ipairs(ITEMS) do out[#out + 1] = v[it[1]] end
  return table.concat(out, ",")
end

local function bacaRingkas(str)
  local vals = {}
  for x in str:gmatch("[^,]+") do
    local n = math.tointeger(tonumber(x))
    if not n then return nil end
    vals[#vals + 1] = n
  end
  if #vals ~= #ITEMS + 1 then return nil end
  local v = defaults()
  for i, it in ipairs(ITEMS) do v[it[1]] = vals[i + 1] end
  return vals[1] == 1, v
end

terapkanSkinTeman = function(p, model, raw)
  local male, v = bacaRingkas(raw)
  if not v then return end
  local m = signed(model & 0xFFFFFFFF)
  if (male and m ~= signed(MODEL_PRIA)) or (not male and m ~= signed(MODEL_WANITA)) then return end   -- bukan karakter freemode
  applySkin(v, p)
end

-- Seragam kerja (pekerjaan.lua): penimpa tampilan SEMENTARA di atas karakter. curSkin tetap pakaian aslinya, jadi yang disimpan ke PC
-- (encodeSkin) tidak pernah berisi seragam; pemain lain melihat seragam lewat kirimSkin().
local seragam
local function skinEfektif()
  if not (curSkin and seragam) then return curSkin end
  local v = {}
  for k, x in pairs(curSkin) do v[k] = x end
  for k, x in pairs(seragam[curMale and "m" or "f"] or {}) do v[k] = x end
  return v
end

local kirimSkin
do
-- Baca pakaian yang BENAR-BENAR terpasang di pedku sekarang (rambut, kaus, baju, lengan, celana, sepatu, topeng, tas, kalung,
-- topi, kacamata), jadi apa pun yang mengganti pakaian (menu Pakaian, seragam, script lain) ikut terkirim ke pemain lain.
-- Wajah / warna kulit / overlay tetap dari curSkin (tidak bisa dibaca balik dengan aman).
local function bil(x) x = tonumber(x); return x and math.floor(x) or nil end
local KOMP_LIVE = { { "hair_1", "hair_2", 2 }, { "tshirt_1", "tshirt_2", 8 }, { "torso_1", "torso_2", 11 },
                    { "pants_1", "pants_2", 4 }, { "shoes_1", "shoes_2", 6 } }
local KOMP_POLOS = { { "arms", 3 }, { "mask_1", 1 }, { "bags_1", 5 }, { "chain_1", 7 } }
local PROP_LIVE  = { { "helmet_1", 0 }, { "glasses_1", 1 } }
local function skinLive()
  local dasar = skinEfektif()
  if not dasar then return nil end
  local me = N.PLAYER_PED_ID()
  local m = signed(N.GET_ENTITY_MODEL(me) & 0xFFFFFFFF)
  if m ~= signed(MODEL_PRIA) and m ~= signed(MODEL_WANITA) then return dasar end   -- bukan karakter freemode
  local v = {}
  for k, x in pairs(dasar) do v[k] = x end
  for _, c in ipairs(KOMP_LIVE) do
    local a, b = bil(N.GET_PED_DRAWABLE_VARIATION(me, c[3])), bil(N.GET_PED_TEXTURE_VARIATION(me, c[3]))
    if a and b and a >= 0 and b >= 0 then v[c[1]], v[c[2]] = a, b end
  end
  for _, c in ipairs(KOMP_POLOS) do
    local a = bil(N.GET_PED_DRAWABLE_VARIATION(me, c[2]))
    if a and a >= 0 then v[c[1]] = a end
  end
  for _, c in ipairs(PROP_LIVE) do
    local a = bil(N.GET_PED_PROP_INDEX(me, c[2]))
    if a then v[c[1]] = a end                  -- -1 = tidak memakai
  end
  return v
end

local skinKirimRaw, skinKirimAt = nil, -100000
kirimSkin = function(paksa)
  if not (aktif and idPemain and curSkin) then return end
  local raw = ringkasSkin(curMale, skinLive())
  local now = GetGameTimer()
  if not paksa and raw == skinKirimRaw and now - skinKirimAt < SKIN_MS then return end   -- tidak berubah: cukup tiap SKIN_MS
  skinKirimRaw, skinKirimAt = raw, now
  native.udp_send(MAGIC .. "V" .. idPemain .. " " .. raw)
end
end

-- t = { m = {kunci = nilai}, f = {...} } atau nil (lepas). Dipanggil pekerjaan.lua saat duty ON / OFF.
function ROLEPLAY.pasangSeragam(t)
  seragam = t
  if not (aktif and curSkin) then return end
  local m = signed(N.GET_ENTITY_MODEL(N.PLAYER_PED_ID()) & 0xFFFFFFFF)
  if m ~= signed(MODEL_PRIA) and m ~= signed(MODEL_WANITA) then return end     -- bukan karakter freemode
  applySkin(skinEfektif())
  kirimSkin(true)
end
function ROLEPLAY.lepasSeragam() ROLEPLAY.pasangSeragam(nil) end
function ROLEPLAY.berseragam() return seragam ~= nil end

---------------------------------------------------------------- database pemain di PC
-- kirim lalu tunggu balasan; diulang karena UDP bisa hilang
local function ask(msg, want)
  for _ = 1, 8 do
    native.udp_send(msg)
    local t = GetGameTimer()
    while GetGameTimer() - t < 700 do
      local d = native.udp_recv()
      if d and d:sub(1, 6) == MAGIC and want:find(d:sub(7, 7), 1, true) then
        return d:sub(7, 7), d:sub(8)
      end
      Wait(0)
    end
  end
  return nil
end

-- ID pemain berasal dari konsolnya sendiri (native.idmesin). Tidak ada file ID di PS4; database hanya di PC.
local function idSah(x) return type(x) == "string" and #x == 16 and x:match("^%x+$") ~= nil end

-- return id, alasan. alasan = "konsol" (ID konsol tidak terbaca) atau "server" (relay tidak membalas)
local function ambilId()
  local mesin
  -- ID konsol kadang belum siap saat script baru jalan: coba ulang tanpa MAC. Kalau MAC dipakai terlalu
  -- cepat, ID-nya beda dari boot sebelumnya dan pemain dianggap baru (karakter dibuat lagi).
  for i = 1, 20 do
    mesin = native.idmesin(false)
    if idSah(mesin) then break end
    log("roleplay: ID konsol belum terbaca, coba " .. i .. "/20")
    local t = GetGameTimer()
    while GetGameTimer() - t < 500 do Wait(0) end
  end
  if not idSah(mesin) then mesin = native.idmesin(true) end   -- terakhir: cadangan MAC
  if not idSah(mesin) then log("roleplay: ID konsol tidak terbaca"); return nil, "konsol" end
  local kind, id = ask(MAGIC .. "I" .. mesin, "I")
  if kind and idSah(id) then return id:lower() end
  log("roleplay: relay tidak membalas permintaan ID")
  return nil, "server"
end

local function saveSkin(id, male, v)
  curMale, curSkin = male, v
  local data = encodeSkin(male, v)
  if ask(MAGIC .. "W" .. id .. "\n" .. data, "K") then
    log("roleplay: karakter tersimpan di PC")
  else
    native.notify("roleplay: PC tidak merespons\nkarakter belum tersimpan")
  end
end

-- nama hanya huruf, angka, spasi, titik, strip, garis bawah; maks 16 karakter
local function bersihkanNama(t)
  t = tostring(t or ""):gsub("[^%w _%-%.]", "")
  t = t:gsub("^%s+", ""):gsub("%s+$", "")
  return t:sub(1, 16)
end

local function bacaNama(d)
  local n = d and d:match("\nname=([^\n]*)")
  n = bersihkanNama(n)
  return n ~= "" and n or nil
end

local function bacaStatus(d)
  local l = d and tonumber(d:match("\nlapar=(%d+)"))
  local h = d and tonumber(d:match("\nhaus=(%d+)"))
  if l and h then return { lapar = math.min(l, 100), haus = math.min(h, 100) } end
end

local function bacaInv(d)
  if not d then return nil end
  local t = {}
  for k, n in d:gmatch("\ninv_([a-z0-9]+)=(%d+)") do t[k] = math.min(tonumber(n), 9999) end
  return t
end

local function bacaSenjata(d)
  local t = {}
  if d then for k, n in d:gmatch("\nwp_([a-z0-9_]+)=(%d+)") do t[k] = math.min(tonumber(n), 9999) end end
  return t
end

local function bacaJob(d)
  local j = d and tonumber(d:match("\njob=(%d+)"))
  local u = d and tonumber(d:match("\nuang=(%d+)"))
  if j and u then return { job = math.min(j, 99), uang = math.min(u, 999999999) } end
end

local function bacaBank(d)
  local b = d and tonumber(d:match("\nbank=(%d+)"))
  if b then return math.min(b, 999999999) end
end

-- kendaraan milik: baris "kend_N=model", "plat_N=plat", "wrn_N=warna", dan "luar_N=1" kalau sedang di luar garasi (N = 1..20)
local function bacaKend(d)
  if not d then return nil end
  local t = {}
  for i = 1, 20 do
    local m = tonumber(d:match("\nkend_" .. i .. "=(%d+)"))
    local p = tonumber(d:match("\nplat_" .. i .. "=(%d+)"))
    local w = tonumber(d:match("\nwrn_" .. i .. "=(%d+)"))
    local lr = tonumber(d:match("\nluar_" .. i .. "=(%d+)"))
    if m and p then t[#t + 1] = { model = math.tointeger(m), plat = math.tointeger(p), warna = math.tointeger(w or 0) or 0, luar = (lr == 1) and 1 or 0 } end
  end
  return t
end

function ROLEPLAY.kendAwal() return kendAwal end
-- dipanggil vehicleshop.lua tiap kepemilikan kendaraan berubah: ikut tersimpan di database PC bersama data karakter
function ROLEPLAY.simpanKend(daftar)
  kendNow = {}
  for i, k in ipairs(daftar or {}) do kendNow[i] = { model = k.model, plat = k.plat, warna = k.warna, luar = k.luar } end
  if not (aktif and curSkin and idPemain) then return end
  native.udp_send(MAGIC .. "W" .. idPemain .. "\n" .. encodeSkin(curMale, curSkin))
end

function ROLEPLAY.jobAwal() return jobAwal end
function ROLEPLAY.bankAwal() return bankAwal end
-- dipanggil bank.lua tiap saldo bank berubah: ikut tersimpan di database PC bersama data karakter
function ROLEPLAY.simpanBank(saldo)
  bankNow = math.max(0, math.floor(saldo))
  if not (aktif and curSkin and idPemain) then return end
  native.udp_send(MAGIC .. "W" .. idPemain .. "\n" .. encodeSkin(curMale, curSkin))
end
function ROLEPLAY.invAwal() return invAwal end
function ROLEPLAY.senjataAwal() return senjataAwal or {} end
function ROLEPLAY.siap() return karakterSiap end
-- simpan senjata yang dibawa ke database PC (satu paket "W" bersama data karakter); dipanggil inventory.lua tiap berubah
function ROLEPLAY.simpanSenjata(t)
  senjataNow = {}
  for k, n in pairs(t or {}) do senjataNow[k] = n end
  if not (aktif and curSkin and idPemain) then return end
  native.udp_send(MAGIC .. "W" .. idPemain .. "\n" .. encodeSkin(curMale, curSkin))
end
-- simpan inventory ke database PC (satu paket "W" bersama data karakter); dipanggil inventory.lua tiap isi berubah
function ROLEPLAY.simpanInv(stok)
  invNow = {}
  for k, n in pairs(stok or {}) do invNow[k] = n end
  if not (aktif and curSkin and idPemain) then return end
  native.udp_send(MAGIC .. "W" .. idPemain .. "\n" .. encodeSkin(curMale, curSkin))
end

-- dipanggil job.lua tiap job / uang berubah: ikut tersimpan di database PC bersama data karakter
function ROLEPLAY.simpanJob(job, uang)
  jobNow = { job = math.floor(job), uang = math.max(0, math.floor(uang)) }
  if not (aktif and curSkin and idPemain) then return end
  native.udp_send(MAGIC .. "W" .. idPemain .. "\n" .. encodeSkin(curMale, curSkin))
end

-- pesan job ke teman (medis, borgol, bayar, dst). Relay meneruskannya apa adanya.
function ROLEPLAY.kirimResource(nomor) if aktif then native.udp_send(MAGIC .. "R" .. nomor) end end
function ROLEPLAY.kirimFile(nama, nomor) if aktif then native.udp_send(MAGIC .. "f" .. nama .. " " .. nomor) end end
function ROLEPLAY.kirimGerak(payload) if aktif and idPemain then native.udp_send(MAGIC .. "G" .. idPemain .. " " .. payload) end end
-- laporan mobil pribadi (parkir / dikendarai / dihapus) ke relay; dipakai mobil_dunia.lua
-- damage ke pemain lain "<id korban> <p|v> <a> <b> <c>" dan kondisi mobil yang kusetir "<mesin> <bodi> <tangki>"; dipakai pvp.lua
function ROLEPLAY.kirimDamage(payload) if aktif and idPemain then native.udp_send(MAGIC .. "d" .. idPemain .. " " .. payload) end end
function ROLEPLAY.kirimKondisi(payload) if aktif and idPemain then native.udp_send(MAGIC .. "k" .. idPemain .. " " .. payload) end end
-- perintah bagasi kendaraan ke relay (inventory.lua): "v|c <kunci> <seq>" atau "s|t <kunci> <kode> <jumlah> <seq>"
function ROLEPLAY.kirimBagasi(payload) if aktif and idPemain then native.udp_send(MAGIC .. "b" .. idPemain .. " " .. payload) end end
function ROLEPLAY.kirimMobil(payload) if aktif and idPemain then native.udp_send(MAGIC .. "U" .. idPemain .. " " .. payload) end end
function ROLEPLAY.kirimChat(jenis, msg) if aktif and idPemain then native.udp_send(MAGIC .. "T" .. idPemain .. " " .. jenis .. " " .. msg) end end   -- jenis: "b" bisik, "i" iklan
-- tujuan: ID pemain, "*" (semua pemain), "~" (pemain yang melihatku). Tanpa tujuan: pengirim pesan yang sedang dibalas,
-- kalau tidak ada: pemain terdekat.
function ROLEPLAY.kirimJob(msg, tujuan)
  if not (aktif and idPemain) then return end
  tujuan = tujuan or balasKe or (terdekat and terdekat.remote and terdekat.id)
  if not tujuan then return end
  native.udp_send(MAGIC .. "J" .. idPemain .. " " .. tujuan .. " " .. msg)
end

-- simpan lapar/haus ke database PC (satu paket "W" bersama data karakter), tanpa menunggu balasan
function ROLEPLAY.simpanStatus(lapar, haus)
  statusNow = { lapar = math.floor(lapar + 0.5), haus = math.floor(haus + 0.5) }
  if not (aktif and curSkin and idPemain) then return end
  local data = encodeSkin(curMale, curSkin)
  native.udp_send(MAGIC .. "W" .. idPemain .. "\n" .. data)
end

-- return online, male, skin (skin nil kalau pemain baru)
local function loadSkin(id)
  local kind, data = ask(MAGIC .. "L" .. id, "DNQ")
  if not kind then return false end                       -- server mati: tidak boleh masuk
  if kind == "Q" then dikick = true; return false end     -- masih dalam masa kick
  if kind == "D" then
    namaPemain = bacaNama(data)
    statusAwal = bacaStatus(data)
    jobAwal = bacaJob(data)
    invAwal = bacaInv(data)
    senjataAwal = bacaSenjata(data)
    senjataNow = senjataAwal             -- supaya simpan karakter sebelum senjata dipulihkan tidak menghapus daftarnya
    bankAwal = bacaBank(data)
    kendAwal = bacaKend(data)
    kendNow = kendAwal                   -- supaya simpan karakter sebelum vehicleshop.lua jalan tidak menghapus kendaraan
    bankNow = bankAwal                   -- supaya simpan karakter sebelum bank.lua jalan tidak menghapus saldo
    invNow = invAwal                     -- supaya simpan karakter sebelum inventory.lua jalan tidak menghapus isinya
    jobNow = jobAwal                     -- supaya simpan karakter sebelum job.lua jalan tidak menghapus job dan uang
    return true, decodeSkin(data)
  end
  -- tidak ada di players.json = pemain baru. Cadangan di PS4 sengaja diabaikan.
  namaPemain, statusAwal, jobAwal, jobNow, invAwal, invNow, bankAwal, bankNow, kendAwal, kendNow = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  senjataAwal, senjataNow = nil, nil
  return true
end

-- input nama lewat keyboard layar; wajib diisi (min. 3 karakter)
local function inputNama()
  for _ = 1, 3 do
    N.DISPLAY_ONSCREEN_KEYBOARD(0, "FMMC_KEY_TIP8", "", "", "", "", "", 16)
    local status = 0
    while status == 0 do
      N.DISABLE_ALL_CONTROL_ACTIONS(0)
      N.HIDE_HUD_AND_RADAR_THIS_FRAME()
      Wait(0)
      status = N.UPDATE_ONSCREEN_KEYBOARD()
    end
    if status == 1 then
      local n = bersihkanNama(N.GET_ONSCREEN_KEYBOARD_RESULT())
      if #n >= 3 then return n end
      native.notify("roleplay: nama minimal 3 karakter\n(huruf/angka)")
    else
      native.notify("roleplay: isi nama dulu untuk lanjut")
    end
  end
  return "Warga" .. (idPemain or "0000"):sub(1, 4)        -- keyboard gagal/dibatalkan terus
end

local function benar(v) return v == true or (type(v) == "number" and v ~= 0) end

-- header menu pause: baris 1 = nama karakter, baris 2 = hari + jam game, baris 3 = uang di kantong (job.lua)
local HARI = { "MINGGU", "SENIN", "SELASA", "RABU", "KAMIS", "JUMAT", "SABTU" }

local function uangKantong()
  if JOB and JOB.uang then return JOB.uang() end
  return jobNow and jobNow.uang or 0
end

local function teksUang(n)
  local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1."):reverse()
  return "$" .. (s:gsub("^%.", ""))
end

local function teksHariJam()
  local h, m, d = N.GET_CLOCK_HOURS(), N.GET_CLOCK_MINUTES(), N.GET_CLOCK_DAY_OF_WEEK()
  if not (tonumber(h) and tonumber(m) and tonumber(d)) then return "" end
  return string.format("%s %02d:%02d", HARI[(math.floor(d) % 7) + 1], h, m)
end

-- return true kalau game menerima pengaturan header
local function pasangHeader()
  if not (aktif and namaPemain) then return false end
  if not benar(N.IS_PAUSE_MENU_ACTIVE()) then return false end
  if not benar(N.BEGIN_SCALEFORM_MOVIE_METHOD_ON_FRONTEND_HEADER("SET_HEADING_DETAILS")) then return false end
  N.SCALEFORM_MOVIE_METHOD_ADD_PARAM_PLAYER_NAME_STRING(namaPemain)
  N.SCALEFORM_MOVIE_METHOD_ADD_PARAM_PLAYER_NAME_STRING(teksHariJam())
  N.SCALEFORM_MOVIE_METHOD_ADD_PARAM_PLAYER_NAME_STRING(teksUang(uangKantong()))
  N.SCALEFORM_MOVIE_METHOD_ADD_PARAM_BOOL(false)
  N.END_SCALEFORM_MOVIE_METHOD()
  return true
end

-- cadangan: dipasang juga dari onFrame (titik lain dalam frame), kalau game menimpa header setelah thread kita
local prevOnFrameHeader = onFrame
function onFrame()
  if prevOnFrameHeader then prevOnFrameHeader() end
  pcall(pasangHeader)
end

-- nama di header menu pause diganti dengan nama karakter
-- Tiap kali menu pause dibuka, satu baris diagnosis ditulis ke roleplay.log.
local function jagaNamaPause()
  CreateThread(function()
    log("roleplay: penjaga nama pause jalan, nama=" .. tostring(namaPemain))
    local terbuka, mulai, coba, kena, dicatat = false, 0, 0, 0, false
    local function catat()
      log("roleplay: header pause: dicoba " .. coba .. "x, diterima " .. kena .. "x, nama=" .. tostring(namaPemain) .. ", uang=" .. tostring(uangKantong()))
      dicatat = true
    end
    while aktif do
      if benar(N.IS_PAUSE_MENU_ACTIVE()) then
        if not terbuka then terbuka, mulai, coba, kena, dicatat = true, GetGameTimer(), 0, 0, false; log("roleplay: menu pause terbuka") end
        if namaPemain then
          coba = coba + 1
          if pasangHeader() then kena = kena + 1 end
        end
        if not dicatat and GetGameTimer() - mulai > 2000 then catat() end
        Wait(0)
      else
        if terbuka then
          terbuka = false
          if not dicatat then catat() end
        end
        Wait(100)
      end
    end
  end)
end

local function skinMenu(v)
  local me = N.PLAYER_PED_ID()
  local sel, opened, hold = 1, GetGameTimer(), 0
  local angle = N.GET_ENTITY_HEADING(me) + 90.0          -- di depan karakter
  N.FREEZE_ENTITY_POSITION(me, true)
  local x, y, z = N.GET_ENTITY_COORDS(me, true)
  local cam = N.CREATE_CAM_WITH_PARAMS("DEFAULT_SCRIPTED_CAMERA", x, y, z, 0.0, 0.0, 0.0, 45.0, true, 2)
  N.RENDER_SCRIPT_CAMS(true, true, 500, true, true)
  applySkin(v)

  while true do
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    N.HIDE_HUD_AND_RADAR_THIS_FRAME()
    local function pressed(c) return N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c) end

    if pressed(172) then sel = (sel - 2) % #ITEMS + 1 end
    if pressed(173) then sel = sel % #ITEMS + 1 end

    local it = ITEMS[sel]
    local max = type(it[5]) == "function" and it[5](v) or it[5]
    local dir = 0
    if N.IS_DISABLED_CONTROL_PRESSED(0, 174) then dir = -1 end
    if N.IS_DISABLED_CONTROL_PRESSED(0, 175) then dir = 1 end
    if dir == 0 then hold = 0
    elseif hold == 0 or GetGameTimer() > hold then       -- tahan untuk geser cepat
      hold = GetGameTimer() + (hold == 0 and 350 or 90)
      local n = v[it[1]] + dir
      if n > max then n = it[4] elseif n < it[4] then n = max end
      v[it[1]] = n
      -- ganti model barang: warnanya kembali ke 0
      local tex = ({ hair_1="hair_2", tshirt_1="tshirt_2", torso_1="torso_2", pants_1="pants_2", shoes_1="shoes_2" })[it[1]]
      if tex then v[tex] = 0 end
      applySkin(v)
    end

    -- L1/R1 memutar kamera
    if N.IS_DISABLED_CONTROL_PRESSED(0, 205) then angle = angle - 2.0 end
    if N.IS_DISABLED_CONTROL_PRESSED(0, 206) then angle = angle + 2.0 end
    local a = math.rad(angle)
    N.SET_CAM_COORD(cam, x + math.cos(a)*it[6], y + math.sin(a)*it[6], z + it[7])
    N.POINT_CAM_AT_COORD(cam, x, y, z + it[7])

    N.DRAW_RECT(0.17, 0.5, 0.28, 0.72, 15, 15, 15, 210)
    text("PENGATURAN SKIN", 0.17, 0.16, 0.7, 255)
    local first = math.max(1, math.min(sel - 5, #ITEMS - 10))
    for i = first, math.min(first + 10, #ITEMS) do
      local row, yy = ITEMS[i], 0.245 + (i - first) * 0.049
      local on = i == sel
      if on then N.DRAW_RECT(0.17, yy + 0.018, 0.27, 0.045, 240, 240, 240, 255) end
      text(row[2] .. "   < " .. v[row[1]] .. " >", 0.17, yy, 0.38, on and 10 or 230)
    end
    text("Atas/bawah: pilih   Kiri/kanan: ubah   L1/R1: putar   X: simpan", 0.5, 0.93, 0.38, 255)

    if GetGameTimer() - opened > 600 and pressed(201) then break end
    Wait(0)
  end

  N.RENDER_SCRIPT_CAMS(false, true, 500, true, true)
  N.DESTROY_CAM(cam, false)
  N.FREEZE_ENTITY_POSITION(N.PLAYER_PED_ID(), false)
end

---------------------------------------------------------------- cek PRX asing
-- return nama modul terlarang pertama yang termuat, atau nil (bersih / daftar tidak terbaca)
local terblokir = {}
for _, nama in ipairs(DAFTAR_BLOKIR) do terblokir[nama:lower()] = true end
local modulTercatat = {}   -- tiap nama cukup ditulis sekali ke log

local function modulTerlarang()
  local daftar = native.modules()
  if not daftar then log("roleplay: daftar modul tidak terbaca"); return nil end
  local kena
  for nama in daftar:gmatch("[^\n]+") do
    if not modulTercatat[nama] then
      modulTercatat[nama] = true
      log("roleplay: modul: " .. nama)
    end
    local dasar = nama:lower():gsub("%.s?prx$", "")
    if terblokir[dasar] then kena = kena or nama end
  end
  return kena
end

---------------------------------------------------------------- dunia jalan terus saat pause
-- Pause single-player dilakukan engine hanya kalau game BUKAN sesi network. Jadi kita buka sesi
-- network solo: menu pause dan map tidak lagi membekukan dunia.
local sesiSolo = false
local function mulaiTanpaPause()
  if not TANPA_PAUSE then return end
  local ok, err = pcall(function()
    N.NETWORK_SESSION_HOST_SINGLE_PLAYER(-1)
    local t = GetGameTimer()
    while GetGameTimer() - t < 8000 do
      if N.NETWORK_IS_GAME_IN_PROGRESS() or N.NETWORK_IS_SESSION_STARTED() then sesiSolo = true; break end
      Wait(100)
    end
  end)
  log("roleplay: sesi solo tanpa pause " .. (sesiSolo and "AKTIF" or ("gagal " .. tostring(err))))
  if not sesiSolo then native.notify("roleplay: pause tetap membekukan dunia\n(sesi solo gagal dibuka)") end
end

local function akhiriTanpaPause()
  if not sesiSolo then return end
  sesiSolo = false
  pcall(function() N.NETWORK_SESSION_LEAVE_SINGLE_PLAYER() end)
end

---------------------------------------------------------------- server mati
local function langkah(t) log("roleplay: keluar, " .. t) end

local function keStoryMode()
  local alasan = modMasuk and ("PRX terlarang: " .. modMasuk)
                 or afk and "kamu di-kick dari server\n(diam / AFK lebih dari 1 menit)"
                 or dikick and "kamu di-kick admin" or "server mati"
  log("roleplay: " .. alasan:gsub("\n", " ") .. ", kembali ke story mode")
  langkah("1 lapor ke relay")
  if idPemain then pcall(native.udp_send, MAGIC .. (afk and "F" or "Z") .. idPemain) end   -- relay melepas slot dan memberi tahu teman
  aktif = false                              -- hentikan loop milik roleplay.lua sendiri
  karakterSiap = false
  sedangKeluar = true                        -- script lain masih melihat aktif() = true (tidak membersihkan apa pun)
  langkah("2 mic dan radio")
  pcall(native.micaktif, false)
  pcall(function() N.SET_USER_RADIO_CONTROL_ENABLED(true) end)
  langkah("3 sesi solo")
  pcall(akhiriTanpaPause)
  langkah("4 hapus teman dan tutup socket")
  pcall(function()
    -- pemain bisa sedang duduk di mobil bayangan (penumpang): keluarkan dulu sebelum mobilnya dihapus
    local me = N.PLAYER_PED_ID()
    for _, P in pairs(pemain) do
      if P.veh and exists(P.veh) and N.GET_VEHICLE_PED_IS_IN(me, false) == P.veh then N.CLEAR_PED_TASKS_IMMEDIATELY(me) end
    end
    for _, P in pairs(pemain) do dropPed(P); dropVeh(P) end
    pemain = {}; terdekat = nil; seragam = nil
  end)
  pcall(native.udp_close)
  pcall(native.notify, "roleplay: " .. alasan .. "\nkembali ke story mode")
  -- script lain sengaja TIDAK dibiarkan membersihkan: save yang dimuat ulang mengganti seluruh dunia
  langkah("5 jeda singkat (script lain tidak membersihkan)")
  Wait(300)
  langkah("6 fade out")
  pcall(function() N.DO_SCREEN_FADE_OUT(1000) end)
  Wait(1500)
  -- bekukan semua script Lua selama game memuat ulang save, supaya tidak ada native yang dipanggil
  -- saat dunia sedang dibongkar (handle entity/blip jadi basi dan bisa membuat PS4 crash)
  langkah("7 bekukan script lalu muat save")
  if __bekukan then __bekukan(20000) end
  local ok, hasil = pcall(function() return N.SHUTDOWN_AND_LOAD_MOST_RECENT_SAVE() end)
  langkah("8 hasil muat save: ok=" .. tostring(ok) .. " hasil=" .. tostring(hasil))
  if not ok or not hasil then
    if __bekukan then __bekukan(0) end
    sedangKeluar = false                     -- tetap di sesi ini: biarkan script lain membersihkan seperti biasa
    pcall(function() N.DO_SCREEN_FADE_IN(800) end)
    log("roleplay: gagal memuat save")
    pcall(native.notify, "roleplay: gagal memuat save\ntutup lalu buka lagi gamenya")
  end
end

---------------------------------------------------------------- alamat server
-- Dibaca dari /data/GoldHEN/Roleplay/mabar_server.txt. Isi: "IP" atau "IP:PORT", jadi ganti alamat tidak perlu build ulang.
-- File tidak ada atau isinya salah -> pakai SERVER_IP dan PORT di atas.
local function alamatServer()
  local isi = native.readfile("mabar_server") or ""
  local ip, port = isi:match("(%d+%.%d+%.%d+%.%d+):?(%d*)")
  if not ip then return SERVER_IP, PORT end
  for angka in ip:gmatch("%d+") do
    if tonumber(angka) > 255 then return SERVER_IP, PORT end
  end
  port = tonumber(port) or PORT
  if port < 1 or port > 65535 then port = PORT end
  return ip, math.tointeger(port)
end

---------------------------------------------------------------- AFK
-- tombol yang dianggap tanda pemain masih ada (stik, tombol aksi, D-pad, menu)
local KONTROL_AFK = { 21, 22, 23, 24, 25, 44, 45, 47, 51, 52, 55, 71, 72, 73, 74, 75, 76, 77, 80, 140, 141, 142, 143,
  172, 173, 174, 175, 176, 177, 201, 202, 203, 204, 205, 206, 207, 208 }
local function adaInput()
  for _, c in ipairs({ 1, 2, 30, 31 }) do                       -- stik analog
    local v = N.GET_DISABLED_CONTROL_NORMAL(0, c)
    if type(v) == "number" and math.abs(v) > 0.2 then return true end
  end
  for _, c in ipairs(KONTROL_AFK) do
    if benar(N.IS_DISABLED_CONTROL_PRESSED(0, c)) then return true end
  end
  return false
end

---------------------------------------------------------------- layar loading saat menghubungi server
local spinnerOn = false
local function layarMuat(teks)
  N.DO_SCREEN_FADE_OUT(500)
  local t = GetGameTimer()
  while not ya(N.IS_SCREEN_FADED_OUT()) and GetGameTimer() - t < 2000 do Wait(0) end
  N.FREEZE_ENTITY_POSITION(N.PLAYER_PED_ID(), true)
  N.BEGIN_TEXT_COMMAND_BUSYSPINNER_ON("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(teks)
  N.END_TEXT_COMMAND_BUSYSPINNER_ON(5)
  spinnerOn = true
end

local function layarSelesai()
  if spinnerOn then N.BUSYSPINNER_OFF(); spinnerOn = false end
  N.FREEZE_ENTITY_POSITION(N.PLAYER_PED_ID(), false)
  N.DO_SCREEN_FADE_IN(800)
end

---------------------------------------------------------------- utama
CreateThread(function()
  log("roleplay: script jalan")
  if not chooseMode() then return end      -- Story Mode: roleplay tidak aktif
  layarMuat("Menghubungkan ke server...")  -- layar hitam + loading sampai terhubung
  local kena = BLOKIR_MOD and modulTerlarang()
  if kena then
    log("roleplay: ditolak, PRX terlarang: " .. kena)
    layarSelesai()
    native.notify("roleplay: PRX terlarang terdeteksi\n" .. kena .. "\nRoleplay ditolak, kamu di story mode")
    return
  end
  local ip, port = alamatServer()
  log("roleplay: server " .. ip .. ":" .. port)
  local ok, err = native.udp_open(ip, port)
  if not ok then layarSelesai(); native.notify("roleplay: socket gagal\n" .. tostring(err)); return end
  local id, alasan = ambilId()
  if not id then
    native.udp_close()
    layarSelesai()
    if alasan == "konsol" then
      log("roleplay: gagal, ID konsol tidak terbaca (bukan salah relay)")
      native.notify("roleplay: ID konsol tidak terbaca\n(relay aman) coba pilih Roleplay lagi\nkamu tetap di story mode")
    else
      log("roleplay: server mati, tetap di story mode")
      native.notify("roleplay: server mati\nkamu tetap di story mode")
    end
    return
  end
  idPemain = id
  local online, male, skin = loadSkin(id)
  if not online then
    native.udp_close()
    layarSelesai()
    log("roleplay: server mati, tetap di story mode")
    native.notify("roleplay: server mati\nkamu tetap di story mode")
    return
  end
  curMale, curSkin = male, skin
  karakterSiap = false
  aktif = true
  native.micaktif(true)
  mulaiMain = GetGameTimer()
  local firstTime = skin == nil
  local model
  if firstTime then
    layarSelesai()                           -- sudah terhubung: layar terbuka untuk pilih gender
    model = chooseGender(); male, skin = model == MODEL_PRIA, defaults()
    spawnRoleplay(model, nil)                -- pemain baru selalu di bandara
    namaPemain = inputNama()                 -- nama dulu, baru atur skin
    skinMenu(skin); saveSkin(id, male, skin)
  else
    model = male and MODEL_PRIA or MODEL_WANITA
    spawnRoleplay(model, loadPos(), true)    -- layar tetap hitam sampai karakter terpasang
    applySkin(skinEfektif() or skin)
    layarSelesai()
    if not namaPemain then                   -- karakter lama yang belum punya nama
      namaPemain = inputNama()
      saveSkin(id, male, skin)
    end
  end
  karakterSiap = true                        -- model + skin sudah terpasang: senjata tersimpan boleh dipulihkan
  jagaNamaPause()
  disableStory()
  mulaiTanpaPause()
  CreateThread(function() while aktif do savePos(); Wait(SIMPAN_MS) end end)
  native.notify("roleplay: menunggu teman")

  if KOSONGKAN then
    CreateThread(function() emptyOnce(); while aktif do emptyFrame(); Wait(0) end end)
  end

  local lastSend, lastPing, lastCek, lastSkin = 0, 0, 0, 0
  local afkRef, afkSejak, afkCek, afkPeringatan = nil, GetGameTimer(), 0, false
  local lastFrame = GetGameTimer()
  lastServer = lastFrame
  while true do
    local now = GetGameTimer()
    -- game sempat berhenti (jeda/tombol PS): beri waktu lagi sebelum memvonis server mati
    local resumed = now - lastFrame > 1000
    if resumed then lastServer = now end
    lastFrame = now
    receive(now, resumed and 2000 or 96)      -- habis pause: kuras paket menumpuk supaya posisi teman langsung terbaru
    if dikick or now - lastServer > MATI_MS then break end
    if resumed then afkSejak = now; afkPeringatan = false end   -- game sempat berhenti: bukan AFK
    if now - afkCek >= 200 then
      afkCek = now
      if AFK_KECUALI_ADMIN and ROLEPLAY.admin then
        afkSejak = now
      else
        local me = N.PLAYER_PED_ID()
        local x, y, z = N.GET_ENTITY_COORDS(me, true)
        local gerak = false
        if not afkRef then afkRef = { x = x, y = y, z = z }
        else
          local dx, dy, dz = x - afkRef.x, y - afkRef.y, z - afkRef.z
          if dx*dx + dy*dy + dz*dz > 2.25 then afkRef = { x = x, y = y, z = z }; gerak = true end   -- pindah > 1,5 m
        end
        if gerak or benar(N.IS_ENTITY_DEAD(me)) or adaInput() then   -- mati menunggu medis juga tidak dianggap AFK
          afkSejak = now; afkPeringatan = false
        elseif now - afkSejak >= AFK_MS then
          afk = true
          break
        elseif now - afkSejak >= AFK_PERINGATAN_MS and not afkPeringatan then
          afkPeringatan = true
          native.notify("roleplay: kamu terlihat AFK\ngerak atau tekan tombol, atau di-kick dalam " .. math.floor((AFK_MS - AFK_PERINGATAN_MS) / 1000) .. " detik")
        end
      end
    end
    if BLOKIR_MOD and now - lastCek >= CEK_MOD_MS then
      lastCek = now
      modMasuk = modulTerlarang()
      if modMasuk then break end
    end
    if now - lastPing >= PING_MS then lastPing = now; pingKirim = now; native.udp_send(MAGIC .. "L" .. id) end
    if now - lastSend >= SEND_MS then lastSend = now; sendState() end
    if now - lastSkin >= SKIN_CEK_MS then lastSkin = now; kirimSkin() end
    updateRemote(now)
    if PVP and PVP.tick then
      local ok, e = pcall(PVP.tick, now)
      if not ok then log("roleplay: PVP.tick error: " .. tostring(e)) end
    end
    Wait(0)
  end
  keStoryMode()
end)
