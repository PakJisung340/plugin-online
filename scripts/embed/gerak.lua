-- gerak.lua: port pincang.lua, tunjuk.lua, angkat.lua (FiveM) untuk PS4, aktif selama mode Roleplay.
--
--   Pincang      : otomatis. Darah <= 159 jalan pincang, pulih saat darah > 160 (mis. setelah diobati medis).
--   Angkat tangan: tahan L1 + tekan D-pad KIRI. Tekan lagi untuk menurunkan. Senjata tidak bisa dipakai saat tangan naik.
--   Menunjuk     : tahan L1 + tekan D-pad KANAN. Tekan lagi untuk berhenti. Arah jari mengikuti kamera.
--   Jongkok      : tekan L3 (klik stik kiri). Tekan lagi untuk berdiri. Menggantikan "mengendap" (stealth) bawaan GTA, yang
--                  dimatikan selama mode Roleplay. Berdiri sendiri saat naik kendaraan, jatuh, sekarat, angkat tangan / menunjuk.
--                  Sprint dan lompat tidak bisa selama jongkok. Ikut terlihat oleh pemain lain (dikirim di paket "G").
--
-- Tombol sengaja tidak bentrok dengan yang sudah dipakai: L1+X (menu admin), L1+D-pad atas (scoreboard),
-- L1+SEGITIGA (menu job), D-pad kanan tanpa L1 (aksi job, bank, dealer; saat sekarat = sinyal ke medis).
-- Sinkron: semua status di bawah dikirim ke relay (paket "G") dan diterapkan ke ped pemain lain di layar masing-masing:
--   pincang, angkat tangan, menunjuk, gerak mulut, jongkok, sekarat (animasi mati), diborgol, tersetrum (jatuh),
--   animasi dari menu (emote), pakaian yang dilepas lewat menu Pakaian, serta mesin / pintu / warna kendaraan yang kukemudikan.
--   Gerak mulut  : otomatis saat push-to-talk (klik trackpad kanan) ditahan; dikirim di paket "G" yang sama (field ke-7),
--                  jadi hanya pemain yang dekat (yang menerima "G") yang melihat mulut karakter bergerak.
-- Format paket "G": "<pincang><angkat><tunjuk> <pitch> <heading> <terhalang> <bicara> <jongkok><sekarat><borgol><setrum> <emote|-> <pakaianLepas> <mesin,pintu,warna1,warna2|->"
-- Relay.py HARUS versi terbaru (regex paket "G" diperluas); relay lama menolak paket ini sehingga semua animasi teman hilang.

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
local DICT_MATI     = "dead"
local ANIM_MATI     = "dead_a"
local DICT_BORGOL   = "mp_arresting"
local ANIM_BORGOL   = "idle"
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
-- bagian kendaraan di paket: "mesin,pintu,warna1,warna2,lampu,sirine,livery" (hanya kalau aku sopir), selain itu "-".
-- pintu = bitmask pintu 0..5 (4 = kap mesin, 5 = bagasi) yang terbuka. Warna dibaca ulang tiap 1 detik saja.
local ptrW1, ptrW2 = native.alloc(4), native.alloc(4)
local ptrL1, ptrL2 = native.alloc(4), native.alloc(4)
local vehWarna, vehWarnaAt, vehWarnaDi = "0,0", 0, nil

