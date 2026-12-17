-- mabar.lua: sesi 2 pemain lewat relay.py, plus jalanan kosong dari NPC.
-- Ganti SERVER_IP kalau IP PC berubah. Kedua PS4 memakai IP PC yang sama.

local SERVER_IP = "192.168.1.8"
local PORT      = 47777
local SEND_MS   = 50      -- kirim 20x per detik
local LOST_MS   = 5000    -- teman dianggap keluar setelah diam selama ini
local KOSONGKAN = true    -- false = lalu lintas normal

local MAGIC = "MABAR1"
local FMT   = "<c7 i4 ffff fff i4 fff"   -- tag, model, x y z h, vx vy vz, model_mobil, rx ry rz
local SIZE  = string.packsize(FMT)

local N = Native
local idbuf = native.alloc(4)

local remote                                  -- data terakhir dari teman
local ped, veh, pedModel, vehModel            -- entity milik teman di game ini
local lastRecv, lastTask = 0, 0
local friendBlip

local function exists(e) return e ~= nil and e ~= 0 and N.DOES_ENTITY_EXIST(e) end

local function delete(fn, e)
  if not exists(e) then return end
  N.SET_ENTITY_AS_MISSION_ENTITY(e, true, true)
  native.poke(idbuf, "i32", e)
  fn(idbuf)
end

local function dropPed() delete(N.DELETE_PED, ped);     ped, pedModel = nil, nil end
local function dropVeh() delete(N.DELETE_VEHICLE, veh); veh, vehModel = nil, nil end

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

---------------------------------------------------------------- jalanan kosong
local function emptyFrame()
  N.SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_RANDOM_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_PARKED_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_PED_DENSITY_MULTIPLIER_THIS_FRAME(0.0)
  N.SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME(0.0, 0.0)
end

local function emptyOnce()
  local x, y, z = N.GET_ENTITY_COORDS(N.PLAYER_PED_ID(), true)
  N.SET_GARBAGE_TRUCKS(false)
  N.SET_RANDOM_BOATS(false)
  N.SET_RANDOM_TRAINS(false)
  N.SET_CREATE_RANDOM_COPS(false)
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
    end
  end
  local x, y, z    = N.GET_ENTITY_COORDS(ent, true)
  local vx, vy, vz = N.GET_ENTITY_VELOCITY(ent)
  native.udp_send(string.pack(FMT, MAGIC .. "S", N.GET_ENTITY_MODEL(me),
    x, y, z, N.GET_ENTITY_HEADING(ent), vx, vy, vz, vm, rx, ry, rz))
end

---------------------------------------------------------------- terima
local function receive(now)
  for _ = 1, 32 do
    local d = native.udp_recv()
    if not d then return end
    if #d == SIZE and d:sub(1, 7) == MAGIC .. "S" then
      local _, m, x, y, z, h, vx, vy, vz, vm, rx, ry, rz = string.unpack(FMT, d)
      if not remote then native.notify("mabar: teman masuk sesi"); log("mabar: teman masuk") end
      remote = { model=m, x=x, y=y, z=z, h=h, vx=vx, vy=vy, vz=vz, veh=vm, rx=rx, ry=ry, rz=rz, at=now }
      lastRecv = now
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
local function updateRemote(now)
  local r = remote
  if not r then return end
  if now - lastRecv > LOST_MS then
    remote = nil; dropPed(); dropVeh()
    native.notify("mabar: teman keluar")
    return
  end

  -- perkirakan posisi sekarang dari kecepatan (maks 0,25 detik ke depan)
  local age = math.min(now - r.at, 250) / 1000.0
  local tx, ty, tz = r.x + r.vx*age, r.y + r.vy*age, r.z + r.vz*age

  if ped and (not exists(ped) or pedModel ~= r.model) then dropPed() end
  if not ped then
    if not loaded(r.model) then return end
    local p = N.CREATE_PED(26, r.model, tx, ty, tz, r.h, false, false)
    if not p or p == 0 then return end
    ped, pedModel = p, r.model
    protect(ped)
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)
    dressFreemode(ped, r.model)
    friendBlip = N.ADD_BLIP_FOR_ENTITY(ped)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(r.model)
  end

  if veh and (not exists(veh) or vehModel ~= r.veh) then dropVeh() end

  if r.veh ~= 0 then
    if not veh then
      if not loaded(r.veh) then return end
      local v = N.CREATE_VEHICLE(r.veh, tx, ty, tz, r.h, false, false, false)
      if not v or v == 0 then return end
      veh, vehModel = v, r.veh
      protect(veh)
      N.SET_MODEL_AS_NO_LONGER_NEEDED(r.veh)
    end
    if not N.IS_PED_IN_ANY_VEHICLE(ped, false) then N.SET_PED_INTO_VEHICLE(ped, veh, -1) end
    local x, y, z = N.GET_ENTITY_COORDS(veh, true)
    local k = dist(x, y, z, tx, ty, tz) > 8.0 and 1.0 or 0.25
    N.SET_ENTITY_COORDS_NO_OFFSET(veh, x+(tx-x)*k, y+(ty-y)*k, z+(tz-z)*k, false, false, false)
    N.SET_ENTITY_ROTATION(veh, r.rx, r.ry, r.rz, 2, true)
    N.SET_ENTITY_VELOCITY(veh, r.vx, r.vy, r.vz)
    return
  end

  local x, y, z = N.GET_ENTITY_COORDS(ped, true)
  local err = dist(x, y, z, tx, ty, tz)
  local speed = math.sqrt(r.vx^2 + r.vy^2)
  if err > 4.0 or N.IS_PED_IN_ANY_VEHICLE(ped, false) then
    N.CLEAR_PED_TASKS(ped)
    N.SET_ENTITY_COORDS_NO_OFFSET(ped, tx, ty, tz, false, false, false)
  elseif speed > 0.3 then
    if now - lastTask > 250 then          -- jalan/lari dengan animasi
      lastTask = now
      local gait = speed < 2.2 and 1.0 or (speed < 4.5 and 2.0 or 3.0)
      N.TASK_GO_STRAIGHT_TO_COORD(ped, r.x + r.vx*0.6, r.y + r.vy*0.6, r.z, gait, 1000, r.h, 0.1)
    end
  else
    if err > 0.4 then N.SET_ENTITY_COORDS_NO_OFFSET(ped, tx, ty, tz, false, false, false) end
    if now - lastTask > 250 then N.SET_ENTITY_HEADING(ped, r.h) end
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
    if loading and not seenLoading then seenLoading = true; log("mabar: menu digambar saat loading screen") end
    N.DISABLE_ALL_CONTROL_ACTIONS(0)
    N.HIDE_HUD_AND_RADAR_THIS_FRAME()
    if not loading then
      if not readyAt then
        readyAt = GetGameTimer()
        log("mabar: loading selesai, menunggu pilihan")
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
  log("mabar: dipilih " .. (sel == 1 and "Roleplay" or "Story Mode"))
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

