-- kematian.lua: sistem sekarat -> koma -> rumah sakit untuk mode Roleplay.
--   1. HP habis: pemain tidak benar-benar mati. Dia jatuh (ragdoll), lalu berbaring dengan animasi mati.
--      Layar blur, bar darah KOSONG (tidak setengah), dan tertulis "Menunggu medis datang" dengan hitung
--      mundur "koma dalam N detik". Sekarat = menunggu job medis; sistem job-nya menyusul (lihat KEMATIAN.tolong).
--   2. Hitungan habis: koma. Layar menghitam, pemain dipindah ke rumah sakit terdekat dengan HP penuh
--      (lapar dan haus juga diisi penuh), lalu layar terbuka dalam keadaan agak gelap dan perlahan terang.
-- Aktif hanya selama Roleplay. Server mati / di-kick: semua dibersihkan dan tidak ada yang tersisa.

local N = Native

local SEKARAT_DETIK = 60      -- lama menunggu medis sebelum koma
local BLUR_MS       = 1000    -- lama layar menjadi blur saat mulai sekarat
local RAGDOLL_MS    = 2500    -- lama jatuh sebelum berbaring
local AMBANG_HP     = 101     -- HP segini atau kurang dianggap mati (HP pemain: 100 = mati)
local HP_SEKARAT    = 101     -- HP ditahan di sini selama sekarat (satu angka di atas mati = bar kosong)
local GELAP_ALPHA   = 170     -- gelapnya layar saat bangun di rumah sakit (0 terang .. 255 hitam penuh)
local GELAP_MS      = 9000    -- lama layar gelap itu menghilang pelan-pelan
local DICT, ANIM    = "dead", "dead_a"

-- Pemain dibawa ke rumah sakit yang paling dekat dengan tempat dia koma. Ubah koordinat di sini.
local RUMAH_SAKIT = {
  { nama = "Central Los Santos Medical", x =  341.0,  y = -1397.3, z = 32.5,  h = 48.5 },
  { nama = "Pillbox Hill Medical",       x =  298.6,  y =  -584.5, z = 43.26, h = 70.0 },
  { nama = "Mount Zonah Medical",        x = -449.67, y =  -340.83, z = 34.5, h = 82.0 },
  { nama = "Sandy Shores Medical",       x = 1839.6,  y =  3672.9, z = 34.3,  h = 210.0 },
  { nama = "Paleto Bay Medical",         x = -247.8,  y =  6331.2, z = 32.4,  h = 220.0 },
}

KEMATIAN = { sekarat = false, sinyal = 0 }   -- sinyal: 0 belum dikirim, 1 terkirim, 2 diterima medis     -- dibaca roleplay.lua (posisi tidak disimpan) dan hud.lua (bar darah dikosongkan)
local ditolong = false
local infoSinyal, infoSampai = nil, 0     -- pesan singkat di bawah tulisan sekarat
local TOMBOL_SINYAL = 175                 -- D-pad kanan
local JEDA_SINYAL_MS = 10000              -- boleh kirim ulang setelah ini

-- dipanggil job.lua saat medis di server menerima sinyal kita
function KEMATIAN.sinyalDiterima()
  if KEMATIAN.sekarat then KEMATIAN.sinyal = 2 end
end

-- Dipanggil sistem job medis nanti kalau medis sudah sampai dan menolong pemain: dia bangun di tempat.
-- Belum ada yang memanggilnya. Mengembalikan true kalau pemain memang sedang sekarat.
-- penuh = true (dipakai menu admin: Heal / Revive): bangun dengan darah penuh, lapar dan haus penuh.
local tolongPenuh = false
function KEMATIAN.tolong(penuh)
  if not KEMATIAN.sekarat then return false end
  ditolong = true
  tolongPenuh = penuh and true or false
  return true
end

local function ya(v) return v == true or (type(v) == "number" and v ~= 0) end
local function me() return N.PLAYER_PED_ID() end
local function aktif() return ROLEPLAY ~= nil and ROLEPLAY.aktif() end

local sisaDetik = 0           -- untuk digambar
local gelapMulai = 0          -- 0 = tidak ada layar gelap

local function teks(str, x, y, scale, r, g, b)
  N.SET_TEXT_FONT(4)
  N.SET_TEXT_SCALE(scale, scale)
  N.SET_TEXT_COLOUR(r, g, b, 255)
  N.SET_TEXT_CENTRE(true)
  N.SET_TEXT_OUTLINE()
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(str)
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x, y)
end

local function terdekat(x, y)
  local best, bd
  for _, rs in ipairs(RUMAH_SAKIT) do
    local d = (rs.x - x) ^ 2 + (rs.y - y) ^ 2
    if not bd or d < bd then best, bd = rs, d end
  end
  return best
end

