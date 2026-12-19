-- lucky_menu.lua: port resource FiveM "lucky_menu" (roda radial wheelnav + NUI) untuk PS4, aktif selama mode Roleplay.
-- PS4 tidak punya NUI/HTML, jadi roda digambar dengan DRAW_RECT + teks game (ikon dari assets/menu/*.png lewat
-- tools/embed_menu.py -> ikon_menu.lua, dimuat sebelum file ini lewat embed.txt).
--
-- Tombol:
--   Buka / tutup : tekan R3 (klik stik kanan). Di kendaraan yang tampil roda kendaraan, di luar kendaraan roda utama.
--                  (R3 bawaan game = melihat ke belakang; selama mode Roleplay aksi itu dimatikan supaya tidak bentrok)
--   Di dalam     : stik kiri arahkan ke irisan / D-pad kiri-kanan pindah irisan, X pilih, O kembali (di roda pertama = tutup),
--                  Segitiga = hentikan animasi. Roda dengan dua cincin (Animasi): stik didorong penuh = cincin luar,
--                  setengah = cincin dalam, atau D-pad atas / bawah ganti cincin.
--
-- Isi (sama dengan config.lua / radialmenu.lua / commands.lua aslinya):
--   Utama      : Pakaian, Animasi, Dokumen, Tagihan, ID Card, Kendaraan  (Telepon dan Inventory sengaja tidak dipakai)
--   Kendaraan  : Rumah (= roda utama), Pindah kursi, Mesin, Pintu, Bagasi, Kap mesin
--   Pintu      : 4 pintu.   Kendaraan (dekat mobil): kunci (hanya kendaraan PRIBADI hasil beli dealer), bagasi.
--   Bagasi     : membuka pintu bagasi + inventory (kiri = pemain, kanan = isi bagasi). Berlaku untuk SEMUA kendaraan, termasuk milik pemain
--                lain; isi bagasi dipegang relay.py dan dipakai bersama (INVENTORY.bukaBagasi di inventory.lua).   ID Card: cek / tunjukkan KTP, SIM, dan lisensi senjata (port jsfour-idcard)
--   Pakaian    : lepas / pasang topi, kacamata, earphone, baju, celana, sepatu, topeng; "Pakaian" = pasang semua lagi
--   Animasi    : 18 emote (perintah "e <nama>" milik dpemotes aslinya, di sini diputar langsung)
--
-- Yang TIDAK ada di PS4 (resource aslinya memanggil skrip lain yang tidak ikut): Dokumen, Tagihan -> hanya pesan.
-- Menu "me" / "do" di config aslinya sudah dikomentari (tidak bisa dibuka), jadi tidak ikut dibuat.
--
-- Skrip lain: LUCKY_MENU.terbuka()

local N = Native

---------------------------------------------------------------- pengaturan
local TOMBOL_R3     = { 26, 79 }   -- INPUT_LOOK_BEHIND (jalan kaki) / INPUT_VEH_LOOK_BEHIND (di kendaraan) = klik stik kanan
local TOMBOL_PILIH  = 201          -- X
local TOMBOL_BATAL  = 202          -- O
local TOMBOL_STOP   = 204          -- Segitiga (hentikan animasi)
local TOMBOL_JUMP   = 22           -- Kotak: menghentikan animasi yang sedang diputar
local JARAK_MOBIL   = 6.0          -- meter ke mobil terdekat (kunci / bagasi)
local BAGASI_CEK_KUNCI = true    -- true = bagasi kendaraan yang terkunci (lihat menu Kunci) tidak bisa dibuka
local ASPECT        = 16 / 9
local GRACE_MS      = 250          -- abaikan tombol sesaat setelah menu terbuka
local SUARA_SET, SUARA_NAMA = "HUD_AMMO_SHOP_SOUNDSET", "NAV"

-- warna dari config.lua aslinya: default hitam 0.40, hover #0090ff 0.60
local WARNA_TILE  = { 0, 0, 0, 102 }
local WARNA_HOVER = { 0, 144, 255, 153 }

---------------------------------------------------------------- alat bantu
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end
local function sekarat() return KEMATIAN ~= nil and KEMATIAN.sekarat end
local function tekan(c) return ya(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c)) end
local function me() return N.PLAYER_PED_ID() end
local function ada(e) return e ~= nil and e ~= 0 and ya(N.DOES_ENTITY_EXIST(e)) end
local function lapor(s) native.notify(s) end
local function samaModel(a, b)
  local ia, ib = math.tointeger(a), math.tointeger(b)
  return ia ~= nil and ib ~= nil and (ia & 0xFFFFFFFF) == (ib & 0xFFFFFFFF)
end
local function suara() N.PLAY_SOUND_FRONTEND(-1, SUARA_NAMA, SUARA_SET, true) end

local function tekanR3()
  for _, c in ipairs(TOMBOL_R3) do if tekan(c) then return true end end
  return false
end

local function muatAnim(dict)
  N.REQUEST_ANIM_DICT(dict)
  local t = GetGameTimer()
  while not ya(N.HAS_ANIM_DICT_LOADED(dict)) and GetGameTimer() - t < 2000 do Wait(0) end
  return ya(N.HAS_ANIM_DICT_LOADED(dict))
end

local function disini()
  local ped = me()
  return ped, ya(N.IS_PED_IN_ANY_VEHICLE(ped, false))
end

local function kendaraanDekat()
  local ped, dalam = disini()
  if dalam then
    local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
    if ada(v) then return v end
    return nil
  end
  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  local v = N.GET_CLOSEST_VEHICLE(x, y, z, JARAK_MOBIL, 0, 70)
  if ada(v) then return v end
  return nil
end

---------------------------------------------------------------- ikon (kotak warna dari ikon_menu.lua)
local ALFABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
local IDX64 = {}
for i = 1, #ALFABET do IDX64[ALFABET:sub(i, i)] = i - 1 end
local cacheIkon = {}

local function muatIkon(nama, tingkat)
  local d, tg = RECTB.data(IKON_MENU and IKON_MENU[nama], tingkat)
  if not d then return nil end
  local key = nama .. "|" .. tg
  local c = cacheIkon[key]
  if c ~= nil then return c or nil end
  local pal = {}
  for i = 1, #d[3], 6 do
    pal[#pal + 1] = { tonumber(d[3]:sub(i, i + 1), 16), tonumber(d[3]:sub(i + 2, i + 3), 16), tonumber(d[3]:sub(i + 4, i + 5), 16) }
  end
  c = { d[1], d[2] }
  local s = d[4]
  for i = 1, #s, 5 do
    local w = pal[IDX64[s:sub(i + 4, i + 4)] + 1]
    if w then
      c[#c + 1] = { IDX64[s:sub(i, i)], IDX64[s:sub(i + 1, i + 1)], IDX64[s:sub(i + 2, i + 2)], IDX64[s:sub(i + 3, i + 3)], w[1], w[2], w[3] }
    end
  end
  cacheIkon[key] = c
  return c
end

---------------------------------------------------------------- gambar
local function rectC(cx, cy, w, h, r, g, b, a) N.DRAW_RECT(cx, cy, w, h, r, g, b, a) end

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

-- teks tanpa outline untuk kartu terang
local function teksKartu(str, x, y, skala, r, g, b, kiri)
  N.SET_TEXT_FONT(4)
  N.SET_TEXT_SCALE(skala, skala)
  N.SET_TEXT_COLOUR(r, g, b, 255)
  N.SET_TEXT_CENTRE(not kiri)
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(str)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x, y)
end

-- tingkat detail ikon (k/t/s/b) diisi gambarRoda() tiap frame sesuai sisa jatah DRAW_RECT (lihat rectbudget.lua)
local tierUmum, tierSorot = "t", "t"

local function gambarIkon(nama, cx, cy, tw, th, tingkat)
  local ik = muatIkon(nama, tingkat)
  if not ik then return end
  local gw, gh = ik[1], ik[2]
  local sy = math.min(th * 0.80 / gh, tw * 0.80 * ASPECT / gw)   -- tinggi satu petak (satuan layar)
  local sx = sy / ASPECT
  local l0, t0 = cx - gw * sx / 2, cy - gh * sy / 2
  for i = 3, #ik do
    local r = ik[i]
    -- lebih besar sedikit (0.0004) supaya tidak ada celah garis antar kotak
    rectC(l0 + (r[1] + r[3] / 2) * sx, t0 + (r[2] + r[4] / 2) * sy, r[3] * sx + 0.0004, r[4] * sy + 0.0004, r[5], r[6], r[7], 255)
  end
end

local function gambarTile(cx, cy, tw, th, it, hover)
  local b = hover and 255 or 0
  rectC(cx, cy, tw + 0.003 / ASPECT * 2, th + 0.003 * 2, b, b, b, hover and 235 or 150)   -- bingkai
  local c = hover and WARNA_HOVER or WARNA_TILE
  rectC(cx, cy, tw, th, 22, 28, 36, 170)                                                    -- alas gelap (ikon terang terlihat jelas)
  rectC(cx, cy, tw, th, c[1], c[2], c[3], c[4])
  if it.ikon then gambarIkon(it.ikon, cx, cy, tw, th, hover and tierSorot or tierUmum)
  else teks(string.upper(it.nama), cx, cy - 0.013, 0.30, 255) end
end

---------------------------------------------------------------- aksi: pakaian
-- Perlengkapan yang dilepas disimpan di sini supaya bisa dipasang lagi (per model ped).
local MP_M, MP_F = native.joaat("mp_m_freemode_01"), native.joaat("mp_f_freemode_01")
local TELANJANG = {
  m = { [1] = 0, [3] = 15, [4] = 21, [6] = 34, [8] = 15, [11] = 15 },
  f = { [1] = 0, [3] = 15, [4] = 15, [6] = 35, [8] = 15, [11] = 15 },
}
-- nama -> daftar bagian. "k" = komponen (SET_PED_COMPONENT_VARIATION), "p" = prop (SET_PED_PROP_INDEX)
local BAGIAN = {
  topi     = { { "p", 0 } },
  kacamata = { { "p", 1 } },
  earphone = { { "p", 2 } },
  topeng   = { { "k", 1 } },
  baju     = { { "k", 11 }, { "k", 8 }, { "k", 3 } },
  celana   = { { "k", 4 } },
  sepatu   = { { "k", 6 } },
}
local NAMA_BAGIAN = { topi = "topi", kacamata = "kacamata", earphone = "earphone", topeng = "topeng",
                      baju = "baju", celana = "celana", sepatu = "sepatu" }
local disimpan, modelDisimpan = {}, nil

local function polosan(ped, id)
  local m = N.GET_ENTITY_MODEL(ped)
  local t = samaModel(m, MP_M) and TELANJANG.m or (samaModel(m, MP_F) and TELANJANG.f or nil)
  return t and t[id] or 0     -- ped bukan freemode: drawable 0 (tebakan terbaik)
end

local function lepasPasang(nama)
  local ped = me()
  local model = N.GET_ENTITY_MODEL(ped)
  if modelDisimpan ~= model then disimpan, modelDisimpan = {}, model end
  local simpan = disimpan[nama]
  if simpan then                                           -- pasang lagi
    for _, s in ipairs(simpan) do
      if s[1] == "p" then N.SET_PED_PROP_INDEX(ped, s[2], s[3], s[4], true)
      else N.SET_PED_COMPONENT_VARIATION(ped, s[2], s[3], s[4], s[5]) end
    end
    disimpan[nama] = nil
    lapor("Memasang " .. NAMA_BAGIAN[nama])
    return
  end
  local sv, ada_ = {}, false
  for _, b in ipairs(BAGIAN[nama]) do
    if b[1] == "p" then
      local d = N.GET_PED_PROP_INDEX(ped, b[2])
      if d and d >= 0 then
        sv[#sv + 1] = { "p", b[2], d, N.GET_PED_PROP_TEXTURE_INDEX(ped, b[2]) }
        N.CLEAR_PED_PROP(ped, b[2])
        ada_ = true
      end
    else
      local d = N.GET_PED_DRAWABLE_VARIATION(ped, b[2])
      local nude = polosan(ped, b[2])
      if d ~= nude then
        sv[#sv + 1] = { "k", b[2], d, N.GET_PED_TEXTURE_VARIATION(ped, b[2]), N.GET_PED_PALETTE_VARIATION(ped, b[2]) }
        N.SET_PED_COMPONENT_VARIATION(ped, b[2], nude, 0, 0)
        ada_ = true
      end
    end
  end
  if ada_ then
    disimpan[nama] = sv
    lapor("Melepas " .. NAMA_BAGIAN[nama])
  else
    lapor("Kamu tidak memakai " .. NAMA_BAGIAN[nama])
  end
end

local function pasangSemua()
  local ada_ = false
  for nama in pairs(disimpan) do ada_ = true end
  if not ada_ then lapor("Semua pakaian sudah terpasang") return end
  local daftar = {}
  for nama in pairs(disimpan) do daftar[#daftar + 1] = nama end
  for _, nama in ipairs(daftar) do lepasPasang(nama) end
end

---------------------------------------------------------------- aksi: animasi
-- { dict, anim, flag, lama ms (-1 = sampai dihentikan) }  atau { scenario = "..." }
-- flag: 0 sekali (seluruh badan), 1 ulang (seluruh badan), 48 sekali (badan atas), 49 ulang (badan atas, tetap bisa jalan)
local EMOTE = {
  no         = { "gestures@m@standing@casual", "gesture_no_way", 48, 2000 },
  cheer      = { "amb@world_human_cheering@male_a", "base", 1, -1 },
  slowclap   = { "anim@mp_player_intcelebrationmale@slow_clap", "slow_clap", 0, 3500 },
  foldarms2  = { "anim@amb@nightclub@peds@", "rcmme_amanda1_stand_loop_cop", 49, -1 },
  leanwall   = { scenario = "WORLD_HUMAN_LEANING" },
  gangsign   = { "mp_player_int_uppergang_sign_a", "mp_player_int_gang_sign_a", 49, -1 },
  gangsign2  = { "mp_player_int_uppergang_sign_b", "mp_player_int_gang_sign_b", 49, -1 },
  salute     = { "mp_player_int_uppersalute", "mp_player_int_salute", 49, -1 },
  finger     = { "mp_player_int_upperfinger", "mp_player_int_finger", 49, -1 },
  peace      = { "mp_player_int_upperpeace_sign", "mp_player_int_peace_sign", 49, -1 },
  facepalm   = { "anim@mp_player_intcelebrationmale@face_palm", "face_palm", 48, 2800 },
  damn       = { "gestures@m@standing@casual", "gesture_damn", 48, 2000 },
  fallover   = { "random@drunk_driver_1", "drunk_fall_over", 0, 4000 },
  fallover2  = { "missfam5_blackout", "pass_out", 0, 5000 },
  countdown  = { "random@street_race", "grid_girl_race_start", 0, 4500 },
  holster    = { "move_m@intimidation@cop@unarmed", "idle", 49, -1 },
  copbeacon  = { scenario = "WORLD_HUMAN_CAR_PARK_ATTENDANT" },
}

local emoteAktif = nil          -- { penuh = bool, mulai = ms, lama = ms } selama animasi dari menu ini jalan

local function hentikanEmote()
  if not emoteAktif then return end
  emoteAktif = nil
  N.CLEAR_PED_TASKS(me())
end

local function mainkanEmote(nama)
  local e = EMOTE[nama]
  local ped, dalam = disini()
  if not e then return end
  if dalam then lapor("Animasi tidak bisa dipakai di dalam kendaraan") return end
  if sekarat() then return end
  hentikanEmote()
  if e.scenario then
    N.CLEAR_PED_TASKS(ped)
    N.TASK_START_SCENARIO_IN_PLACE(ped, e.scenario, 0, true)
    emoteAktif = { nama = nama, penuh = true, mulai = GetGameTimer(), lama = -1 }
    return
  end
  if not muatAnim(e[1]) then lapor("Animasi " .. nama .. " tidak tersedia") return end
  N.TASK_PLAY_ANIM(ped, e[1], e[2], 8.0, -8.0, e[4], e[3], 0.0, false, false, false)
  emoteAktif = { nama = nama, penuh = (e[3] == 0 or e[3] == 1), mulai = GetGameTimer(), lama = e[4] }
end

-- animasi berhenti: stik digerakkan (animasi seluruh badan) / Kotak (semua) / kendaraan / mati
CreateThread(function()
  while true do
    if emoteAktif then
      local e = emoteAktif
      local ped, dalam = disini()
      if not aktif() or dalam or sekarat() then emoteAktif = nil
      elseif e.lama > 0 and GetGameTimer() - e.mulai > e.lama + 300 then emoteAktif = nil
      elseif GetGameTimer() - e.mulai > 600 then
        local sx, sy = N.GET_CONTROL_NORMAL(0, 30) or 0.0, N.GET_CONTROL_NORMAL(0, 31) or 0.0
        local gerak = e.penuh and (math.abs(sx) > 0.35 or math.abs(sy) > 0.35)
        if gerak or ya(N.IS_CONTROL_JUST_PRESSED(0, TOMBOL_JUMP)) then
          N.DISABLE_CONTROL_ACTION(0, TOMBOL_JUMP, true)
          hentikanEmote()
        end
      end
    end
    Wait(0)
  end
end)

---------------------------------------------------------------- aksi: kendaraan
local function pintu(idx, nama)
  local v = kendaraanDekat()
  if not v then lapor("Tidak ada kendaraan di dekatmu") return end
  if (N.GET_VEHICLE_DOOR_ANGLE_RATIO(v, idx) or 0.0) > 0.1 then N.SET_VEHICLE_DOOR_SHUT(v, idx, false)
  else N.SET_VEHICLE_DOOR_OPEN(v, idx, false, false) end
end

local function mesin()
  local ped, dalam = disini()
  if not dalam then lapor("Kamu tidak di dalam kendaraan") return end
  local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
  if N.GET_PED_IN_VEHICLE_SEAT(v, -1, false) ~= ped then lapor("Hanya pengemudi yang bisa menyalakan mesin") return end
  local hidup = ya(N.GET_IS_VEHICLE_ENGINE_RUNNING(v))
  N.SET_VEHICLE_ENGINE_ON(v, not hidup, false, true)
  lapor(hidup and "Mesin dimatikan" or "Mesin dinyalakan")
end

local function geserKursi()
  local ped, dalam = disini()
  if not dalam then lapor("Kamu tidak di dalam kendaraan") return end
  N.TASK_SHUFFLE_TO_NEXT_VEHICLE_SEAT(ped, N.GET_VEHICLE_PED_IS_IN(ped, false), 0)
end

-- kendaraan pribadi = hasil beli di dealer, tercatat di VEHICLESHOP.milik() (disimpan di database PC lewat roleplay.lua).
-- Sama dengan cek kendaraanPribadi() di garasi.lua: entitas yang dikeluarkan dealer / garasi, atau plat + model cocok daftar milik.
-- Seluruhnya data lokal di PS4, relay.py tidak perlu diubah.
local function kendaraanPribadi(v)
  if not (VEHICLESHOP and VEHICLESHOP.milik and VEHICLESHOP.diLuar and VEHICLESHOP.platKeAngka and VEHICLESHOP.platKendaraan) then
    return false
  end
  for _, e in pairs(VEHICLESHOP.diLuar()) do
    if e == v then return true end
  end
  local angka = VEHICLESHOP.platKeAngka(VEHICLESHOP.platKendaraan(v))
  if not angka then return false end
  local model = N.GET_ENTITY_MODEL(v)
  for _, k in ipairs(VEHICLESHOP.milik()) do
    if k.plat == angka and samaModel(k.model, model) then return true end
  end
  return false
end

local function kunci()
  local v = kendaraanDekat()
  if not v then lapor("Tidak ada kendaraan di dekatmu") return end
  if not kendaraanPribadi(v) then lapor("Ini bukan kendaraan pribadimu") return end
  local st = N.GET_VEHICLE_DOOR_LOCK_STATUS(v)
  if st == 2 or st == 4 then
    N.SET_VEHICLE_DOORS_LOCKED(v, 1); lapor("Kendaraan dibuka")
  else
    N.SET_VEHICLE_DOORS_LOCKED(v, 2); lapor("Kendaraan dikunci")
  end
end

-- Bagasi: buka pintu bagasi lalu inventory (pemain + kendaraan). Pintu menutup sendiri saat inventory ditutup
-- (kecuali sebelumnya memang sudah terbuka). Berlaku untuk semua kendaraan: kunci bagasi di relay = "<model>-<PLAT>".
local function kunciBagasi(v)
  if not (VEHICLESHOP and VEHICLESHOP.platKendaraan) then return nil end
  local teksPlat = VEHICLESHOP.platKendaraan(v)
  local plat = (tostring(teksPlat):upper():gsub("[^A-Z0-9]", "")):sub(1, 8)
  if plat == "" then return nil end
  local model = math.tointeger(N.GET_ENTITY_MODEL(v))
  if not model then return nil end
  return string.format("%d-%s", model & 0xFFFFFFFF, plat), tostring(teksPlat)
end

local function bagasi()
  local v = kendaraanDekat()
  if not v then lapor("Tidak ada kendaraan di dekatmu") return end
  if not (INVENTORY and INVENTORY.bukaBagasi) then lapor("Bagasi belum siap") return end
  local key, teksPlat = kunciBagasi(v)
  if not key then lapor("Plat kendaraan tidak terbaca") return end
  if BAGASI_CEK_KUNCI then
    local st = N.GET_VEHICLE_DOOR_LOCK_STATUS(v)
    if st == 2 or st == 4 then lapor("Kendaraan terkunci") return end
  end
  local sudahTerbuka = (N.GET_VEHICLE_DOOR_ANGLE_RATIO(v, 5) or 0.0) > 0.1
  if not INVENTORY.bukaBagasi(key, teksPlat) then lapor("Inventory tidak bisa dibuka sekarang") return end
  N.SET_VEHICLE_DOOR_OPEN(v, 5, false, false)
  CreateThread(function()
    while INVENTORY.terbuka() and aktif() do Wait(100) end
    if not sudahTerbuka and ada(v) then N.SET_VEHICLE_DOOR_SHUT(v, 5, false) end
  end)
end

---------------------------------------------------------------- aksi: kartu identitas
-- Setara jsfour-idcard (users: firstname/lastname, dateofbirth, sex, height; user_licenses: drive / drive_bike / drive_truck / weapon).
-- PS4 tidak punya database ESX, jadi: nama + ID dari ROLEPLAY, jenis kelamin dari model ped, sedangkan tanggal lahir dan
-- tinggi badan dibuat DETERMINISTIK dari nama + ID (selalu sama untuk karakter yang sama, tanpa perlu disimpan).
local function hashTeks(str)
  local h = 5381
  for i = 1, #str do h = (h * 33 + str:byte(i)) & 0x7FFFFFFF end
  return h
end

local function dataSaya()
  local nama = (ROLEPLAY.nama and ROLEPLAY.nama()) or "Warga"
  local id = (ROLEPLAY.id and ROLEPLAY.id()) or 0
  local job = (JOB and JOB.job and JOB.job()) or 0
  local namaJob = (job > 0 and JOB.namaJob and JOB.namaJob(job)) or "Pengangguran"
  return tostring(nama), tostring(id), tostring(namaJob)
end

-- { lahir = "DD/MM/YYYY", kelamin = "Laki-laki" | "Perempuan", tinggi = "175 cm" }
local function identitas(nama, id)
  local perempuan = samaModel(N.GET_ENTITY_MODEL(me()), MP_F)
  local h = hashTeks(nama .. "|" .. id)
  local tahun, bulan, hari = 1970 + h % 33, 1 + (h // 33) % 12, 1 + (h // 400) % 28
  local tinggi = (perempuan and 152 or 164) + (h // 11200) % 26
  return {
    lahir = string.format("%02d/%02d/%04d", hari, bulan, tahun),
    kelamin = perempuan and "Perempuan" or "Laki-laki",
    tinggi = tostring(tinggi) .. " cm",
  }
end

-- kategori SIM (jsfour: drive = car, drive_bike = bike, drive_truck = truck). Mobil selalu; Motor kalau punya motor
-- dari dealer (VEHICLESHOP.milik). Kategori truk belum dipakai (belum ada data lisensi truk di PS4).
local function kategoriDaftar()
  local daftar = { "Mobil" }
  if VEHICLESHOP and VEHICLESHOP.milik and N.IS_THIS_MODEL_A_BIKE then
    for _, k in ipairs(VEHICLESHOP.milik()) do
      local m = math.tointeger(k.model)
      if m and ya(N.IS_THIS_MODEL_A_BIKE(m & 0xFFFFFFFF)) then daftar[#daftar + 1] = "Motor"; break end
    end
  end
  return daftar
end

local function kategoriSim() return table.concat(kategoriDaftar(), ", ") end

local kartuAktif = false

-- Gambar latar kartu (ikon_kartu.lua, dari assets/kartu/*.png jsfour-idcard) -> kotak warna. Format: x,y,lebar,tinggi 2 karakter, warna 1 karakter.
local cacheKartu = {}
local function muatKartu(nama)
  local c = cacheKartu[nama]
  if c ~= nil then return c or nil end
  local d = IKON_KARTU and IKON_KARTU[nama]
  if not d then cacheKartu[nama] = false; return nil end
  local pal = {}
  for i = 1, #d[3], 6 do
    pal[#pal + 1] = { tonumber(d[3]:sub(i, i + 1), 16), tonumber(d[3]:sub(i + 2, i + 3), 16), tonumber(d[3]:sub(i + 4, i + 5), 16) }
  end
  c = { d[1], d[2] }
  local s = d[4]
  local function dua(i) return IDX64[s:sub(i, i)] * 64 + IDX64[s:sub(i + 1, i + 1)] end
  for i = 1, #s, 9 do
    local w = pal[IDX64[s:sub(i + 8, i + 8)] + 1]
    if w then c[#c + 1] = { dua(i), dua(i + 2), dua(i + 4), dua(i + 6), w[1], w[2], w[3] } end
  end
  cacheKartu[nama] = c
  return c
end

-- Ukuran kartu sama dengan jsfour: 457 x 272 piksel. Semua posisi di bawah dalam piksel kartu asli (CSS style.css jsfour-idcard).
local KARTU_W = 0.30
local KARTU_H = KARTU_W * 272 / 457 * ASPECT

-- Mode HD: gambar kartu asli (457x272) dipasang sebagai texture dictionary "kartu_id" (idcard / license / firearm),
-- digambar dengan DRAW_SPRITE (tidak memakan jatah ~400 DRAW_RECT per frame). Cara membuatnya: tools/buat_tekstur_kartu.py.
-- Kalau dictionary belum terpasang di game, otomatis jatuh kembali ke kotak warna (ikon_kartu.lua).
local DICT_KARTU = "kartu_id"
local spriteKartu = nil          -- nil = belum dicoba, true = siap, false = tidak ada
local versiDlcDicoba = -1          -- UNDUH_DLC.versi saat terakhir dicoba: dicoba lagi kalau ada paket DLC baru terpasang
local function siapkanSprite()
  local vd = UNDUH_DLC and UNDUH_DLC.versi or 0
  if spriteKartu ~= nil and (spriteKartu or vd == versiDlcDicoba) then return spriteKartu end
  versiDlcDicoba = vd
  spriteKartu = false
  N.REQUEST_STREAMED_TEXTURE_DICT(DICT_KARTU, false)
  local t = GetGameTimer()
  while GetGameTimer() - t < 1500 do
    if N.HAS_STREAMED_TEXTURE_DICT_LOADED(DICT_KARTU) then spriteKartu = true break end
    Wait(0)
  end
  return spriteKartu
end

local function gambarKartu(nama, kiri, atas)
  if spriteKartu then
    N.DRAW_SPRITE(DICT_KARTU, nama, kiri + KARTU_W / 2, atas + KARTU_H / 2, KARTU_W, KARTU_H, 0.0, 255, 255, 255, 255)
    return
  end
  local k = muatKartu(nama)
  if not k then return end
  local sx, sy = KARTU_W / k[1], KARTU_H / k[2]
  for i = 3, #k do
    local r = k[i]
    rectC(kiri + (r[1] + r[3] / 2) * sx, atas + (r[2] + r[4] / 2) * sy, r[3] * sx + 0.0004, r[4] * sy + 0.0004, r[5], r[6], r[7], 255)
  end
end

-- teks di posisi piksel kartu: px, py = pojok kiri-atas teks (atau titik tengah bila tengah = true), ukuran dalam piksel CSS
local function teksPx(str, kiri, atas, px, py, ukuran, warna, font, tengah)
  local tinggi = ukuran * KARTU_H / 272
  N.SET_TEXT_FONT(font or 4)
  local skala = tinggi / (font == 1 and 0.060 or 0.0455)
  N.SET_TEXT_SCALE(skala, skala)
  N.SET_TEXT_COLOUR(warna[1], warna[2], warna[3], 255)
  N.SET_TEXT_CENTRE(tengah and true or false)
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(str)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(kiri + px * KARTU_W / 457, atas + py * KARTU_H / 272 - tinggi * 0.12)
end

-- jenis: "ktp" | "sim" | "senjata". Tampil sampai O / X ditekan atau 7 detik.
-- Tata letak mengikuti jsfour-idcard: nama (144,54) 18px; tgl lahir / kelamin / tinggi (144 / 234 / 294, 109); daftar lisensi (374,109);
-- tanda tangan (152,177) font tulisan tangan. Teks tetap pada gambar asli digambar ulang karena kotak warna tidak cukup tajam untuk huruf kecil.
local function lihatKartu(jenis, data)
  if kartuAktif then return end
  kartuAktif = true
  local nama, d, daftarLisensi
  if data then                                   -- kartu milik pemain lain yang ditunjukkan kepadaku
    nama, d, daftarLisensi = data.nama, data, data.lisensi
  else
    local id
    nama, id = dataSaya()
    d = identitas(nama, id)
    daftarLisensi = kategoriDaftar()
  end
  siapkanSprite()
  local mulai = GetGameTimer()
  local kiri, atas = 0.5 - KARTU_W / 2, 0.5 - KARTU_H / 2
  local gambar = jenis == "ktp" and "idcard" or (jenis == "sim" and "license" or "firearm")
  local NAMA = nama:upper()
  local HIT, ABU, SAMAR, EMAS, EMASGELAP = { 20, 20, 20 }, { 158, 158, 158 }, { 40, 40, 40 }, { 220, 205, 130 }, { 214, 170, 90 }
  local PUTIH = { 255, 255, 255 }
  local lisensi = {}
  if jenis == "sim" then
    for _, k in ipairs(daftarLisensi) do lisensi[#lisensi + 1] = k:upper() end
  end
  while GetGameTimer() - mulai < 7000 and aktif() and not sekarat() do
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    rectC(0.5, 0.5, KARTU_W + 0.006 / ASPECT, KARTU_H + 0.012, 20, 20, 20, 160)   -- bayangan tipis
    gambarKartu(gambar, kiri, atas)
    local function T(str, px, py, uk, w, f, c) teksPx(str, kiri, atas, px, py, uk, w, f, c) end
    if spriteKartu then
      -- teks tetap sudah ada pada gambar HD; hanya data pemilik yang digambar
    elseif jenis == "ktp" then
      T("KARTU TANDA PENDUDUK", 225, 4, 17, HIT, 4, true)
      T("INDONESIA", 225, 20, 17, HIT, 4, true)
      T("TANGGAL LAHIR", 144, 97, 10, HIT); T("KELAMIN", 232, 97, 10, HIT); T("TINGGI", 291, 97, 10, HIT)
      T("TANDA TANGAN", 144, 141, 10, HIT)
      T("BERLAKU SEUMUR HIDUP", 88, 199, 9, HIT)
      T("KARTU TANDA PENDUDUK INI RESMI DIKELUARKAN PEMERINTAH", 88, 212, 8.5, HIT)
      T("MENJADI BUKTI BAHWA YANG BERSANGKUTAN MEMILIKI HAK DAN KEWAJIBAN", 88, 224, 8.5, HIT)
      T("SEBAGAI WARGA", 88, 236, 8.5, HIT)
    elseif jenis == "sim" then
      T("SURAT IZIN MENGEMUDI", 50, 13, 18, PUTIH)
      T("KEPOLISIAN RIAU", 280, 17, 14, { 255, 215, 0 })
      T("TANGGAL LAHIR", 144, 97, 10, HIT); T("KELAMIN", 232, 97, 10, HIT); T("TINGGI", 291, 97, 10, HIT); T("LICENSES", 371, 97, 10, HIT)
      T("TANDA TANGAN", 144, 141, 10, HIT)
      T("BERLAKU SEUMUR HIDUP", 110, 201, 9, HIT)
      T("SURAT IZIN MENGEMUDI DITERBITKAN OLEH KEPOLISIAN", 110, 213, 8.5, HIT)
      T("DAPAT DICABUT APABILA YANG BERSANGKUTAN TIDAK MENAATI LALU LINTAS", 110, 224, 8.5, HIT)
      T("DI KOTA", 110, 235, 8.5, HIT)
    else
      T("GOVERNMENT OF INDONESIA", 17, 11, 8, EMASGELAP)
      T("INDONESIA", 17, 22, 15, PUTIH)
      T("FIREARMS LICENSE", 100, 22, 15, EMAS)
      T("DATE OF BIRTH", 144, 97, 10, PUTIH)
      T("SIGNATURE", 144, 141, 10, PUTIH)
      T("EXPIRES FEB 2030", 144, 204, 10, PUTIH)
      T("THIS IDENTIFICATION CARD HAS BEEN ISSUED BY THE LOS SANTOS GOVERNMENT.", 147, 231, 6, { 150, 140, 130 })
      T("IF YOU'RE NOT THE OWNER OF THIS CARD PLEASE CUT IT IN HALF OR RETURN IT AT THE", 147, 239, 6, { 150, 140, 130 })
      T("NEAREST POLICE STATION. THIS IS JUST A RANDOM TEXT THAT NO ONE WILL READ.", 147, 247, 6, { 150, 140, 130 })
    end
    -- data pemilik (posisi sama dengan jsfour)
    T(NAMA, 144, 54, 18, jenis == "senjata" and { 217, 217, 217 } or SAMAR)
    T(d.lahir, 144, 109, 12, jenis == "senjata" and { 217, 217, 217 } or ABU)
    if jenis ~= "senjata" then
      T(d.kelamin:upper(), 234, 109, 12, ABU)
      T(d.tinggi:upper(), 294, 109, 12, ABU)
      for i, l in ipairs(lisensi) do T(l, 374, 109 + (i - 1) * 18, 12, ABU) end
    end
    T(nama, 152, 174, 22, jenis == "senjata" and { 217, 217, 217 } or { 177, 177, 119 }, 1)
    teks("O: tutup", 0.5, 0.5 + KARTU_H / 2 + 0.012, 0.30, 255)
    Wait(0)
    if GetGameTimer() - mulai > 300 and (tekan(TOMBOL_BATAL) or tekan(TOMBOL_PILIH)) then break end
  end
  kartuAktif = false
end

local terakhirTunjuk = -100000
local JARAK_TUNJUK = 5.0          -- meter: pemain lain harus sedekat ini untuk diperlihatkan kartu

-- pemain lain di sekitar (terdekat dulu): { id = ID relay, no = nomor ID di kota, nama =, jarak = }
local function pemainDekat()
  local hasil = {}
  if not (ROLEPLAY and ROLEPLAY.semua) then return hasil end
  local papan = {}
  for _, p in ipairs(ROLEPLAY.papan and ROLEPLAY.papan() or {}) do papan[tostring(p.id)] = p end
  for id, P in pairs(ROLEPLAY.semua()) do
    if P.remote and P.jarak and P.jarak <= JARAK_TUNJUK and not P.pergi then
      local info = papan[tostring(id)]
      hasil[#hasil + 1] = { id = tostring(id), no = info and info.no and tostring(info.no) or "?", nama = info and info.nama and tostring(info.nama) or "Warga", jarak = P.jarak }
    end
  end
  table.sort(hasil, function(a, b) return a.jarak < b.jarak end)
  return hasil
end

-- daftar pilihan kalau ada lebih dari satu pemain di sekitar. Atas/bawah pilih, X kirim, O batal. Hasil: item daftar atau nil.
local function pilihTarget(daftar, judul)
  local sel, mulai = 1, GetGameTimer()
  while GetGameTimer() - mulai < 20000 and aktif() and not sekarat() do
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    local H = 0.075 + #daftar * 0.040
    local W = 0.26
    rectC(0.5, 0.5, W + 0.006 / ASPECT, H + 0.012, 20, 20, 20, 230)
    rectC(0.5, 0.5, W, H, 30, 36, 46, 245)
    teks(judul, 0.5, 0.5 - H / 2 + 0.010, 0.40, 255)
    for i, it in ipairs(daftar) do
      local y = 0.5 - H / 2 + 0.055 + (i - 1) * 0.040
      if i == sel then rectC(0.5, y + 0.016, W - 0.012 / ASPECT, 0.036, WARNA_HOVER[1], WARNA_HOVER[2], WARNA_HOVER[3], 200) end
      teksKartu("ID " .. it.no, 0.5 - W / 2 + 0.014 / ASPECT, y, 0.36, 255, 255, 255, true)
      teksKartu(it.nama:sub(1, 16), 0.5 - W / 2 + 0.075, y, 0.36, 255, 255, 255, true)
      teksKartu(string.format("%.0f m", it.jarak), 0.5 + W / 2 - 0.045, y, 0.34, 200, 200, 200, true)
    end
    teks("ATAS/BAWAH: pilih   X: tunjukkan   O: batal", 0.5, 0.5 + H / 2 + 0.012, 0.28, 255)
    Wait(0)
    if tekan(172) or tekan(188) then sel = sel > 1 and sel - 1 or #daftar; suara() end
    if tekan(173) or tekan(187) then sel = sel < #daftar and sel + 1 or 1; suara() end
    if GetGameTimer() - mulai > 300 then
      if tekan(TOMBOL_BATAL) then return nil end
      if tekan(TOMBOL_PILIH) then return daftar[sel] end
    end
  end
  return nil
end

local function bersih(str, maks) return ((tostring(str):gsub("[^%w ]", "")):sub(1, maks)) end

-- pesan ke pemain tujuan (paket "J", huruf/angka/spasi, maks 80 karakter):
-- "kartu <k|s|g> <DDMMYYYY> <L|P> <tinggi cm> <bit kategori: 1 mobil, 2 motor> <nama>"
local function kirimKartu(jenis, target)
  local nama, id = dataSaya()
  local d = identitas(nama, id)
  local kode = jenis == "ktp" and "k" or (jenis == "sim" and "s" or "g")
  local kat = 1
  for _, k in ipairs(kategoriDaftar()) do if k == "Motor" then kat = kat + 2 end end
  ROLEPLAY.kirimJob(string.format("kartu %s %s %s %s %d %s", kode, d.lahir:gsub("/", ""), d.kelamin == "Perempuan" and "P" or "L",
    d.tinggi:match("%d+") or "170", kat, bersih(nama, 30)), target)
end

-- Tunjukkan kartu ke pemain lain di sekitar. Tidak ada pemain -> gagal. Satu pemain -> langsung dia. Banyak -> pilih per nomor ID.
local function tunjukkan(jenis)
  if kartuAktif then return end
  if GetGameTimer() - terakhirTunjuk < 2500 then lapor("Tunggu sebentar") return end
  local judulJenis = jenis == "ktp" and "KTP" or (jenis == "sim" and "SIM" or "LISENSI SENJATA")
  if ROLEPLAY and ROLEPLAY.mintaPapan and ROLEPLAY.versiPapan then      -- segarkan nama + nomor ID pemain (papan skor diisi relay hanya kalau diminta)
    local v = ROLEPLAY.versiPapan()
    ROLEPLAY.mintaPapan()
    local t = GetGameTimer()
    while ROLEPLAY.versiPapan() == v and GetGameTimer() - t < 600 do Wait(0) end
  end
  local dekat = pemainDekat()
  if #dekat == 0 then lapor("Tidak ada pemain di sekitar untuk diperlihatkan " .. judulJenis) return end
  local target = dekat[1]
  if #dekat > 1 then
    target = pilihTarget(dekat, "TUNJUKKAN " .. judulJenis .. " KE")
    if not target then return end
  end
  terakhirTunjuk = GetGameTimer()
  local ped, dalam = disini()
  if not dalam and muatAnim("mp_common") then
    N.TASK_PLAY_ANIM(ped, "mp_common", "givetake2_a", 3.5, -8.0, 2000, 48, 0.0, false, false, false)
  end
  kirimKartu(jenis, target.id)
  lapor("Menunjukkan " .. judulJenis .. " ke ID " .. target.no)
  lihatKartu(jenis)
end

---------------------------------------------------------------- data menu (urutan irisan searah jarum jam dari atas)
local function belum(nama, ket) return function() lapor(nama .. ": " .. ket) end end
local function emote(nama) return function() mainkanEmote(nama) end end
local function pakai(nama) return function() lepasPasang(nama) end end

local MENU = {}

MENU.utama = {
  judul = "MENU",
  ring = { { r = 0.29, tile = 0.15, item = {
    { ikon = "pakaian",   nama = "Pakaian",   sub = "pakaian" },
    { ikon = "animation", nama = "Animasi",   sub = "animasi" },
    { ikon = "document",  nama = "Dokumen",   aksi = belum("Dokumen", "belum tersedia di PS4") },
    { ikon = "billing",   nama = "Tagihan",   aksi = belum("Tagihan", "kirim lewat menu job (L1 + Segitiga)") },
    { ikon = "idcard",    nama = "ID Card",   sub = "idcard" },
    { ikon = "mobil",     nama = "Kendaraan", sub = "mobil" },
  } } },
}

MENU.kendaraan = {
  judul = "KENDARAAN",
  ring = { { r = 0.30, tile = 0.15, item = {
    { ikon = "home",       nama = "Rumah",        sub = "utama" },
    { ikon = "changeseat", nama = "Pindah kursi", aksi = geserKursi },
    { ikon = "engine",     nama = "Mesin",        aksi = mesin },
    { ikon = "doors",      nama = "Pintu",        sub = "pintu" },
    { ikon = "trunk",      nama = "Bagasi",       aksi = bagasi },
    { ikon = "hood",       nama = "Kap mesin",    aksi = function() pintu(4) end },
  } } },
}

MENU.pintu = {
  judul = "PINTU",
  ring = { { r = 0.27, tile = 0.15, item = {
    { ikon = "kembali",        nama = "Kembali",        kembali = true },
    { ikon = "kanan-depan",    nama = "Kanan depan",    aksi = function() pintu(1) end },
    { ikon = "kanan-belakang", nama = "Kanan belakang", aksi = function() pintu(3) end },
    { ikon = "kiri-belakang",  nama = "Kiri belakang",  aksi = function() pintu(2) end },
    { ikon = "kiri-depan",     nama = "Kiri depan",     aksi = function() pintu(0) end },
  } } },
}

MENU.mobil = {
  judul = "KENDARAAN",
  ring = { { r = 0.25, tile = 0.15, item = {
    { ikon = "kembali", nama = "Kembali",       kembali = true },
    { ikon = "key",     nama = "Kunci / buka",  aksi = kunci },
    { ikon = "trunke",  nama = "Bagasi",        aksi = bagasi },
  } } },
}

MENU.idcard = {
  judul = "ID CARD",
  ring = { { r = 0.30, tile = 0.15, item = {
    { ikon = "kembali",  nama = "Kembali",            kembali = true },
    { ikon = "cktp",     nama = "Lihat KTP",          aksi = function() lihatKartu("ktp") end },
    { ikon = "ktp",      nama = "Tunjukkan KTP",      aksi = function() tunjukkan("ktp") end },
    { ikon = "csim",     nama = "Lihat SIM",          aksi = function() lihatKartu("sim") end },
    { ikon = "sim",      nama = "Tunjukkan SIM",      aksi = function() tunjukkan("sim") end },
    { ikon = "csenjata", nama = "Lihat lisensi",      aksi = function() lihatKartu("senjata") end },
    { ikon = "senjata",  nama = "Tunjukkan lisensi",  aksi = function() tunjukkan("senjata") end },
  } } },
}

MENU.pakaian = {
  judul = "PAKAIAN",
  ring = { { r = 0.31, tile = 0.15, item = {
    { ikon = "pakaian",  nama = "Pasang semua", aksi = pasangSemua },
    { ikon = "earphone", nama = "Earphone",     aksi = pakai("earphone") },
    { ikon = "helm",     nama = "Topi / helm",  aksi = pakai("topi") },
    { ikon = "celana",   nama = "Celana",       aksi = pakai("celana") },
    { ikon = "baju",     nama = "Baju",         aksi = pakai("baju") },
    { ikon = "kacamata", nama = "Kacamata",     aksi = pakai("kacamata") },
    { ikon = "sandal",   nama = "Sepatu",       aksi = pakai("sepatu") },
    { ikon = "topeng",   nama = "Topeng",       aksi = pakai("topeng") },
  } } },
}

local function emoteItem(label, kode) return { nama = label, aksi = emote(kode) } end
MENU.animasi = {
  judul = "ANIMASI",
  ring = {
    { r = 0.165, tile = 0.075, lebar = 0.092, item = {
      emoteItem("NO", "no"), emoteItem("CHEER", "cheer"), emoteItem("CLAP", "slowclap"),
      emoteItem("FOLDARMS", "foldarms2"), emoteItem("LEAN", "leanwall"), emoteItem("GANG1", "gangsign"),
    } },
    { r = 0.375, tile = 0.075, lebar = 0.092, item = {
      emoteItem("SALUTE", "salute"), emoteItem("FINGER", "finger"), emoteItem("PEACE", "peace"),
      emoteItem("FACEPALM", "facepalm"), emoteItem("DAMN", "damn"), emoteItem("FALLOVER", "fallover"),
      emoteItem("FALLOVER2", "fallover2"), emoteItem("GANG1", "gangsign"), emoteItem("GANG2", "gangsign2"),
      emoteItem("COUNTDOWN", "countdown"), emoteItem("HOLSTER", "holster"), emoteItem("COPBEACON", "copbeacon"),
    } },
  },
}

---------------------------------------------------------------- roda
local terbuka = false
LUCKY_MENU = {}

-- dipakai gerak.lua untuk menyinkronkan ke pemain lain
function LUCKY_MENU.emote() return emoteAktif and emoteAktif.nama or nil end     -- nama emote yang sedang main (nil = tidak ada)
function LUCKY_MENU.def(nama) return EMOTE[nama] end                             -- definisi emote: { dict, anim, flag, lama } atau { scenario = }

local URUT_LEPAS = { "topi", "kacamata", "earphone", "topeng", "baju", "celana", "sepatu" }   -- urutan bit di paket "G"
function LUCKY_MENU.lepasMask()                       -- bitmask perlengkapan yang sedang kulepas
  local m = 0
  for i, nama in ipairs(URUT_LEPAS) do
    if disimpan[nama] then m = m | (1 << (i - 1)) end
  end
  return m
end
function LUCKY_MENU.terapkanLepas(ped, mask)          -- lepaskan perlengkapan sesuai mask dari ped pemain lain (tanpa menyimpannya)
  for i, nama in ipairs(URUT_LEPAS) do
    if (mask >> (i - 1)) & 1 == 1 then
      for _, b in ipairs(BAGIAN[nama]) do
        if b[1] == "p" then N.CLEAR_PED_PROP(ped, b[2])
        else N.SET_PED_COMPONENT_VARIATION(ped, b[2], polosan(ped, b[2]), 0, 0) end
      end
    end
  end
end
function LUCKY_MENU.terbuka() return terbuka end

-- kartu pemain lain yang ditunjukkan kepadaku (dipanggil job.lua dari pesan "kartu ..."). isi: "<k|s|g> <DDMMYYYY> <L|P> <tinggi> <kat> <nama>"
function LUCKY_MENU.terimaKartu(isi)
  if kartuAktif or not aktif() or sekarat() then return end
  local kode, tgl, kel, tinggi, kat, nama = tostring(isi):match("^(%a) (%d%d%d%d%d%d%d%d) (%a) (%d+) (%d) (.+)$")
  if not kode then return end
  local jenis = kode == "k" and "ktp" or (kode == "s" and "sim" or (kode == "g" and "senjata" or nil))
  if not jenis then return end
  local k = tonumber(kat) or 1
  local lisensi = { "Mobil" }
  if k >= 3 then lisensi[2] = "Motor" end
  local data = { nama = bersih(nama, 30), lahir = tgl:sub(1, 2) .. "/" .. tgl:sub(3, 4) .. "/" .. tgl:sub(5), kelamin = kel == "P" and "Perempuan" or "Laki-laki",
                 tinggi = bersih(tinggi, 3) .. " cm", lisensi = lisensi }
  suara()
  lapor("Seseorang menunjukkan " .. (jenis == "ktp" and "KTP" or (jenis == "sim" and "SIM" or "lisensi senjata")) .. " kepadamu")
  CreateThread(function() lihatKartu(jenis, data) end)
end

-- posisi tengah irisan i dari n pada cincin ber-radius r (y), bulat di layar 16:9
local function posisi(i, n, r)
  local a = (i - 1) * 2 * math.pi / n
  return 0.5 + (r / ASPECT) * math.sin(a), 0.5 - r * math.cos(a)
end

local function irisanDariStik(n, sx, sy)
  local deg = math.deg(math.atan(sx, -sy)) % 360
  local lebar = 360 / n
  return math.floor(((deg + lebar / 2) % 360) / lebar) + 1
end

local function gambarRoda(m, cincin, sel)
  -- jatah kotak: PS4 membuang DRAW_RECT setelah ~400 per frame. Tile yang disorot dapat ikon paling tajam, sisanya berbagi rata.
  local nTile = 0
  for _, rg in ipairs(m.ring) do nTile = nTile + #rg.item end
  local sisaKotak = RECTB.anggaran(12 + 3 * nTile)
  local jatahSorot = math.min(RECTB.NOMINAL_MENU.b, math.max(RECTB.NOMINAL_MENU.t, math.floor(sisaKotak * 0.4)))
  tierSorot = RECTB.terbesar(jatahSorot, RECTB.NOMINAL_MENU, "b")
  tierUmum = RECTB.rata(math.max(nTile - 1, 1), sisaKotak - RECTB.NOMINAL_MENU[tierSorot], RECTB.NOMINAL_MENU, "s")
  teks(m.judul, 0.5, 0.455, 0.36, 200, 220, 255)
  local it = m.ring[cincin].item[sel[cincin]]
  if it then teks(it.nama, 0.5, 0.49, 0.46, 255) end
  for ci, rg in ipairs(m.ring) do
    local n = #rg.item
    local tw = rg.lebar or (rg.tile / ASPECT)
    for i, item in ipairs(rg.item) do
      local x, y = posisi(i, n, rg.r)
      gambarTile(x, y, tw, rg.tile, item, ci == cincin and i == sel[ci])
    end
  end
  local petunjuk = "Stik kiri / D-pad: pilih     X: ok     O: kembali     R3: tutup"
  if emoteAktif then petunjuk = petunjuk .. "     Segitiga: hentikan animasi" end
  teks(petunjuk, 0.5, 0.945, 0.28, 255)
end

local function bukaRoda(awal)
  terbuka = true
  local tumpuk = { awal }
  local sel, cincin = {}, 1
  local function reset() sel, cincin = { 1, 1 }, 1 end
  reset()
  local mulai = GetGameTimer()
  local pilihan = nil          -- aksi yang dijalankan setelah roda ditutup
  suara()
  while terbuka do
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    Wait(0)
    local m = MENU[tumpuk[#tumpuk]]
    local nc = #m.ring
    -- stik kiri
    local sx, sy = N.GET_DISABLED_CONTROL_NORMAL(0, 30) or 0.0, N.GET_DISABLED_CONTROL_NORMAL(0, 31) or 0.0
    local mag = math.sqrt(sx * sx + sy * sy)
    if mag > 0.5 then
      if nc > 1 then cincin = mag >= 0.85 and 2 or 1 end
      sel[cincin] = irisanDariStik(#m.ring[cincin].item, sx, sy)
    end
    local n = #m.ring[cincin].item
    if tekan(174) then sel[cincin] = (sel[cincin] - 2) % n + 1 end
    if tekan(175) then sel[cincin] = sel[cincin] % n + 1 end
    if nc > 1 then
      if tekan(172) then cincin = 2 elseif tekan(173) then cincin = 1 end
    end
    if sel[cincin] > #m.ring[cincin].item then sel[cincin] = 1 end
    gambarRoda(m, cincin, sel)

    if GetGameTimer() - mulai > GRACE_MS then
      if tekan(TOMBOL_STOP) and emoteAktif then hentikanEmote(); suara() end
      if tekanR3() then terbuka = false
      elseif tekan(TOMBOL_BATAL) then
        suara()
        if #tumpuk > 1 then tumpuk[#tumpuk] = nil; reset() else terbuka = false end
      elseif tekan(TOMBOL_PILIH) then
        local it = m.ring[cincin].item[sel[cincin]]
        suara()
        if it.sub then
          tumpuk[#tumpuk + 1] = it.sub; reset()
        elseif it.kembali then
          if #tumpuk > 1 then tumpuk[#tumpuk] = nil; reset() else terbuka = false end
        elseif it.aksi then
          pilihan = it.aksi
          terbuka = false
        end
      end
    end
    if sekarat() or not aktif() or ya(N.IS_PAUSE_MENU_ACTIVE()) then terbuka = false; pilihan = nil end
  end
  terbuka = false
  if pilihan then pcall(pilihan) end      -- setelah roda tertutup supaya aksi lain (mis. inventory) boleh terbuka
end

---------------------------------------------------------------- pemicu: R3
local function bisaBuka()
  if sekarat() or kartuAktif then return false end
  if ya(N.IS_PAUSE_MENU_ACTIVE()) then return false end
  for _, m in ipairs({ { INVENTORY, "terbuka" }, { JISUNG_ADMIN, "terbuka" }, { OBROLAN, "sibuk" }, { BANK, "terbuka" },
                       { VEHICLESHOP, "terbuka" }, { GARASI, "terbuka" }, { JOB, "menuTerbuka" } }) do
    local t = m[1]
    if t and t[m[2]] and t[m[2]]() then return false end
  end
  if JOB and JOB.diborgol and JOB.diborgol() then return false end
  return true
end

CreateThread(function()
  while true do
    if aktif() then
      -- R3 bawaan game (lihat ke belakang) dimatikan supaya kamera tidak ikut berputar saat menu dibuka
      for _, c in ipairs(TOMBOL_R3) do N.DISABLE_CONTROL_ACTION(0, c, true) end
      if not terbuka and bisaBuka() and tekanR3() then
        local _, dalam = disini()
        bukaRoda(dalam and "kendaraan" or "utama")
      end
    else
      terbuka = false
      emoteAktif = nil
    end
    Wait(0)
  end
end)
