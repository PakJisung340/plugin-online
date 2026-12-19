-- gerak.lua: port pincang.lua, tunjuk.lua, angkat.lua (FiveM) untuk PS4, aktif selama mode Roleplay.
--
--   Pincang      : otomatis. Darah <= 159 jalan pincang, pulih saat darah > 160 (mis. setelah diobati medis).
--   Angkat tangan: tahan L1 + tekan D-pad KIRI. Tekan lagi untuk menurunkan. Senjata tidak bisa dipakai saat tangan naik.
--   Menunjuk     : tahan L1 + tekan D-pad KANAN. Tekan lagi untuk berhenti. Arah jari mengikuti kamera.
--   Jongkok      : tekan L3 (klik stik kiri). Tekan lagi untuk berdiri. Menggantikan "mengendap" (stealth) bawaan GTA, yang
--                  dimatikan selama mode Roleplay. Berdiri sendiri saat naik kendaraan, jatuh, sekarat, angkat tangan / menunjuk.
--                  Sprint dan lompat tidak bisa selama jongkok. Hanya terlihat di layarmu sendiri (tidak dikirim ke teman,
--                  karena relay.py menolak paket "G" dengan field tambahan).
--
-- Tombol sengaja tidak bentrok dengan yang sudah dipakai: L1+X (menu admin), L1+D-pad atas (scoreboard),
-- L1+SEGITIGA (menu job), D-pad kanan tanpa L1 (aksi job, bank, dealer; saat sekarat = sinyal ke medis).
-- Sinkron: status ketiganya dikirim ke relay (paket "G") dan diterapkan ke ped teman di layar masing-masing.
--   Gerak mulut  : otomatis saat push-to-talk (klik trackpad kanan) ditahan; dikirim di paket "G" yang sama (field ke-7),
--                  jadi hanya pemain yang dekat (yang menerima "G") yang melihat mulut karakter bergerak.
-- Relay.py harus versi yang meneruskan paket "G"; relay lama tetap jalan, hanya animasi teman tidak terlihat.

local N = Native

---------------------------------------------------------------- pengaturan
local TOMBOL_MOD    = 205    -- L1 (ditahan)
local TOMBOL_ANGKAT = 174    -- D-pad kiri
local TOMBOL_TUNJUK = 175    -- D-pad kanan
local DARAH_PINCANG = 159    -- sama atau di bawah ini: pincang
local DARAH_PULIH   = 160    -- di atas ini: normal lagi
local TOMBOL_JONGKOK = 36    -- L3 (INPUT_DUCK): "mengendap" bawaan GTA dimatikan, dipakai untuk jongkok
local SET_JONGKOK    = "move_ped_crouched"
local STRAFE_JONGKOK = "move_ped_crouched_strafing"
local SET_PINCANG   = "move_m@injured"
local DICT_ANGKAT   = "missminuteman_1ig_2"
local ANIM_ANGKAT   = "handsup_enter"
local DICT_TUNJUK   = "anim@mp_point"
local DICT_MULUT    = "mp_facial"
local ANIM_MULUT    = "mic_chatter"
local DICT_MULUT_OFF = "facials@gen_male@variations@normal"
local ANIM_MULUT_OFF = "mood_normal_1"
local MULUT_ULANG_MS = 1000   -- anim mulut diulang tiap ini selama bicara (klip bisa berhenti sendiri)
local MULUT_KADALUARSA_MS = 2000   -- pemain lain: data posisi lebih tua dari ini = anggap sudah berhenti bicara

---------------------------------------------------------------- alat bantu
local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function me() return N.PLAYER_PED_ID() end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end
local function sekarat() return KEMATIAN ~= nil and KEMATIAN.sekarat end
local function tekan(c) return ya(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, c)) end
local function tahan(c) return ya(N.IS_DISABLED_CONTROL_PRESSED(0, c)) end
local function dikaki(ped) return ya(N.IS_PED_ON_FOOT(ped)) and not ya(N.IS_PED_RAGDOLL(ped)) and not sekarat() end