-- gambar: tulisan hitung mundur + layar makin gelap saat sekarat, dan layar gelap yang memudar setelah koma
CreateThread(function()
  while true do
    if aktif() then
      if KEMATIAN.sekarat then
        teks("KAMU SEKARAT", 0.5, 0.72, 0.9, 220, 30, 30)
        teks("Menunggu medis datang", 0.5, 0.795, 0.55, 235, 235, 235)
        local s = math.max(0, math.ceil(sisaDetik))
        teks(string.format("Koma dalam %d:%02d", s // 60, s % 60), 0.5, 0.845, 0.45, 200, 200, 200)
        if infoSinyal and GetGameTimer() < infoSampai then
          teks(infoSinyal, 0.5, 0.895, 0.42, 255, 200, 90)
        elseif KEMATIAN.sinyal == 2 then
          teks("Medis menerima sinyalmu", 0.5, 0.895, 0.42, 120, 230, 120)
        elseif KEMATIAN.sinyal == 1 then
          teks("Sinyal terkirim, menunggu medis...", 0.5, 0.895, 0.42, 235, 235, 235)
        else
          teks("[D-pad Kanan] Kirim sinyal ke medis", 0.5, 0.895, 0.42, 235, 235, 235)
        end
      end
      if gelapMulai > 0 then
        local t = (GetGameTimer() - gelapMulai) / GELAP_MS
        if t >= 1 then gelapMulai = 0
        else N.DRAW_RECT(0.5, 0.5, 1.0, 1.0, 0, 0, 0, math.floor(GELAP_ALPHA * (1.0 - t))) end
      end
    end
    Wait(0)
  end
end)

-- skrip respawn bawaan story mode dimatikan supaya tidak muncul "Wasted" dan pindah rumah sakit sendiri
CreateThread(function()
  while true do
    if aktif() then N.TERMINATE_ALL_SCRIPTS_WITH_THIS_NAME("respawn_controller") end
    Wait(200)
  end
end)

local function bersihkan(ped)
  if KEMATIAN.sekarat and JOB and JOB.kabar then JOB.kabar("pulih") end   -- medis tahu pasien sudah tidak sekarat
  N.TRIGGER_SCREENBLUR_FADE_OUT(500)
  N.SET_PLAYER_HEALTH_RECHARGE_MULTIPLIER(N.PLAYER_ID(), 1.0)
  N.SET_ENTITY_INVINCIBLE(ped, false)
  N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
  N.FREEZE_ENTITY_POSITION(ped, false)
  N.REMOVE_ANIM_DICT(DICT)
  KEMATIAN.sekarat = false
end

local function koma()
  N.TRIGGER_SCREENBLUR_FADE_OUT(1500)
  N.DO_SCREEN_FADE_OUT(1500)
  local t = GetGameTimer()
  while not ya(N.IS_SCREEN_FADED_OUT()) and GetGameTimer() - t < 3000 do Wait(0) end
  if not aktif() then bersihkan(me()); return end

  local ped = me()
  local x, y = N.GET_ENTITY_COORDS(ped, true)
  local rs = terdekat(x, y)
  N.CLEAR_PED_TASKS_IMMEDIATELY(ped)
  N.FREEZE_ENTITY_POSITION(ped, true)
  N.SET_ENTITY_COORDS_NO_OFFSET(ped, rs.x, rs.y, rs.z, false, false, false)
  N.SET_ENTITY_HEADING(ped, rs.h)
  t = GetGameTimer()
  repeat
    N.REQUEST_COLLISION_AT_COORD(rs.x, rs.y, rs.z)
    Wait(0)
  until (GetGameTimer() - t > 800 and ya(N.HAS_COLLISION_LOADED_AROUND_ENTITY(ped))) or GetGameTimer() - t > 6000

  N.SET_ENTITY_HEALTH(ped, N.GET_ENTITY_MAX_HEALTH(ped))
  N.CLEAR_PED_BLOOD_DAMAGE(ped)
  N.RESET_PED_VISIBLE_DAMAGE(ped)
  if STATUS and STATUS.isi then STATUS.isi() end         -- sadar di rumah sakit: lapar dan haus penuh
  bersihkan(ped)

  Wait(1200)                                             -- layar tetap hitam sebentar
  gelapMulai = GetGameTimer()
  N.DO_SCREEN_FADE_IN(1500)
  native.notify("kamu sadar di " .. rs.nama)
  log("kematian: koma, dipindah ke " .. rs.nama)
end

local function sekarat()
  local ped = me()
  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  if ya(N.IS_ENTITY_DEAD(ped)) then                      -- mati sekaligus (ledakan dsb): hidupkan di tempat
    N.NETWORK_RESURRECT_LOCAL_PLAYER(x, y, z, N.GET_ENTITY_HEADING(ped), true, false)
    Wait(0)
    ped = me()
  end
  KEMATIAN.sekarat = true
  KEMATIAN.sinyal = 0
  if JOB and JOB.kabar then JOB.kabar("kritis") end                        -- diam-diam: medis di dekatnya bisa menolong, tanpa alarm
  N.SET_ENTITY_INVINCIBLE(ped, true)
  N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
  N.SET_ENTITY_HEALTH(ped, HP_SEKARAT)
  N.SET_PLAYER_HEALTH_RECHARGE_MULTIPLIER(N.PLAYER_ID(), 0.0)   -- darah tidak mengisi sendiri
  N.TRIGGER_SCREENBLUR_FADE_IN(BLUR_MS)
  ditolong = false
  if ya(N.IS_PED_IN_ANY_VEHICLE(ped, false)) then
    N.TASK_LEAVE_VEHICLE(ped, N.GET_VEHICLE_PED_IS_IN(ped, false), 16)
    Wait(700)
  end
  log("kematian: sekarat")

  local mulai = GetGameTimer()
  local ragdollSampai = mulai + RAGDOLL_MS
  N.SET_PED_TO_RAGDOLL(ped, RAGDOLL_MS, RAGDOLL_MS, 0, false, false, false)
  local cekAnim = 0
  local sinyalAt = -JEDA_SINYAL_MS
  while aktif() do
    local now = GetGameTimer()
    sisaDetik = SEKARAT_DETIK - (now - mulai) / 1000.0
    if sisaDetik <= 0 or ditolong then break end
    ped = me()
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    N.ENABLE_CONTROL_ACTION(0, 1, true)                  -- kamera tetap bisa diputar
    N.ENABLE_CONTROL_ACTION(0, 2, true)
    if ya(N.IS_DISABLED_CONTROL_JUST_PRESSED(0, TOMBOL_SINYAL)) and now - sinyalAt > JEDA_SINYAL_MS then
      if ROLEPLAY.teman() or (ROLEPLAY.papan and #ROLEPLAY.papan() > 0) then      -- ada pemain lain online (walau jauh)
        local sx, sy, sz = N.GET_ENTITY_COORDS(ped, true)
        sinyalAt = now
        KEMATIAN.sinyal = 1
        if JOB and JOB.kabar then JOB.kabar("sekarat", sx, sy, sz) end         -- alarm + blip + waypoint di medis
        log("kematian: sinyal ke medis dikirim")
      else
        infoSinyal, infoSampai = "Belum ada pemain lain untuk dikirimi sinyal", now + 3000
      end
    end
    if now - cekAnim > 200 then
      local hp = N.GET_ENTITY_HEALTH(ped)
      if type(hp) == "number" and hp ~= HP_SEKARAT then N.SET_ENTITY_HEALTH(ped, HP_SEKARAT) end   -- bar tetap kosong
    end
    if now > ragdollSampai and now - cekAnim > 200 then
      cekAnim = now
      if not ya(N.IS_PED_RAGDOLL(ped)) and not ya(N.IS_ENTITY_PLAYING_ANIM(ped, DICT, ANIM, 3)) then
        N.REQUEST_ANIM_DICT(DICT)
        if ya(N.HAS_ANIM_DICT_LOADED(DICT)) then
          N.TASK_PLAY_ANIM(ped, DICT, ANIM, 8.0, -8.0, -1, 1, 0.0, false, false, false)
        end
      end
    end
    Wait(0)
  end
  if not aktif() then bersihkan(me()); return end        -- server mati / kick: tidak ada koma, bersihkan saja
  if ditolong then                                       -- medis sampai: bangun di tempat, tanpa koma
    ped = me()
    N.CLEAR_PED_TASKS_IMMEDIATELY(ped)
    bersihkan(ped)
    if tolongPenuh then
      N.SET_ENTITY_HEALTH(ped, N.GET_ENTITY_MAX_HEALTH(ped))
      if STATUS and STATUS.isi then STATUS.isi() end
    else
      N.SET_ENTITY_HEALTH(ped, 100 + math.floor((N.GET_ENTITY_MAX_HEALTH(ped) - 100) / 2))
    end
    log("kematian: ditolong " .. (tolongPenuh and "admin" or "medis"))
    tolongPenuh = false
    return
  end
  koma()
end

CreateThread(function()
  while true do
    if aktif() and not KEMATIAN.sekarat and ROLEPLAY.mulai() and GetGameTimer() - ROLEPLAY.mulai() > 3000
       and not ya(N.IS_SCREEN_FADED_OUT()) then
      local ped = me()
      local hp = N.GET_ENTITY_HEALTH(ped)
      if ya(N.IS_ENTITY_DEAD(ped)) or (type(hp) == "number" and hp <= AMBANG_HP) then sekarat() end
    end
    Wait(0)
  end
end)