local function kendaraanSaya(now)
  local ped = me()
  if not ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then return "-" end
  local v = N.GET_VEHICLE_PED_IS_IN(ped, false)
  if not v or v == 0 or N.GET_PED_IN_VEHICLE_SEAT(v, -1) ~= ped then return "-" end
  local pintu = 0
  for i = 0, 5 do
    if (N.GET_VEHICLE_DOOR_ANGLE_RATIO(v, i) or 0.0) > 0.1 then pintu = pintu | (1 << i) end
  end
  if vehWarnaDi ~= v or now - vehWarnaAt >= 1000 then
    vehWarnaDi, vehWarnaAt = v, now
    native.poke(ptrW1, "i32", 0); native.poke(ptrW2, "i32", 0)
    N.GET_VEHICLE_COLOURS(v, ptrW1, ptrW2)
    local w1, w2 = native.peek(ptrW1, "i32"), native.peek(ptrW2, "i32")
    if w1 < 0 or w1 > 255 then w1 = 0 end
    if w2 < 0 or w2 > 255 then w2 = 0 end
    vehWarna = w1 .. "," .. w2
  end
  native.poke(ptrL1, "i32", 0); native.poke(ptrL2, "i32", 0)
  N.GET_VEHICLE_LIGHTS_STATE(v, ptrL1, ptrL2)
  local lampu = native.peek(ptrL2, "i32") ~= 0 and 2 or (native.peek(ptrL1, "i32") ~= 0 and 1 or 0)   -- 0 mati, 1 menyala, 2 lampu jauh
  local livery = math.max(0, math.min(98, (N.GET_VEHICLE_LIVERY(v) or -1) + 1))
  return string.format("%d,%d,%s,%d,%d,%d", ya(N.GET_IS_VEHICLE_ENGINE_RUNNING(v)) and 1 or 0, pintu, vehWarna,
    lampu, ya(N.IS_VEHICLE_SIREN_ON(v)) and 1 or 0, livery)
end

local function emoteSaya()
  local e = LUCKY_MENU and LUCKY_MENU.emote and LUCKY_MENU.emote() or nil
  if e and #e <= 12 and e:match("^[a-z0-9]+$") then return e end
  return "-"
end

local function bendera()
  local diborgol = JOB ~= nil and JOB.diborgol ~= nil and JOB.diborgol() and true or false
  local setrum = TASER ~= nil and TASER.tersetrum ~= nil and TASER.tersetrum() and true or false
  return string.format("%d%d%d%d", jongkok and 1 or 0, sekarat() and 1 or 0, diborgol and 1 or 0, setrum and 1 or 0)
end

-- kirim: tiap status berubah (maks 10x/detik saat menunjuk) dan sebagai denyut tiap 2,5 detik
local lastPayload, lastKirim = "", 0
CreateThread(function()
  while true do
    if aktif() and ROLEPLAY.kirimGerak then
      local now = GetGameTimer()
      local lepas = LUCKY_MENU and LUCKY_MENU.lepasMask and LUCKY_MENU.lepasMask() or 0
      local payload = string.format("%d%d%d %d %d %d %d %s %s %d %s", pincang and 1 or 0, angkat and 1 or 0, menunjuk and 1 or 0,
        menunjuk and sPitch or 50, menunjuk and sHead or 50, menunjuk and sBlok or 0, bicara and 1 or 0,
        bendera(), emoteSaya(), lepas, kendaraanSaya(now))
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

local function berhentiEmote(ped, nama)
  local def = LUCKY_MENU and LUCKY_MENU.def and LUCKY_MENU.def(nama)
  if not def then return end
  if def.scenario then N.CLEAR_PED_TASKS(ped) else N.STOP_ANIM_TASK(ped, def[1], def[2], 1.0) end
end

local function temanReset(ped, S)
  if ped and ya(N.DOES_ENTITY_EXIST(ped)) then
    if S.pincang or S.jongkok then N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.0) end
    if S.jongkok then N.RESET_PED_STRAFE_CLIPSET(ped) end
    if S.angkat then N.STOP_ANIM_TASK(ped, DICT_ANGKAT, ANIM_ANGKAT, 1.0) end
    if S.sekarat then N.STOP_ANIM_TASK(ped, DICT_MATI, ANIM_MATI, 1.0) end
    if S.borgol then N.STOP_ANIM_TASK(ped, DICT_BORGOL, ANIM_BORGOL, 1.0) end
    if S.emote then pcall(berhentiEmote, ped, S.emote) end
    if S.tunjuk then
      N.REQUEST_TASK_MOVE_NETWORK_STATE_TRANSITION(ped, "Stop")
      N.CLEAR_PED_SECONDARY_TASK(ped)
      N.SET_PED_CONFIG_FLAG(ped, 36, false)
    end
  end
  if S.bicara and ped and ya(N.DOES_ENTITY_EXIST(ped)) then mulutOff(ped) end
  S.pincang, S.angkat, S.tunjuk, S.bicara = false, false, false, false
  S.jongkok, S.sekarat, S.borgol, S.setrum, S.emote, S.lepas = false, false, false, false, nil, 0