local function muatAnim(dict)
  N.REQUEST_ANIM_DICT(dict)
  local t = GetGameTimer()
  while not ya(N.HAS_ANIM_DICT_LOADED(dict)) and GetGameTimer() - t < 2000 do Wait(0) end
  return ya(N.HAS_ANIM_DICT_LOADED(dict))
end

---------------------------------------------------------------- gerak mulut
local function mulutOn(ped)
  N.REQUEST_ANIM_DICT(DICT_MULUT)
  if ya(N.HAS_ANIM_DICT_LOADED(DICT_MULUT)) then N.PLAY_FACIAL_ANIM(ped, ANIM_MULUT, DICT_MULUT) end
end

local function mulutOff(ped)
  N.REQUEST_ANIM_DICT(DICT_MULUT_OFF)
  if ya(N.HAS_ANIM_DICT_LOADED(DICT_MULUT_OFF)) then N.PLAY_FACIAL_ANIM(ped, ANIM_MULUT_OFF, DICT_MULUT_OFF) end
end

local bicara = false          -- true selama aku menahan push-to-talk (dikirim ke pemain lain)

CreateThread(function()       -- mulut karakterku sendiri
  local nyala, ulang = false, 0
  while true do
    local tekan = aktif() and native.ptt and native.ptt() and not sekarat() and true or false
    local now = GetGameTimer()
    if tekan then
      if not nyala or now - ulang >= MULUT_ULANG_MS then ulang = now; mulutOn(me()) end
      nyala = true
    elseif nyala then
      nyala = false
      mulutOff(me())
    end
    bicara = tekan
    Wait(100)
  end
end)

---------------------------------------------------------------- pincang (pincang.lua)
local pincang = false
local jongkok = false          -- diisi di bagian jongkok di bawah; saat jongkok gaya jalan jongkok yang dipakai

local function pincangOn()
  pincang = true
  N.REQUEST_ANIM_SET(SET_PINCANG)
  local t = GetGameTimer()
  while not ya(N.HAS_ANIM_SET_LOADED(SET_PINCANG)) and GetGameTimer() - t < 2000 do Wait(0) end
  if not jongkok then N.SET_PED_MOVEMENT_CLIPSET(me(), SET_PINCANG, 1.0) end
end

local function pincangOff()
  pincang = false
  if jongkok then return end                  -- gaya jalan jongkok tetap; saat berdiri tidak ada yang perlu dipulihkan
  local ped = me()
  N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.0)
  N.RESET_PED_WEAPON_MOVEMENT_CLIPSET(ped)
  N.RESET_PED_STRAFE_CLIPSET(ped)
end

---------------------------------------------------------------- jongkok (L3)
local function jongkokOn()
  N.REQUEST_ANIM_SET(SET_JONGKOK)
  N.REQUEST_ANIM_SET(STRAFE_JONGKOK)
  local t = GetGameTimer()
  while not (ya(N.HAS_ANIM_SET_LOADED(SET_JONGKOK)) and ya(N.HAS_ANIM_SET_LOADED(STRAFE_JONGKOK))) and GetGameTimer() - t < 2000 do Wait(0) end
  if not ya(N.HAS_ANIM_SET_LOADED(SET_JONGKOK)) then native.notify("jongkok gagal\nanimasi tidak termuat"); return end
  jongkok = true
  local ped = me()
  N.SET_PED_MOVEMENT_CLIPSET(ped, SET_JONGKOK, 0.55)
  N.SET_PED_STRAFE_CLIPSET(ped, STRAFE_JONGKOK)
end

local function jongkokOff()
  if not jongkok then return end
  jongkok = false
  local ped = me()
  N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.55)
  N.RESET_PED_STRAFE_CLIPSET(ped)
  if pincang then N.SET_PED_MOVEMENT_CLIPSET(ped, SET_PINCANG, 1.0) end   -- masih pincang: kembali ke gaya pincang
end

-- menu / UI lain yang sedang terbuka: L3 tidak boleh ikut menggeser jongkok
local function adaMenuTerbuka()
  for _, m in ipairs({ { INVENTORY, "terbuka" }, { JISUNG_ADMIN, "terbuka" }, { OBROLAN, "sibuk" }, { BANK, "terbuka" },
                       { VEHICLESHOP, "terbuka" }, { GARASI, "terbuka" }, { JOB, "menuTerbuka" }, { LUCKY_MENU, "terbuka" } }) do
    local t = m[1]
    if t and t[m[2]] and t[m[2]]() then return true end
  end
  return ya(N.IS_PAUSE_MENU_ACTIVE())
