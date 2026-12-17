-- mabar_tes.lua: tes koneksi UDP ke relay di PC. Belum menyinkronkan apa pun di dalam game.
-- Ganti SERVER_IP kalau IP PC berubah. Hasilnya ada di scripthook.log dan notifikasi layar.
-- (notifikasi dibatasi 8 per sesi oleh menu, jadi hanya dipakai untuk kejadian penting)

local SERVER_IP = "192.168.1.8"
local PORT      = 47777
local HELLO     = "MABAR1"

CreateThread(function()
  Wait(5000)
  local ok, err = native.udp_open(SERVER_IP, PORT)
  if not ok then
    log("mabar: udp_open gagal: " .. tostring(err))
    native.notify("mabar: socket gagal\n" .. tostring(err))
    return
  end
  log("mabar: socket siap, kirim ke " .. SERVER_IP .. ":" .. PORT)
  native.notify("mabar: socket siap")

  local sent, got, told = 0, 0, false
  while true do
    if native.udp_send(HELLO) then sent = sent + 1 end
    for _ = 1, 8 do
      local d, from = native.udp_recv()
      if not d then break end
      got = got + 1
      if not told and d:sub(1, 6) == HELLO then
        told = true
        log("mabar: balasan pertama dari " .. tostring(from))
        native.notify("mabar: relay membalas (" .. tostring(from) .. ")")
      end
    end
    if sent == 1 or sent % 10 == 0 then
      log(string.format("mabar: terkirim=%d diterima=%d", sent, got))
    end
    Wait(1000)
  end
end)