end

local function proses(S, ped, raw, P)
    if ped ~= S.ped then                       -- ped baru / hilang: status lama tidak berlaku lagi
      S.ped, S.pincang, S.angkat, S.tunjuk, S.bicara = ped, false, false, false, false
      S.jongkok, S.sekarat, S.borgol, S.setrum, S.emote, S.lepas, S.lepasMenunggu, S.vehRef = false, false, false, false, nil, 0, false, nil
    end
    local p, a, t, pitch, head, blok, bc = 0, 0, 0, 50, 50, 0, 0
    local jg, sk, bg, sr, emo, lps, kend = 0, 0, 0, 0, nil, 0, nil
    if raw then
      -- format: "<PAT> <pitch> <heading> <terhalang> <bicara> <jsbt> <emote|-> <pakaianLepas> <kendaraan|->" (field setelah <terhalang> opsional)
      local tok = {}
      for w in raw:gmatch("%S+") do tok[#tok + 1] = w end
      local m1, m2, m3 = (tok[1] or ""):match("^([01])([01])([01])$")
      if m1 and tonumber(tok[2]) and tonumber(tok[3]) and (tok[4] or ""):match("^[01]$") then
        p, a, t = tonumber(m1), tonumber(m2), tonumber(m3)
        pitch, head, blok = tonumber(tok[2]), tonumber(tok[3]), tonumber(tok[4])
        bc = tonumber(tok[5] or "") or 0
        local fl = tok[6] or ""
        local f1, f2, f3, f4 = fl:match("^([01])([01])([01])([01])$")
        if f1 then
          jg, sk, bg, sr = tonumber(f1), tonumber(f2), tonumber(f3), tonumber(f4)
          emo = (tok[7] and tok[7] ~= "-" and tok[7]:match("^[a-z0-9]+$")) and tok[7] or nil
          lps = tonumber(tok[8] or "") or 0
          kend = tok[9]
        end
      end
    end
    if GetGameTimer() - (S.recv or 0) > MULUT_KADALUARSA_MS then bc = 0 end   -- pemain diam/hilang: mulut berhenti
    if ped then
      local now = GetGameTimer()
      local dimobil = ya(N.IS_PED_IN_ANY_VEHICLE(ped, false))
      if dimobil then a, t, jg, sk, bg, sr, emo = 0, 0, 0, 0, 0, 0, nil end
      if sk == 1 then bg, emo = 0, nil end          -- sekarat menang atas borgol / emote

      -- gerak mulut
      if bc == 1 then
        if not S.bicara or now - S.cekMulut >= MULUT_ULANG_MS then S.cekMulut = now; mulutOn(ped) end
        S.bicara = true
      elseif S.bicara then
        S.bicara = false
        mulutOff(ped)
      end

      -- jongkok (gaya jalan jongkok; kalau jongkok, gaya pincang ditahan dulu)
      if jg == 1 then
        if not S.jongkok or now - S.cekJongkok >= 1000 then
          if not S.jongkok then
            N.REQUEST_ANIM_SET(SET_JONGKOK)
            N.REQUEST_ANIM_SET(STRAFE_JONGKOK)
          end
          if ya(N.HAS_ANIM_SET_LOADED(SET_JONGKOK)) and ya(N.HAS_ANIM_SET_LOADED(STRAFE_JONGKOK)) then
            S.jongkok, S.cekJongkok = true, now
            N.SET_PED_MOVEMENT_CLIPSET(ped, SET_JONGKOK, 0.55)
            N.SET_PED_STRAFE_CLIPSET(ped, STRAFE_JONGKOK)
          end
        end
      elseif S.jongkok then
        S.jongkok = false
        N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.55)
        N.RESET_PED_STRAFE_CLIPSET(ped)
        if S.pincang then S.cekPincang = now; N.SET_PED_MOVEMENT_CLIPSET(ped, SET_PINCANG, 1.0) end   -- masih pincang: kembali ke gaya pincang
      end

      -- pincang
      if p == 1 and (not S.pincang or now - S.cekPincang >= 2000) then
        if not S.pincang then
          N.REQUEST_ANIM_SET(SET_PINCANG)
          if ya(N.HAS_ANIM_SET_LOADED(SET_PINCANG)) then S.pincang = true end
        end
        if S.pincang and not S.jongkok then S.cekPincang = now; N.SET_PED_MOVEMENT_CLIPSET(ped, SET_PINCANG, 1.0) end
      elseif p == 0 and S.pincang then
        S.pincang = false
        if not S.jongkok then N.RESET_PED_MOVEMENT_CLIPSET(ped, 0.0) end
      end

      -- sekarat: berbaring dengan animasi mati
      if sk == 1 then
        if not S.sekarat or now - S.cekMati >= 500 then
          S.cekMati = now
          if not ya(N.IS_ENTITY_PLAYING_ANIM(ped, DICT_MATI, ANIM_MATI, 3)) and muatAnim(DICT_MATI) then
            N.TASK_PLAY_ANIM(ped, DICT_MATI, ANIM_MATI, 8.0, -8.0, -1, 1, 0.0, false, false, false)
          end
          S.sekarat = true
        end
      elseif S.sekarat then
        S.sekarat = false
        N.STOP_ANIM_TASK(ped, DICT_MATI, ANIM_MATI, 1.0)
      end

      -- diborgol: tangan di belakang
      if bg == 1 then
        if not S.borgol or now - S.cekBorgol >= 500 then
          S.cekBorgol = now
          if not ya(N.IS_ENTITY_PLAYING_ANIM(ped, DICT_BORGOL, ANIM_BORGOL, 3)) and muatAnim(DICT_BORGOL) then
            N.TASK_PLAY_ANIM(ped, DICT_BORGOL, ANIM_BORGOL, 8.0, -8.0, -1, 49, 0.0, false, false, false)
          end
          S.borgol = true
        end
      elseif S.borgol then
        S.borgol = false
        N.STOP_ANIM_TASK(ped, DICT_BORGOL, ANIM_BORGOL, 1.0)
      end

      -- tersetrum: jatuh (ragdoll) selama pengirim tersetrum
      if sr == 1 then
        if now - S.cekSetrum >= 1000 then
          S.cekSetrum = now
          N.SET_PED_TO_RAGDOLL(ped, 3000, 3000, 0, false, false, false)
        end
        S.setrum = true
      elseif S.setrum then
        S.setrum = false
      end

      -- animasi dari menu (emote)
      if emo then
        local def = LUCKY_MENU and LUCKY_MENU.def and LUCKY_MENU.def(emo)
        if def then
          local ulang = (not def.scenario) and def[4] ~= nil and def[4] < 0     -- animasi berulang: cek tiap 0,5 detik kalau terhapus tugas lain
          if S.emote ~= emo then
            if S.emote then pcall(berhentiEmote, ped, S.emote) end
            S.emote, S.cekEmote = emo, now
            if def.scenario then
              N.CLEAR_PED_TASKS(ped)
              N.TASK_START_SCENARIO_IN_PLACE(ped, def.scenario, 0, true)
            elseif muatAnim(def[1]) then
              N.TASK_PLAY_ANIM(ped, def[1], def[2], 8.0, -8.0, def[4], def[3], 0.0, false, false, false)
            end
          elseif ulang and now - S.cekEmote >= 500 then
            S.cekEmote = now
            if not ya(N.IS_ENTITY_PLAYING_ANIM(ped, def[1], def[2], 3)) and muatAnim(def[1]) then
              N.TASK_PLAY_ANIM(ped, def[1], def[2], 8.0, -8.0, def[4], def[3], 0.0, false, false, false)
            end
          end
        end
      elseif S.emote then
        pcall(berhentiEmote, ped, S.emote)
        S.emote = nil
      end

      -- pakaian yang dilepas lewat menu Pakaian: kalau ada yang dipasang lagi, tampilan dipasang ulang dulu
      if lps ~= S.lepas then
        if (S.lepas & ~lps) ~= 0 and P then P.skinTerapan = nil end
        S.lepas, S.lepasMenunggu = lps, true
      end
      if P and S.skinRef ~= P.skinRaw then S.skinRef, S.lepasMenunggu = P.skinRaw, (S.lepas ~= 0) end   -- tampilan baru terpasang: lepaskan lagi
      if S.lepasMenunggu and P and P.skinRaw and P.skinTerapan == P.skinRaw then
        S.lepasMenunggu = false
        if S.lepas ~= 0 and LUCKY_MENU and LUCKY_MENU.terapkanLepas then pcall(LUCKY_MENU.terapkanLepas, ped, S.lepas) end
      end

      -- kendaraan yang dikemudikan pemain itu: mesin, pintu, warna
      if kend and P and P.veh and ya(N.DOES_ENTITY_EXIST(P.veh)) then
        local mesin, dm, c1, c2, lm, sr2, lv = kend:match("^([01]),(%d+),(%d+),(%d+),([012]),([01]),(%d+)$")
        if mesin then
          local veh = P.veh
          if S.vehRef ~= veh then S.vehRef, S.vehKey, S.cekVeh = veh, nil, 0 end
          if S.vehKey ~= kend or now - S.cekVeh >= 2000 then
            S.vehKey, S.cekVeh = kend, now
            dm = tonumber(dm)
            N.SET_VEHICLE_COLOURS(veh, tonumber(c1), tonumber(c2))
            N.SET_VEHICLE_LIVERY(veh, tonumber(lv) - 1)
            N.SET_VEHICLE_SIREN(veh, sr2 == "1")
            N.SET_VEHICLE_LIGHTS(veh, lm == "0" and 1 or 2)
            N.SET_VEHICLE_FULLBEAM(veh, lm == "2")
            N.SET_VEHICLE_ENGINE_ON(veh, mesin == "1", true, mesin ~= "1")
            for i = 0, 5 do
              local buka = ((dm >> i) & 1) == 1
              local sudah = (N.GET_VEHICLE_DOOR_ANGLE_RATIO(veh, i) or 0.0) > 0.1
              if buka and not sudah then N.SET_VEHICLE_DOOR_OPEN(veh, i, false, false)
              elseif sudah and not buka then N.SET_VEHICLE_DOOR_SHUT(veh, i, false) end
            end
          end
        end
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
          S = { ped = nil, pincang = false, angkat = false, tunjuk = false, bicara = false, cekPincang = 0, cekAnim = 0, cekMulut = 0,
                jongkok = false, sekarat = false, borgol = false, setrum = false, emote = nil, lepas = 0, lepasMenunggu = false,
                cekJongkok = 0, cekMati = 0, cekBorgol = 0, cekSetrum = 0, cekEmote = 0, cekVeh = 0 }
          st[id] = S
        end
        S.recv = P.lastRecv
        proses(S, ped, P.gerakRaw, P)
      end
    end
    for id, S in pairs(st) do                          -- pemain sudah hilang: bersihkan sisa animasinya
      if not (semua and semua[id]) then temanReset(S.ped, S); st[id] = nil end
    end
    Wait(0)
  end
end)