end

---------------------------------------------------------------- angkat tangan (angkat.lua)
local angkat = false

local function angkatOn()
  local ped = me()
  if not muatAnim(DICT_ANGKAT) then return end
  N.TASK_PLAY_ANIM(ped, DICT_ANGKAT, ANIM_ANGKAT, 8.0, 8.0, -1, 50, 0.0, false, false, false)
  angkat = true
end

local function angkatOff()
  angkat = false
  N.STOP_ANIM_TASK(me(), DICT_ANGKAT, ANIM_ANGKAT, 1.0)
end

---------------------------------------------------------------- menunjuk (tunjuk.lua)
local menunjuk = false
local sPitch, sHead, sBlok = 50, 50, 0          -- arah jari terakhir (0..100) untuk dikirim ke teman
local ptrHit, ptrAkhir, ptrNormal, ptrEntitas = native.alloc(4), native.alloc(32), native.alloc(32), native.alloc(4)

local tunjukMulai = 0

local function tunjukOn()
  local ped = me()
  if not muatAnim(DICT_TUNJUK) then native.notify("tunjuk gagal\nanimasi tidak termuat"); return end
  N.SET_PED_CURRENT_WEAPON_VISIBLE(ped, false, true, true, true)
  N.SET_PED_CONFIG_FLAG(ped, 36, true)
  N.TASK_MOVE_NETWORK_BY_NAME(ped, "task_mp_pointing", 0.5, false, DICT_TUNJUK, 24)
  -- jaringan gerak baru aktif beberapa frame setelah dimulai: tunggu dulu, jangan langsung dianggap gagal
  local t = GetGameTimer()
  while not ya(N.IS_TASK_MOVE_NETWORK_ACTIVE(ped)) and GetGameTimer() - t < 1500 do Wait(10) end
  local aktifNet = ya(N.IS_TASK_MOVE_NETWORK_ACTIVE(ped))
  N.REMOVE_ANIM_DICT(DICT_TUNJUK)
  if not aktifNet then
    N.SET_PED_CONFIG_FLAG(ped, 36, false)
    N.SET_PED_CURRENT_WEAPON_VISIBLE(ped, true, true, true, true)
    native.notify("tunjuk gagal\njaringan gerak tidak aktif")
    return
  end
  tunjukMulai = GetGameTimer()
  menunjuk = true
end

local function tunjukOff()
  local ped = me()
  menunjuk = false
  N.REQUEST_TASK_MOVE_NETWORK_STATE_TRANSITION(ped, "Stop")
  if not ya(N.IS_PED_INJURED(ped)) then N.CLEAR_PED_SECONDARY_TASK(ped) end
  if not ya(N.IS_PED_IN_ANY_VEHICLE(ped, true)) then N.SET_PED_CURRENT_WEAPON_VISIBLE(ped, true, true, true, true) end
  N.SET_PED_CONFIG_FLAG(ped, 36, false)
  N.CLEAR_PED_SECONDARY_TASK(ped)
end

-- apakah ada benda di depan tangan (jari ditekuk kalau terhalang); galat native dianggap tidak terhalang
local function terhalang(ped, x, y, z)
  local ok, hasil = pcall(function()
    native.poke(ptrHit, "i32", 0)
    local ray = N.START_SHAPE_TEST_CAPSULE(x, y, z - 0.2, x, y, z + 0.2, 0.4, 95, ped, 7)
    N.GET_SHAPE_TEST_RESULT(ray, ptrHit, ptrAkhir, ptrNormal, ptrEntitas)
    return native.peek(ptrHit, "i32") ~= 0
  end)
  return ok and hasil or false
end