local function spawnRoleplay(model)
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
    log("mabar: model karakter gagal dimuat")
  end

  local me = N.PLAYER_PED_ID()
  N.FREEZE_ENTITY_POSITION(me, true)
  N.SET_ENTITY_COORDS_NO_OFFSET(me, BANDARA.x, BANDARA.y, BANDARA.z, false, false, false)
  N.SET_ENTITY_HEADING(me, BANDARA.h)
  t = GetGameTimer()
  repeat
    N.REQUEST_COLLISION_AT_COORD(BANDARA.x, BANDARA.y, BANDARA.z)
    Wait(0)
  until (GetGameTimer() - t > 1000 and N.HAS_COLLISION_LOADED_AROUND_ENTITY(me))
        or GetGameTimer() - t > 8000
  N.FREEZE_ENTITY_POSITION(me, false)
  N.DO_SCREEN_FADE_IN(800)
  log("mabar: spawn di bandara")
end

---------------------------------------------------------------- bersihkan isi story mode
-- ikon toko yang tetap tampil: minimarket, pakaian, pangkas rambut, tato, senjata, bengkel, topeng
local TOKO = { [52]=true, [71]=true, [72]=true, [73]=true, [75]=true, [110]=true, [362]=true }
local BIARKAN = { [4]=true, [6]=true, [8]=true }      -- utara, pemain, waypoint
local SCRIPT_STORY = { "mission_triggerer_a", "mission_triggerer_b", "mission_triggerer_c",
  "mission_triggerer_d", "savegame_bed", "autosave_controller" }
local function hideBlips()
  for sprite = 1, 850 do
    if not TOKO[sprite] and not BIARKAN[sprite] then
      local b = N.GET_FIRST_BLIP_INFO_ID(sprite)
      local n = 0
      while b and b ~= 0 and N.DOES_BLIP_EXIST(b) and n < 200 do
        if b ~= friendBlip then N.SET_BLIP_DISPLAY(b, 0) end
        b, n = N.GET_NEXT_BLIP_INFO_ID(sprite), n + 1
      end
    end
  end
end

local function disableStory()
  CreateThread(function()                  -- misi, tidur/save di rumah, autosave
    while true do
      for _, name in ipairs(SCRIPT_STORY) do N.TERMINATE_ALL_SCRIPTS_WITH_THIS_NAME(name) end
      N.SET_RANDOM_EVENT_FLAG(false)
      hideBlips()
      Wait(2000)
    end
  end)
  CreateThread(function()                  -- ganti karakter dan HP (quick save) dimatikan
    while true do
      N.DISABLE_CONTROL_ACTION(0, 19, true)
      N.DISABLE_CONTROL_ACTION(0, 27, true)
      Wait(0)
    end
  end)
end

---------------------------------------------------------------- utama
CreateThread(function()
  log("mabar: script jalan")
  if not chooseMode() then return end      -- Story Mode: mabar tidak aktif
  spawnRoleplay(chooseGender())
  disableStory()
  local ok, err = native.udp_open(SERVER_IP, PORT)
  if not ok then native.notify("mabar: socket gagal\n" .. tostring(err)); return end
  native.notify("mabar: menunggu teman")

  if KOSONGKAN then
    CreateThread(function() emptyOnce(); while true do emptyFrame(); Wait(0) end end)
  end

  local lastSend = 0
  while true do
    local now = GetGameTimer()
    receive(now)
    if now - lastSend >= SEND_MS then lastSend = now; sendState() end
    updateRemote(now)
    Wait(0)
  end
end)