local function perbaruiTunjuk(ped)
  local pitch = N.GET_GAMEPLAY_CAM_RELATIVE_PITCH()
  if pitch < -70.0 then pitch = -70.0 elseif pitch > 42.0 then pitch = 42.0 end
  pitch = (pitch + 70.0) / 112.0

  local head = N.GET_GAMEPLAY_CAM_RELATIVE_HEADING()
  local c, s = math.cos(math.rad(head)), math.sin(math.rad(head))
  if head < -180.0 then head = -180.0 elseif head > 180.0 then head = 180.0 end
  head = (head + 180.0) / 360.0

  local x, y, z = N.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(ped, (c * -0.2) - (s * (0.4 * head + 0.3)),
                                                           (s * -0.2) + (c * (0.4 * head + 0.3)), 0.6)
  local blokir = terhalang(ped, x, y, z)
  sPitch, sHead, sBlok = math.floor(pitch * 100 + 0.5), math.floor(head * 100 + 0.5), blokir and 1 or 0
  N.SET_TASK_MOVE_NETWORK_SIGNAL_FLOAT(ped, "Pitch", pitch)
  N.SET_TASK_MOVE_NETWORK_SIGNAL_FLOAT(ped, "Heading", head * -1.0 + 1.0)
  N.SET_TASK_MOVE_NETWORK_SIGNAL_BOOL(ped, "isBlocked", blokir)
  N.SET_TASK_MOVE_NETWORK_SIGNAL_BOOL(ped, "isFirstPerson", N.GET_CAM_VIEW_MODE_FOR_CONTEXT(N.GET_CAM_ACTIVE_VIEW_MODE_CONTEXT()) == 4)
end

---------------------------------------------------------------- loop
local function bersihkan()
  if jongkok then jongkokOff() end
  if pincang then pincangOff() end
  if angkat then angkatOff() end
  if menunjuk then tunjukOff() end
end

CreateThread(function()                       -- pincang: cukup dicek 4x per detik
  local ulang = 0
  while true do
    if aktif() then
      local hp = N.GET_ENTITY_HEALTH(me())
      if hp <= DARAH_PINCANG and not pincang then pincangOn()
      elseif pincang and hp > DARAH_PULIH then pincangOff()
      elseif pincang then
        ulang = ulang + 1
        if ulang >= 8 then ulang = 0; if not jongkok then N.SET_PED_MOVEMENT_CLIPSET(me(), SET_PINCANG, 1.0) end end   -- game kadang mereset gaya jalan
      end
    elseif pincang then
      pincangOff()
    end
    Wait(250)
  end
end)

CreateThread(function()                       -- angkat tangan, menunjuk, jongkok: tiap frame
  local cekAnim, cekJongkok = 0, 0
  while true do
    if aktif() then
      local ped = me()

      -- jongkok: L3 (tanpa L1). Mengendap bawaan GTA dimatikan: input L3 dibuang dan mode stealth dipaksa mati.
      N.DISABLE_CONTROL_ACTION(0, TOMBOL_JONGKOK, true)
      if ya(N.GET_PED_STEALTH_MOVEMENT(ped)) then N.SET_PED_STEALTH_MOVEMENT(ped, false, "DEFAULT_ACTION") end
      if tekan(TOMBOL_JONGKOK) and not tahan(TOMBOL_MOD) and not adaMenuTerbuka() then
        if jongkok then jongkokOff()
        elseif dikaki(ped) and not angkat and not menunjuk then jongkokOn() end
      end
      if jongkok then
        local now = GetGameTimer()
        if not dikaki(ped) or angkat or menunjuk then jongkokOff()
        else
          N.DISABLE_CONTROL_ACTION(0, 21, true)                 -- sprint
          N.DISABLE_CONTROL_ACTION(0, 22, true)                 -- lompat
          if now - cekJongkok >= 1000 then                      -- game kadang mereset gaya jalan (ganti senjata dll.)
            cekJongkok = now
            N.SET_PED_MOVEMENT_CLIPSET(ped, SET_JONGKOK, 0.55)
            N.SET_PED_STRAFE_CLIPSET(ped, STRAFE_JONGKOK)
          end
        end
      end

      if tahan(TOMBOL_MOD) then
        if tekan(TOMBOL_ANGKAT) then
          if angkat then angkatOff()
          elseif dikaki(ped) then
            if menunjuk then tunjukOff() end
            angkatOn()
          end
        elseif tekan(TOMBOL_TUNJUK) then
          if menunjuk then tunjukOff()
          elseif dikaki(ped) then
            if angkat then angkatOff() end
            tunjukOn()
          end
        end
      end

      if angkat then
        for _, c in ipairs({ 24, 25, 140, 141, 142, 257 }) do N.DISABLE_CONTROL_ACTION(0, c, true) end   -- tembak, bidik, pukul
        local now = GetGameTimer()
        if not dikaki(ped) then angkatOff()
        elseif now - cekAnim >= 500 then
          cekAnim = now
          if not ya(N.IS_ENTITY_PLAYING_ANIM(ped, DICT_ANGKAT, ANIM_ANGKAT, 3)) then angkat = false end   -- dibatalkan job/animasi lain
        end
      end

      if menunjuk then
        if not dikaki(ped) or (GetGameTimer() - tunjukMulai > 500 and not ya(N.IS_TASK_MOVE_NETWORK_ACTIVE(ped))) then tunjukOff()
        else perbaruiTunjuk(ped) end
      end
    elseif angkat or menunjuk or jongkok then
      bersihkan()
    end
    Wait(0)
  end
end)

---------------------------------------------------------------- sinkron dengan teman
-- kirim: tiap status berubah (maks 10x/detik saat menunjuk) dan sebagai denyut tiap 2,5 detik
local lastPayload, lastKirim = "", 0
CreateThread(function()
  while true do
    if aktif() and ROLEPLAY.kirimGerak then
      local now = GetGameTimer()
      local payload = string.format("%d%d%d %d %d %d %d", pincang and 1 or 0, angkat and 1 or 0, menunjuk and 1 or 0,
        menunjuk and sPitch or 50, menunjuk and sHead or 50, menunjuk and sBlok or 0, bicara and 1 or 0)
      if (payload ~= lastPayload and now - lastKirim >= 100) or now - lastKirim >= 2500 then
        lastPayload, lastKirim = payload, now
        ROLEPLAY.kirimGerak(payload)
      end
    end
    Wait(50)
  end
end)

-- terima: terapkan ke ped SEMUA pemain lain (status per pemain di st[id]). Dicek ulang bila ped dibuat ulang,
-- atau animasinya terhapus tugas lain.
local st = {}

local function temanReset(ped, S)
  if ped and ya(N.DOES_ENTITY_EXIST(ped)) then
    if S.pincang then N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.0) end
    if S.angkat then N.STOP_ANIM_TASK(ped, DICT_ANGKAT, ANIM_ANGKAT, 1.0) end
    if S.tunjuk then
      N.REQUEST_TASK_MOVE_NETWORK_STATE_TRANSITION(ped, "Stop")
      N.CLEAR_PED_SECONDARY_TASK(ped)
      N.SET_PED_CONFIG_FLAG(ped, 36, false)
    end
  end
  if S.bicara and ped and ya(N.DOES_ENTITY_EXIST(ped)) then mulutOff(ped) end
  S.pincang, S.angkat, S.tunjuk, S.bicara = false, false, false, false
end

local function proses(S, ped, raw)
    if ped ~= S.ped then                       -- ped baru / hilang: status lama tidak berlaku lagi
      S.ped, S.pincang, S.angkat, S.tunjuk, S.bicara = ped, false, false, false, false
    end
    local p, a, t, pitch, head, blok, bc = 0, 0, 0, 50, 50, 0, 0
    if raw then
      local m1, m2, m3, m4, m5, m6, m7 = raw:match("^([01])([01])([01]) (%d+) (%d+) ([01]) ?([01]?)$")
      if m1 then p, a, t, pitch, head, blok, bc = tonumber(m1), tonumber(m2), tonumber(m3), tonumber(m4), tonumber(m5), tonumber(m6), tonumber(m7) or 0 end
    end
    if GetGameTimer() - (S.recv or 0) > MULUT_KADALUARSA_MS then bc = 0 end   -- pemain diam/hilang: mulut berhenti
    if ped then
      local now = GetGameTimer()
      local dimobil = ya(N.IS_PED_IN_ANY_VEHICLE(ped, false))
      if dimobil then a, t = 0, 0 end

      -- gerak mulut
      if bc == 1 then
        if not S.bicara or now - S.cekMulut >= MULUT_ULANG_MS then S.cekMulut = now; mulutOn(ped) end
        S.bicara = true
      elseif S.bicara then
        S.bicara = false
        mulutOff(ped)
      end

      -- pincang
      if p == 1 and (not S.pincang or now - S.cekPincang >= 2000) then
        if not S.pincang then
          N.REQUEST_ANIM_SET(SET_PINCANG)
          if ya(N.HAS_ANIM_SET_LOADED(SET_PINCANG)) then S.pincang = true end
        end
        if S.pincang then S.cekPincang = now; N.SET_PED_MOVEMENT_CLIPSET(ped, SET_PINCANG, 1.0) end
      elseif p == 0 and S.pincang then
        S.pincang = false
        N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.0)
      end

      -- angkat tangan
      if a == 1 then
        if not S.angkat or now - S.cekAnim >= 500 then
          S.cekAnim = now
          if not ya(N.IS_ENTITY_PLAYING_ANIM(ped, DICT_ANGKAT, ANIM_ANGKAT, 3)) and muatAnim(DICT_ANGKAT) then
            N.TASK_PLAY_ANIM(ped, DICT_ANGKAT, ANIM_ANGKAT, 8.0, 8.0, -1, 50, 0.0, false, false, false)
          end
          S.angkat = true
        end
      elseif S.angkat then
        S.angkat = false
        N.STOP_ANIM_TASK(ped, DICT_ANGKAT, ANIM_ANGKAT, 1.0)
      end

      -- menunjuk
      if t == 1 then
        if not S.tunjuk or not ya(N.IS_TASK_MOVE_NETWORK_ACTIVE(ped)) then
          if muatAnim(DICT_TUNJUK) then
            N.SET_PED_CURRENT_WEAPON_VISIBLE(ped, false, true, true, true)
            N.SET_PED_CONFIG_FLAG(ped, 36, true)
            N.TASK_MOVE_NETWORK_BY_NAME(ped, "task_mp_pointing", 0.5, false, DICT_TUNJUK, 24)
            N.REMOVE_ANIM_DICT(DICT_TUNJUK)
            S.tunjuk = true
          end
        end
        if S.tunjuk and ya(N.IS_TASK_MOVE_NETWORK_ACTIVE(ped)) then
          N.SET_TASK_MOVE_NETWORK_SIGNAL_FLOAT(ped, "Pitch", pitch / 100.0)
          N.SET_TASK_MOVE_NETWORK_SIGNAL_FLOAT(ped, "Heading", (head / 100.0) * -1.0 + 1.0)
          N.SET_TASK_MOVE_NETWORK_SIGNAL_BOOL(ped, "isBlocked", blok == 1)
          N.SET_TASK_MOVE_NETWORK_SIGNAL_BOOL(ped, "isFirstPerson", false)
        end
      elseif S.tunjuk then
        S.tunjuk = false
        N.REQUEST_TASK_MOVE_NETWORK_STATE_TRANSITION(ped, "Stop")
        N.CLEAR_PED_SECONDARY_TASK(ped)
        N.SET_PED_CONFIG_FLAG(ped, 36, false)
        N.SET_PED_CURRENT_WEAPON_VISIBLE(ped, true, true, true, true)
      end
    end
end

CreateThread(function()
  while true do
    local semua = aktif() and ROLEPLAY.semua and ROLEPLAY.semua() or nil
    if semua then
      for id, P in pairs(semua) do
        local ped = P.ped and ya(N.DOES_ENTITY_EXIST(P.ped)) and P.ped or nil
        local S = st[id]
        if not S then
          S = { ped = nil, pincang = false, angkat = false, tunjuk = false, bicara = false, cekPincang = 0, cekAnim = 0, cekMulut = 0 }
          st[id] = S
        end
        S.recv = P.lastRecv
        proses(S, ped, P.gerakRaw)
      end
    end
    for id, S in pairs(st) do                          -- pemain sudah hilang: bersihkan sisa animasinya
      if not (semua and semua[id]) then temanReset(S.ped, S); st[id] = nil end
    end
    Wait(0)
  end
end)
