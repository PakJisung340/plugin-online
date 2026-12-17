local freeze = false
local spectate = false
local selectedplayer
ESX = nil

Citizen.CreateThread(function()
    while ESX == nil do
        TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
        Citizen.Wait(0)
    end
end)

ChooseWep = {
    {label = "AP Pistol",                   weapon = 'weapon_appistol',}, 
    {label = "Assault Rifle",               weapon = 'weapon_assaultrifle',}, 
    {label = "Bullpup Shotgun",             weapon = 'weapon_bullpupshotgun',}, 
    {label = "Carbine Rifle",               weapon = 'weapon_carbinerifle',}, 
    {label = "Combat Pistol",               weapon = 'weapon_combatpistol',}, 
    {label = "Compact Rifle",               weapon = 'weapon_compactrifle',}, 
    {label = "Heavy Revolver",              weapon = 'weapon_revolver',}, 
    {label = "Heavy Sniper",                weapon = 'weapon_heavysniper',}, 
    {label = "Heavy Sniper Mk II",          weapon = 'weapon_heavysniper_mk2',}, 
    {label = "Homing Launcher",             weapon = 'weapon_hominglauncher',}, 
    {label = "Machine Pistol",              weapon = 'weapon_machinepistol',}, 
    {label = "Micro SMG",                   weapon = 'weapon_microsmg',}, 
    {label = "Mini SMG",                    weapon = 'weapon_minismg',}, 
    {label = "Molotov Cocktail",            weapon = 'weapon_molotov',},
    {label = "Pistol",                      weapon = 'weapon_pistol',}, 
    {label = "Pistol .50",                  weapon = 'weapon_pistol50',}, 
    {label = "Pump Shotgun",                weapon = 'weapon_pumpshotgun',}, 
    {label = "SMG",                         weapon = 'weapon_smg',},
    {label = "Sniper Rifle",                weapon = 'weapon_sniperrifle',}, 
    {label = "Special Carbine",             weapon = 'weapon_specialcarbine',}, 
    {label = "Stun Gun",                    weapon = 'weapon_stungun',},
}
	
AvailableWeatherTypes = {
    {label = "Extra Sunny",         weather = 'EXTRASUNNY',}, 
    {label = "Clear",               weather = 'CLEAR',}, 
    {label = "Neutral",             weather = 'NEUTRAL',}, 
    {label = "Smog",                weather = 'SMOG',}, 
    {label = "Foggy",               weather = 'FOGGY',}, 
    {label = "Overcast",            weather = 'OVERCAST',}, 
    {label = "Clouds",              weather = 'CLOUDS',}, 
    {label = "Clearing",            weather = 'CLEARING',}, 
    {label = "Rain",                weather = 'RAIN',}, 
    {label = "Thunder",             weather = 'THUNDER',}, 
    {label = "Snow",                weather = 'SNOW',}, 
    {label = "Blizzard",            weather = 'BLIZZARD',}, 
    {label = "Snowlight",           weather = 'SNOWLIGHT',}, 
    {label = "XMAS (Heavy Snow)",   weather = 'XMAS',}, 
    {label = "Halloween (Scarry)",  weather = 'HALLOWEEN',},
}

local time = {"06 00","09 00","12 00","15 00","18 00","21 00","24 00"}

Citizen.CreateThread(function()
	while true do
		Citizen.Wait(0)
        SetPlayerInvincible(PlayerId(), Godmode)
        SetEntityInvincible(PlayerPedId(), Godmode)
        
		if InfStamina then
			RestorePlayerStamina(PlayerId(), 1.0)
		end
        if Invisible then
            SetEntityVisible(GetPlayerPed(-1), false, 0)
        else
            SetEntityVisible(GetPlayerPed(-1), true, 0)
        end
		if deleteLazer then
            local color = {r = 255, g = 255, b = 255, a = 200}
            local position = GetEntityCoords(GetPlayerPed(-1))
            local hit, coords, entity = RayCastGamePlayCamera(1000.0)
            
            if hit and (IsEntityAVehicle(entity) or IsEntityAPed(entity) or IsEntityAnObject(entity)) then
                local entityCoord = GetEntityCoords(entity)
                local minimum, maximum = GetModelDimensions(GetEntityModel(entity))
                
                DrawEntityBoundingBox(entity, color)
                DrawLine(position.x, position.y, position.z, coords.x, coords.y, coords.z, color.r, color.g, color.b, color.a)
                DrawText3D(entityCoord.x, entityCoord.y, entityCoord.z, "Obj: " .. entity .. " Model: " .. GetEntityModel(entity).. " \nPress [~g~E~s~] to delete this object!", 2)

                if IsControlJustReleased(0, 38) then
                    SetEntityAsMissionEntity(entity, true, true)
                    DeleteEntity(entity)
                end

            elseif coords.x ~= 0.0 and coords.y ~= 0.0 then
                DrawLine(position.x, position.y, position.z, coords.x, coords.y, coords.z, color.r, color.g, color.b, color.a)
                DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.1, 0.1, 0.1, color.r, color.g, color.b, color.a, false, true, 2, nil, nil, false)
            end
        end


        if showCoords then
            local entity = IsPedInAnyVehicle(PlayerPedId()) and GetVehiclePedIsIn(PlayerPedId(), false) or PlayerPedId()
            x, y, z = table.unpack(GetEntityCoords(entity, true))
            
            roundx = tonumber(string.format("%.2f", x))
            roundy = tonumber(string.format("%.2f", y))
            roundz = tonumber(string.format("%.2f", z))
            
            DrawTxt("~r~X:~s~ "..roundx, 0.32, 0.00)
            DrawTxt("~r~Y:~s~ "..roundy, 0.38, 0.00)
            DrawTxt("~r~Z:~s~ "..roundz, 0.445, 0.00)
    
            heading = GetEntityHeading(entity)
            roundh = tonumber(string.format("%.2f", heading))
            DrawTxt("~r~H:~s~ "..roundh, 0.50, 0.00)
    
            local rx,ry,rz = table.unpack(GetEntityRotation(PlayerPedId(), 1))
            DrawTxt("~r~RX:~s~ "..tonumber(string.format("%.2f", rx)), 0.38, 0.03)
            DrawTxt("~r~RY:~s~ "..tonumber(string.format("%.2f", ry)), 0.44, 0.03)
            DrawTxt("~r~RZ:~s~ "..tonumber(string.format("%.2f", rz)), 0.495, 0.03)
        
            speed = GetEntitySpeed(PlayerPedId())
            rounds = tonumber(string.format("%.2f", speed))
            DrawTxt("~r~Player Speed: ~s~"..rounds, 0.40, 0.92)
    
            health = GetEntityHealth(PlayerPedId())
            DrawTxt("~r~Player Health: ~s~"..health, 0.40, 0.95)
    
            camRotX = GetGameplayCamRot().x
            DrawTxt("~r~CR X: ~s~"..tonumber(string.format("%.2f", camRotX)), 0.36, 0.88)
    
            camRotY = GetGameplayCamRot().y
            DrawTxt("~r~CR Y: ~s~"..tonumber(string.format("%.2f", camRotY)), 0.44, 0.88)
    
            camRotZ = GetGameplayCamRot().z
            DrawTxt("~r~CR Z: ~s~"..tonumber(string.format("%.2f", camRotZ)), 0.51, 0.88)
    
            veheng = GetVehicleEngineHealth(GetVehiclePedIsUsing(PlayerPedId()))
            vehbody = GetVehicleBodyHealth(GetVehiclePedIsUsing(PlayerPedId()))
            if IsPedInAnyVehicle(PlayerPedId(), 1) then
                vehenground = tonumber(string.format("%.2f", veheng))
                vehbodround = tonumber(string.format("%.2f", vehbody))
    
                DrawTxt("~r~Engine Health: ~s~"..vehenground, 0.015, 0.76)
    
                DrawTxt("~r~Body Health: ~s~"..vehbodround, 0.015, 0.73)
    
                DrawTxt("~r~Vehicle Fuel: ~s~"..tonumber(string.format("%.2f", GetVehicleFuelLevel(GetVehiclePedIsUsing(PlayerPedId())))), 0.015, 0.70)
            end
        end

		if shouldDraw then
            local nearbyPlayers = GetNeareastPlayers()
            for k, v in pairs(nearbyPlayers) do
                local x, y, z = table.unpack(v.coords)
                DrawText3D(x, y, z + 1.0, v.playerId .. ' | ' .. v.playerName) 
            end
        end
	end
end)

Citizen.CreateThread(function()
	FarrelMenu.CreateMenu("MainMenu", "INDOGUYS")
    FarrelMenu.SetSubTitle("MainMenu", "Options")
    FarrelMenu.SetMenuWidth("MainMenu", 0.5)
    FarrelMenu.SetMenuX("MainMenu", 0.769)
    FarrelMenu.SetMenuY("MainMenu", 0.04)
    FarrelMenu.SetMenuMaxOptionCountOnScreen("MainMenu", 30)
    FarrelMenu.SetTitleColor("MainMenu", 135, 206, 250, 255)
    FarrelMenu.SetTitleBackgroundColor("MainMenu", 0 , 0, 0, 150)
    FarrelMenu.SetMenuBackgroundColor("MainMenu", 0, 0, 0, 100)
    FarrelMenu.SetMenuSubTextColor("MainMenu", 255, 255, 255, 255)

    local function SetDefaultSubMenuProperties(menu)
        FarrelMenu.SetMenuWidth(menu, 0.5)
        FarrelMenu.SetTitleColor(menu, 135, 206, 250, 255)
        FarrelMenu.SetTitleBackgroundColor(menu, 0 , 0, 0, 150)
        FarrelMenu.SetMenuBackgroundColor(menu, 0, 0, 0, 100)
        FarrelMenu.SetMenuSubTextColor(menu, 255, 255, 255, 255)
    end

    FarrelMenu.CreateSubMenu('playerlist', 'MainMenu', 'Player List')
	SetDefaultSubMenuProperties("playerlist")
	FarrelMenu.CreateSubMenu('chooseweather', 'MainMenu', 'Choose Weather')
	SetDefaultSubMenuProperties("chooseweather")
	FarrelMenu.CreateSubMenu('choosetime', 'MainMenu', 'Choose Time')
	SetDefaultSubMenuProperties("choosetime")
    FarrelMenu.CreateSubMenu("spawnobj", "MainMenu", "Spawn Object Menu")
    SetDefaultSubMenuProperties("spawnobj")
    FarrelMenu.CreateSubMenu("deletevehicle", "MainMenu", "Delete Vehicle Menu")
    SetDefaultSubMenuProperties("deletevehicle")
    FarrelMenu.CreateSubMenu('utility', 'MainMenu', 'Utility')
	SetDefaultSubMenuProperties("utility")
	FarrelMenu.CreateSubMenu('worldopt', 'MainMenu', 'World Menu')
	SetDefaultSubMenuProperties("worldopt")
    FarrelMenu.CreateSubMenu('playermanage', 'MainMenu', 'Player manage')
	SetDefaultSubMenuProperties("playermanage")
	FarrelMenu.CreateSubMenu('vehicle', 'MainMenu', 'Vehicle manage')
	SetDefaultSubMenuProperties("vehicle")
	FarrelMenu.CreateSubMenu('SingleWepPlayer', 'MainMenu', 'Weapon manage')
	SetDefaultSubMenuProperties("SingleWepPlayer")
	FarrelMenu.CreateSubMenu('setjob', 'MainMenu', 'Set job')
	SetDefaultSubMenuProperties("setjob")
	FarrelMenu.CreateSubMenu('givemoney', 'MainMenu', 'Give money')
	SetDefaultSubMenuProperties("givemoney")
	FarrelMenu.CreateSubMenu("changeskin", "MainMenu", "Change Skin")
    SetDefaultSubMenuProperties("changeskin")
    FarrelMenu.CreateSubMenu("bannedmenu", "MainMenu", "Banned Menu")
    SetDefaultSubMenuProperties("bannedmenu")
    FarrelMenu.CreateSubMenu("bannedmenuoff", "MainMenu", "Banned Menu")
    SetDefaultSubMenuProperties("bannedmenuoff")
    
	while true do
		shouldDraw = false
        if FarrelMenu.IsMenuOpened('MainMenu') then ------------MAIN MENU------------
            if FarrelMenu.MenuButton('Player List', 'playerlist') then
            elseif FarrelMenu.MenuButton('Utility Menu', 'utility') then
			elseif FarrelMenu.MenuButton('World Menu', 'worldopt') then
			end

			FarrelMenu.Display()
            shouldDraw = true
        elseif FarrelMenu.IsMenuOpened('utility') then ------------SELF MENU------------
           -- if     FarrelMenu.MenuButton('Banned Menu', 'bannedmenuoff')  then	
            if FarrelMenu.MenuButton('Vehicle Menu', 'vehicle')  then	
            elseif FarrelMenu.MenuButton('Change Skin', 'changeskin') then
			elseif FarrelMenu.Button("No Clip") then
				ExecuteCommand('noclip')
			elseif FarrelMenu.Button("Suicide") then
				SetEntityHealth(PlayerPedId(), 0)
			elseif FarrelMenu.Button("Revive") then
				TriggerEvent("esx_ambulancejob:revive")
			elseif FarrelMenu.Button("Heal") then
				SetEntityHealth(PlayerPedId(), 200)
			elseif FarrelMenu.Button("Armor") then
				SetPedArmour(PlayerPedId(), 200)
			elseif FarrelMenu.Button("Full hunger & thirst") then
				TriggerEvent("esx_status:set", "hunger", 1000000)
				TriggerEvent("esx_status:set", "thirst", 1000000)	
            elseif FarrelMenu.Button("Reload Weapon") then
				local hash=GetSelectedPedWeapon(PlayerPedId())
				if hash~=nil then
					AddAmmoToPed(PlayerPedId(), hash,10000)
					exports['mythic_notify']:SendAlert('inform', 'senjata berhasil di reload', 2500, { ['background-color'] = '#0099ff', ['color'] = '#FFFFFF' })
				end	
            elseif FarrelMenu.CheckBox("Infinite Ammo",InfAmmo,function(enabled)InfAmmo = enabled SetPedInfiniteAmmo(PlayerPedId(), InfAmmo)end) then
			elseif FarrelMenu.CheckBox("Infinite Stamina",InfStamina,function(enabled)InfStamina = enabled end) then
            elseif FarrelMenu.CheckBox("God Mode",Godmode,function(enabled)Godmode = enabled end) then
            elseif FarrelMenu.CheckBox("Invisible",Invisible,function(enabled)Invisible = enabled end) then
            elseif FarrelMenu.CheckBox("Show Coords",showCoords,function(enabled)showCoords = enabled end) then
			elseif FarrelMenu.CheckBox("Delete Lazer", deleteLazer, function(checked) deleteLazer = checked end) then 
		end

            FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("worldopt") then ------------WORLD MENU------------
			if FarrelMenu.MenuButton('Weather', 'chooseweather') then
            elseif FarrelMenu.MenuButton('Time', 'choosetime') then
			elseif FarrelMenu.Button("Blackout") then
                ExecuteCommand('blackout')
			elseif FarrelMenu.Button("Freeze Time") then
                ExecuteCommand('freezetime')
			elseif FarrelMenu.Button("Freeze Weather") then
                ExecuteCommand('freezeweather')
            elseif FarrelMenu.MenuButton('Spawn Object', 'spawnobj') then
            elseif FarrelMenu.MenuButton('Delete Vehicle', 'deletevehicle') then
			end

			FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("chooseweather") then ------------WEATHER MENU------------
            for k, v in pairs(AvailableWeatherTypes) do
                if FarrelMenu.MenuButton(AvailableWeatherTypes[k].label, 'chooseweather') then
                    ExecuteCommand('weather '..AvailableWeatherTypes[k].weather)
                end
            end
            
			FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("choosetime") then ------------TIME MENU------------
            for i = 1, #time do
                if FarrelMenu.Button(time[i]) then
                    ExecuteCommand('time '..time[i])
                end
            end
			FarrelMenu.Display()
            shouldDraw = true
        elseif FarrelMenu.IsMenuOpened("spawnobj") then ------------SPAWN OBJECT MENU------------
            local playerPed = PlayerPedId()
            local coords, forward = GetEntityCoords(playerPed), GetEntityForwardVector(playerPed)
            local position = (coords + forward * 3.0)
            local color = {r = 255, g = 255, b = 255, a = 200}

            DrawLine(position.x, position.y, position.z, coords.x, coords.y, coords.z, color.r, color.g, color.b, color.a)
            message1 = message1 ~= nil and message1 or ''
            message2 = message2 ~= nil and message2 or ''

            if FarrelMenu.Button("Object", (message1 and message1 or nil)) then
                ShowTextEntry('Ketik Object', "", function(result)
                    message1 = result
                end)
            end

            message2 = message1 

            if FarrelMenu.Button("Spawn Object: " .. (message2 and message2 or "")) then
                if message1 == '' then 
                    --exports['farrel-tasknotify']:SendAlert('red', 'Input yang bener!', 10000)
                    exports['mythic_notify']:SendAlert('error', 'Input yang bener!', 2500, { ['background-color'] = '#0099ff', ['color'] = '#FFFFFF' })
                else
					ExecuteCommand('spawnobj '.. message1)
                end
            end

            FarrelMenu.Display()
            shouldDraw = true
        elseif FarrelMenu.IsMenuOpened("deletevehicle") then ------------DELETE VEHICLE MENU------------
            local playerPed = PlayerPedId()

            message1 = message1 ~= nil and message1 or ''
            message2 = message2 ~= nil and message2 or ''

            if FarrelMenu.Button("Radius", (message1 and message1 or nil)) then
                ShowTextEntry('Ketik Radius', "", function(result)
                    message1 = result
                end)
            end

            message2 = message1 

            if FarrelMenu.Button("Delete Vehicle: " .. (message2 and message2 or "")) then
                if message1 == '' then 
                    --exports['farrel-tasknotify']:SendAlert('red', 'Input yang bener!', 10000)
                    exports['mythic_notify']:SendAlert('error', 'Input yang bener!', 2500, { ['background-color'] = '#0099ff', ['color'] = '#FFFFFF' })
                else
					TriggerServerEvent("farrel-admin:dv", message1)
                end
            end

            FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("vehicle") then ------------VEHICLE MENU------------
			local veh = GetVehiclePedIsIn(PlayerPedId(), 0)
			if FarrelMenu.Button("Repair Vehicle") then
				SetVehicleEngineHealth(veh, 1000)
				SetVehicleFixed(veh)
				SetVehicleEngineOn(veh, 1, 1)
			elseif FarrelMenu.Button("Clean Vehicle") then
				SetVehicleDirtLevel(veh, 0)
			elseif FarrelMenu.Button("Max All Tuning") then
				MaxOut(GetVehiclePedIsUsing(PlayerPedId()))
			elseif FarrelMenu.Button("Max Performance") then
				engine(GetVehiclePedIsUsing(PlayerPedId()))
			end

			FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("SingleWepPlayer") then ------------WEAPON MENU------------
			local target = GetPlayerServerId(selectedplayer)
			local ammo = 10000
			for k, v in pairs(ChooseWep) do
                if FarrelMenu.MenuButton(ChooseWep[k].label, 'SingleWepPlayer') then
                    ExecuteCommand('giveweapon '..GetPlayerServerId(selectedplayer).. " " .. ChooseWep[k].weapon .. " " .. ammo)
                end
            end

			FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("setjob") then --Setjob Menu
            message1 = message1 ~= nil and message1 or ''
            message2 = message2 ~= nil and message2 or ''
            message3 = message3 ~= nil and message3 or ''

            if FarrelMenu.Button("Job", (message1 and message1 or nil)) then
                ShowTextEntry('Ketik Job', "", function(result)
                    message1 = result
                end)
            end

            if FarrelMenu.Button("Rank", (message2 and message2 or nil)) then
                ShowTextEntry('Ketik Rank', "", function(result)
                    message2 = tonumber(result)
                end)
            end
            message3 = message1 .. ' | ' .. message2 

            if FarrelMenu.Button("Set Job: " .. (message3 and message3 or "")) then
                if message1 == '' or message2 == '' then 
                    --exports['farrel-tasknotify']:SendAlert('red', 'Input yang bener!', 10000)
                    exports['mythic_notify']:SendAlert('error', 'Input yang bener!', 2500, { ['background-color'] = '#0099ff', ['color'] = '#FFFFFF' })
                else
					ExecuteCommand('setjob '..GetPlayerServerId(selectedplayer).. " " .. message1 .. " " .. message2)
                    FarrelMenu.CloseMenu()
                end
            end

            FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("givemoney") then ------------GIVEMONEY MENU------------
            message1 = message1 ~= nil and message1 or 'cas/bank/black'
            message2 = message2 ~= nil and message2 or '0'
            message3 = message3 ~= nil and message3 or '0'

           
            if FarrelMenu.Button("Type", (message1 and message1 or "cash")) then
                ShowTextEntry('Type?', "", function(result)
                    message1 = result
                end)
            end

            if FarrelMenu.Button("Amount", (message2 and message2 or "0")) then
                ShowTextEntry('Amount?', "", function(result)
                    message2 = result
                end)
            end

            message3 = message1 .. ' | ' .. message2

            if FarrelMenu.Button("Set Money: " .. (message3 and message3 or "")) then
                if message1 == nil then message1 = 'cash' end
                ExecuteCommand('setmoney '..GetPlayerServerId(selectedplayer).. " " .. message1 .. " " .. message2)
            end

            FarrelMenu.Display()
            shouldDraw = true
		elseif FarrelMenu.IsMenuOpened("bannedmenu") then ------------BANNED ONLINE MENU------------
            message1 = message1 ~= nil and message1 or ''
            message2 = message2 ~= nil and message2 or ''
            message3 = message3 ~= nil and message3 or ''

            if FarrelMenu.Button("Reason", (message1 and message1 or nil)) then
                ShowTextEntry('Ketik Alasan', "", function(result)
                    message1 = result
                end)
            end

            if FarrelMenu.Button("Hari", (message2 and message2 or nil)) then
                ShowTextEntry('Hari', "", function(result)
                    message2 = result
                end)
            end

            message3 = message1 .. ' | ' .. message2 
            if FarrelMenu.Button("Banned Player: " .. (message3 and message3 or "")) then
                if message1 == '' or message2 == '' then 
                    --exports['farrel-tasknotify']:SendAlert('red', 'Input yang bener!', 10000)
                    exports['mythic_notify']:SendAlert('error', 'Input yang bener!', 2500, { ['background-color'] = '#0099ff', ['color'] = '#FFFFFF' })
                else
                    TriggerServerEvent('farrel-admin:banPlayeron', GetPlayerServerId(selectedplayer),message1, message2)
                    FarrelMenu.CloseMenu()
                end
            end

            FarrelMenu.Display()
            shouldDraw = true
        --[[elseif FarrelMenu.IsMenuOpened("bannedmenuoff") then ------------BANNED OFFLINE MENU------------
            message1 = message1 ~= nil and message1 or ''
            message2 = message2 ~= nil and message2 or ''
            message3 = message3 ~= nil and message3 or ''
            message4 = message4 ~= nil and message4 or ''

            if FarrelMenu.Button("Hex", (message1 and message1 or nil)) then
                ShowTextEntry('Ketik Hex', "", function(result)
                    message1 = result
                end)
            end

            if FarrelMenu.Button("Reason", (message2 and message2 or nil)) then
                ShowTextEntry('Ketik Alasan', "", function(result)
                    message2 = result
                end)
            end

            if FarrelMenu.Button("Hari", (message3 and message3 or nil)) then
                ShowTextEntry('Hari', "", function(result)
                    message3 = result
                end)
            end

            message4 = message1 .. ' | ' .. message2 .. ' | ' .. message3 
            if FarrelMenu.Button("Banned Player: " .. (message4 and message4 or "")) then
                if message1 == '' or message2 == '' or message3 == '' then 
                    exports['farrel-tasknotify']:SendAlert('red', 'Input yang bener!', 10000)
                else
                    TriggerServerEvent('farrel-admin:banPlayeroff',message1, message2,message3)
                    FarrelMenu.CloseMenu()
                end
            end

            FarrelMenu.Display()
            shouldDraw = true]]
        elseif FarrelMenu.IsMenuOpened("changeskin") then ------------CHANGE SKIN MENU------------
            message1 = message1 ~= nil and message1 or ''

            if FarrelMenu.Button("Skin Model", (message1 and message1 or nil)) then
                ShowTextEntry('Ketik Skin Model', "", function(result)
                    message1 = result
                end)
            end

            if FarrelMenu.Button("Change Skin: " .. (message1 and message1 or "")) then
                TriggerEvent('farrel-admin:ChangeSkin', message1)
            end

            FarrelMenu.Display()
            shouldDraw = true
        elseif FarrelMenu.IsMenuOpened('playerlist') then ------------PLAYER LIST------------
            for _,i in pairs(GetActivePlayers()) do
                if FarrelMenu.MenuButton(("["..GetPlayerServerId(i)..'] ' ..GetPlayerName(i).." "..(IsPedDeadOrDying(GetPlayerPed(i), 1) and "~r~Mati" or "~g~Hidup")), 'playermanage') then
                    selectedplayer = i
                end
            end

            FarrelMenu.Display()
            shouldDraw = true
        elseif FarrelMenu.IsMenuOpened('playermanage') then ------------PLAYER LIST MENU------------
            if FarrelMenu.Button("Spectate") then
                SpectatePlayer(selectedplayer)
            elseif FarrelMenu.Button("Freeze") then
                ExecuteCommand('freeze '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Goto") then
                ExecuteCommand('goto '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Bring") then
                ExecuteCommand('bring '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Heal") then
                ExecuteCommand('heal '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Revive") then
                ExecuteCommand('revive '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Slay") then
				ExecuteCommand('kill '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Slap") then
                ExecuteCommand('slap '..GetPlayerServerId(selectedplayer))
            elseif FarrelMenu.Button("Fly") then
                ExecuteCommand('fly '..GetPlayerServerId(selectedplayer))
			elseif FarrelMenu.Button("Clone") then
                TriggerEvent('farrel-admin:ClonePed', GetPlayerPed(selectedplayer)) 
			elseif FarrelMenu.Button("Set job") then
				FarrelMenu.OpenMenu("setjob")
            elseif FarrelMenu.Button("Give money") then
				FarrelMenu.OpenMenu("givemoney")
            elseif FarrelMenu.Button("Give Weapon") then
				FarrelMenu.OpenMenu("SingleWepPlayer")
			elseif FarrelMenu.Button("Clear Inventory") then
				ShowTextEntry('Y or N', "", function(confirm)
					if confirm == "y" or confirm == "Y" then
						ExecuteCommand('clearinventory '..GetPlayerServerId(selectedplayer))
						ExecuteCommand('clearloadout '..GetPlayerServerId(selectedplayer))
					else
						FarrelMenu.CloseMenu()
					end
				end)
            elseif FarrelMenu.Button("Kick Player") then
                ShowTextEntry('Reason', "", function(reason)
					if reason == nil then reason = 'No Reason' end
					TriggerServerEvent("farrel-admin:kickPlayer", GetPlayerServerId(selectedplayer), reason) 
				end)
            elseif FarrelMenu.MenuButton('Banned', 'bannedmenu') then
            end

            FarrelMenu.Display()
            shouldDraw = true
		elseif IsDisabledControlPressed(0, 178) then
            ESX.TriggerServerCallback("farrel-admin:getadminRank", function(playerRank)
                -- daftar pangkat admin diambil dari config.lua
                for _, rank in ipairs(Config.adminRanks) do
                    if playerRank == rank then
                        FarrelMenu.OpenMenu("MainMenu")
                        break
                    end
                end
            end)
		else
			Citizen.Wait(100)
		end
		Citizen.Wait(0)
	end
end)

deleteLazer = false

SpectatePlayer = function(player)
    local playerPed = PlayerPedId()
    spectate = not spectate
    local targetPed = GetPlayerPed(player)

    if (spectate) then
        DoScreenFadeOut(500)
        while (IsScreenFadingOut()) do Citizen.Wait(0) end
        NetworkSetInSpectatorMode(false, 0)
        NetworkSetInSpectatorMode(true, targetPed)
        DoScreenFadeIn(500)
    else
        DoScreenFadeOut(500)
        while (IsScreenFadingOut()) do Citizen.Wait(0) end
        NetworkSetInSpectatorMode(false, 0)
        DoScreenFadeIn(500)
    end
end

local textEntryCb

local function nuiCallBack(data)
    if data.textEntry then
        textEntryCb(data.text and data.text or nil)
    end

    if data.close then
        SetNuiFocus(false, false)
    end

    if data.showcursor or data.showcursor == false then SetNuiFocus(data.showcursor, data.showcursor) end
end

RegisterNUICallback("nuiMessage", nuiCallBack)

function ShowTextEntry(title, subMsg, cb)
    SendNUIMessage({
        open = true, textEntry = true, title = title, submsg = subMsg and subMsg or ""
    })

    textEntryCb = function(text) cb(text) end
end

function openTextEntry(title)
    ShowTextEntry(title, "", function(result)

    end)
end
function GetInputMode()
	return Citizen.InvokeNative(0xA571D46727E2B718, 2) and "MouseAndKeyboard" or "GamePad"
end

function GetNeareastPlayers()
    local players = {}

    for _, i in ipairs(GetActivePlayers()) do        -- do stuff
        table.insert(players, 
        { 
            playerName = GetPlayerName(i), 
            playerId = GetPlayerServerId(i), 
            coords = GetEntityCoords(GetPlayerPed(i)) 
        })
    end

    return players
end

-- Draws boundingbox around the object with given color parms
function DrawEntityBoundingBox(entity, color)
    local model = GetEntityModel(entity)
    local min, max = GetModelDimensions(model)
    local rightVector, forwardVector, upVector, position = GetEntityMatrix(entity)

    -- Calculate size
    local dim = { x = 0.5*(max.x - min.x), y = 0.5*(max.y - min.y), z = 0.5*(max.z - min.z)}

    local FUR = {x = position.x + dim.y*rightVector.x + dim.x*forwardVector.x + dim.z*upVector.x, y = position.y + dim.y*rightVector.y + dim.x*forwardVector.y + dim.z*upVector.y, z = 0}

    local FUR_bool, FUR_z = GetGroundZFor_3dCoord(FUR.x, FUR.y, 1000.0, 0)
    FUR.z = FUR_z
    FUR.z = FUR.z + 2 * dim.z

    local BLL = {x = position.x - dim.y*rightVector.x - dim.x*forwardVector.x - dim.z*upVector.x,y = position.y - dim.y*rightVector.y - dim.x*forwardVector.y - dim.z*upVector.y,z = 0}
    local BLL_bool, BLL_z = GetGroundZFor_3dCoord(FUR.x, FUR.y, 1000.0, 0)
    BLL.z = BLL_z

    -- DEBUG
    local edge1 = BLL
    local edge5 = FUR
    local edge2 = {x = edge1.x + 2 * dim.y*rightVector.x, y = edge1.y + 2 * dim.y*rightVector.y,z = edge1.z + 2 * dim.y*rightVector.z}
    local edge3 = {x = edge2.x + 2 * dim.z*upVector.x,y = edge2.y + 2 * dim.z*upVector.y,z = edge2.z + 2 * dim.z*upVector.z}
    local edge4 = {x = edge1.x + 2 * dim.z*upVector.x,y = edge1.y + 2 * dim.z*upVector.y,z = edge1.z + 2 * dim.z*upVector.z}
    local edge6 = {x = edge5.x - 2 * dim.y*rightVector.x,y = edge5.y - 2 * dim.y*rightVector.y,z = edge5.z - 2 * dim.y*rightVector.z}
    local edge7 = {x = edge6.x - 2 * dim.z*upVector.x, y = edge6.y - 2 * dim.z*upVector.y,z = edge6.z - 2 * dim.z*upVector.z}
    local edge8 = {x = edge5.x - 2 * dim.z*upVector.x, y = edge5.y - 2 * dim.z*upVector.y,z = edge5.z - 2 * dim.z*upVector.z}

    DrawLine(edge1.x, edge1.y, edge1.z, edge2.x, edge2.y, edge2.z, color.r, color.g, color.b, color.a)
    DrawLine(edge1.x, edge1.y, edge1.z, edge4.x, edge4.y, edge4.z, color.r, color.g, color.b, color.a)
    DrawLine(edge2.x, edge2.y, edge2.z, edge3.x, edge3.y, edge3.z, color.r, color.g, color.b, color.a)
    DrawLine(edge3.x, edge3.y, edge3.z, edge4.x, edge4.y, edge4.z, color.r, color.g, color.b, color.a)
    DrawLine(edge5.x, edge5.y, edge5.z, edge6.x, edge6.y, edge6.z, color.r, color.g, color.b, color.a)
    DrawLine(edge5.x, edge5.y, edge5.z, edge8.x, edge8.y, edge8.z, color.r, color.g, color.b, color.a)
    DrawLine(edge6.x, edge6.y, edge6.z, edge7.x, edge7.y, edge7.z, color.r, color.g, color.b, color.a)
    DrawLine(edge7.x, edge7.y, edge7.z, edge8.x, edge8.y, edge8.z, color.r, color.g, color.b, color.a)
    DrawLine(edge1.x, edge1.y, edge1.z, edge7.x, edge7.y, edge7.z, color.r, color.g, color.b, color.a)
    DrawLine(edge2.x, edge2.y, edge2.z, edge8.x, edge8.y, edge8.z, color.r, color.g, color.b, color.a)
    DrawLine(edge3.x, edge3.y, edge3.z, edge5.x, edge5.y, edge5.z, color.r, color.g, color.b, color.a)
    DrawLine(edge4.x, edge4.y, edge4.z, edge6.x, edge6.y, edge6.z, color.r, color.g, color.b, color.a)
end

-- Embed direction in rotation vector
function RotationToDirection(rotation)
	local adjustedRotation = { x = (math.pi / 180) * rotation.x, y = (math.pi / 180) * rotation.y, z = (math.pi / 180) * rotation.z }
	local direction = {x = -math.sin(adjustedRotation.z) * math.abs(math.cos(adjustedRotation.x)), y = math.cos(adjustedRotation.z) * math.abs(math.cos(adjustedRotation.x)), z = math.sin(adjustedRotation.x)}
	return direction
end

-- Raycast function for "Admin Lazer"
function RayCastGamePlayCamera(distance)
    local cameraRotation = GetGameplayCamRot()
	local cameraCoord = GetGameplayCamCoord()
	local direction = RotationToDirection(cameraRotation)
	local destination = { x = cameraCoord.x + direction.x * distance, y = cameraCoord.y + direction.y * distance, z = cameraCoord.z + direction.z * distance }
	local a, b, c, d, e = GetShapeTestResult(StartShapeTestRay(cameraCoord.x, cameraCoord.y, cameraCoord.z, destination.x, destination.y, destination.z, -1, PlayerPedId(), 0))
	return b, c, e
end

function MaxOut(veh)
    SetVehicleModKit(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0)
    SetVehicleWheelType(GetVehiclePedIsIn(GetPlayerPed(-1), false), 7)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 1, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 1) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 2, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 2) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 3, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 3) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 4, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 4) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 5, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 5) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 6, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 6) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 7, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 7) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 8, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 8) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 9, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 9) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 10, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 10) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 11, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 11) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 12, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 12) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 13, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 13) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 14, 16, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 16, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 16) - 1, false)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 17, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 18, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 19, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 20, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 21, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 22, true)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 23, 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 24, 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 25, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 25) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 27, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 27) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 28, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 28) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 30, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 30) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 33, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 33) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 34, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 34) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 35, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 35) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 38, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 38) - 1, true)
    SetVehicleWindowTint(GetVehiclePedIsIn(GetPlayerPed(-1), false), 1)
    SetVehicleTyresCanBurst(GetVehiclePedIsIn(GetPlayerPed(-1), false), false)
    SetVehicleNumberPlateTextIndex(GetVehiclePedIsIn(GetPlayerPed(-1), false), 5)
end

function engine(veh)
	SetVehicleModKit(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 11, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 11) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 12, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 12) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 13, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 13) - 1, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 15, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 15) - 2, false)
    SetVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 16, GetNumVehicleMods(GetVehiclePedIsIn(GetPlayerPed(-1), false), 16) - 1, false)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 17, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 18, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 19, true)
    ToggleVehicleMod(GetVehiclePedIsIn(GetPlayerPed(-1), false), 21, true)
    SetVehicleTyresCanBurst(GetVehiclePedIsIn(GetPlayerPed(-1), false), false)				
end

local function RGBRainbow(frequency)
    local result = {}
    local curtime = GetGameTimer() / 1000

    result.r = math.floor(math.sin(curtime * frequency + 0) * 127 + 128)
    result.g = math.floor(math.sin(curtime * frequency + 2) * 127 + 128)
    result.b = math.floor(math.sin(curtime * frequency + 4) * 127 + 128)

    return result
end

function math.round(num, numDecimalPlaces)
    return tonumber(string.format("%." .. (numDecimalPlaces or 0) .. "f", num))
end

function DrawTxt(text, x, y)
	SetTextFont(0)
	SetTextProportional(1)
	SetTextScale(0.0, 0.4)
	SetTextDropshadow(1, 0, 0, 0, 255)
	SetTextEdge(1, 0, 0, 0, 255)
	SetTextDropShadow()
	SetTextOutline()
	SetTextEntry("STRING")
	AddTextComponentString(text)
	DrawText(x, y)
end

function DrawText3D(x, y, z, text)
    local onScreen, _x, _y = World3dToScreen2d(x, y, z)
    if onScreen then
        local dist = GetDistanceBetweenCoords(GetGameplayCamCoords(), x, y, z, 1)
        local scale = 1.8 * (1 / dist) * (1 / GetGameplayCamFov()) * 100

        SetTextScale(scale, scale)
        SetTextFont(4)
        SetTextProportional(1)
        SetTextColour(255, 255, 255, 255)
        SetTextDropShadow(0, 0, 0, 0, 255)
        SetTextDropShadow()
        SetTextEdge(4, 0, 0, 0, 255)
        SetTextOutline()
        SetTextEntry("STRING")
        SetTextCentre(1)
        AddTextComponentString(text)
        DrawText(_x, _y)
    end
end

RegisterNetEvent('farrel-admin:ChangeSkin')
AddEventHandler('farrel-admin:ChangeSkin', function(model)
    local modelHash = GetHashKey(model)
    ESX.Streaming.RequestModel(modelHash, function()
        SetPlayerModel(PlayerId(), modelHash)
        SetPedRandomComponentVariation(PlayerPedId(), true)
        SetModelAsNoLongerNeeded(modelHash)
    end)
end)

RegisterNetEvent("farrel-admin:ClonePed")
AddEventHandler('farrel-admin:ClonePed', function(target)
    local ped = target
    local me = PlayerPedId()

    hat = GetPedPropIndex(ped, 0)
    hat_texture = GetPedPropTextureIndex(ped, 0)

    glasses = GetPedPropIndex(ped, 1)
    glasses_texture = GetPedPropTextureIndex(ped, 1)

    ear = GetPedPropIndex(ped, 2)
    ear_texture = GetPedPropTextureIndex(ped, 2)

    watch = GetPedPropIndex(ped, 6)
    watch_texture = GetPedPropTextureIndex(ped, 6)

    wrist = GetPedPropIndex(ped, 7)
    wrist_texture = GetPedPropTextureIndex(ped, 7)

    head_drawable = GetPedDrawableVariation(ped, 0)
    head_palette = GetPedPaletteVariation(ped, 0)
    head_texture = GetPedTextureVariation(ped, 0)

    beard_drawable = GetPedDrawableVariation(ped, 1)
    beard_palette = GetPedPaletteVariation(ped, 1)
    beard_texture = GetPedTextureVariation(ped, 1)

    hair_drawable = GetPedDrawableVariation(ped, 2)
    hair_palette = GetPedPaletteVariation(ped, 2)
    hair_texture = GetPedTextureVariation(ped, 2)

    torso_drawable = GetPedDrawableVariation(ped, 3)
    torso_palette = GetPedPaletteVariation(ped, 3)
    torso_texture = GetPedTextureVariation(ped, 3)

    legs_drawable = GetPedDrawableVariation(ped, 4)
    legs_palette = GetPedPaletteVariation(ped, 4)
    legs_texture = GetPedTextureVariation(ped, 4)

    hands_drawable = GetPedDrawableVariation(ped, 5)
    hands_palette = GetPedPaletteVariation(ped, 5)
    hands_texture = GetPedTextureVariation(ped, 5)

    foot_drawable = GetPedDrawableVariation(ped, 6)
    foot_palette = GetPedPaletteVariation(ped, 6)
    foot_texture = GetPedTextureVariation(ped, 6)

    acc1_drawable = GetPedDrawableVariation(ped, 7)
    acc1_palette = GetPedPaletteVariation(ped, 7)
    acc1_texture = GetPedTextureVariation(ped, 7)

    acc2_drawable = GetPedDrawableVariation(ped, 8)
    acc2_palette = GetPedPaletteVariation(ped, 8)
    acc2_texture = GetPedTextureVariation(ped, 8)

    acc3_drawable = GetPedDrawableVariation(ped, 9)
    acc3_palette = GetPedPaletteVariation(ped, 9)
    acc3_texture = GetPedTextureVariation(ped, 9)

    mask_drawable = GetPedDrawableVariation(ped, 10)
    mask_palette = GetPedPaletteVariation(ped, 10)
    mask_texture = GetPedTextureVariation(ped, 10)

    aux_drawable = GetPedDrawableVariation(ped, 11)
    aux_palette = GetPedPaletteVariation(ped, 11)   
    aux_texture = GetPedTextureVariation(ped, 11)

    SetPedPropIndex(me, 0, hat, hat_texture, 1)
    SetPedPropIndex(me, 1, glasses, glasses_texture, 1)
    SetPedPropIndex(me, 2, ear, ear_texture, 1)
    SetPedPropIndex(me, 6, watch, watch_texture, 1)
    SetPedPropIndex(me, 7, wrist, wrist_texture, 1)

    SetPedComponentVariation(me, 0, head_drawable, head_texture, head_palette)
    SetPedComponentVariation(me, 1, beard_drawable, beard_texture, beard_palette)
    SetPedComponentVariation(me, 2, hair_drawable, hair_texture, hair_palette)
    SetPedComponentVariation(me, 3, torso_drawable, torso_texture, torso_palette)
    SetPedComponentVariation(me, 4, legs_drawable, legs_texture, legs_palette)
    SetPedComponentVariation(me, 5, hands_drawable, hands_texture, hands_palette)
    SetPedComponentVariation(me, 6, foot_drawable, foot_texture, foot_palette)
    SetPedComponentVariation(me, 7, acc1_drawable, acc1_texture, acc1_palette)
    SetPedComponentVariation(me, 8, acc2_drawable, acc2_texture, acc2_palette)
    SetPedComponentVariation(me, 9, acc3_drawable, acc3_texture, acc3_palette)
    SetPedComponentVariation(me, 10, mask_drawable, mask_texture, mask_palette)
    SetPedComponentVariation(me, 11, aux_drawable, aux_texture, aux_palette)
end)

RegisterNetEvent('farrel-admin:deleteVehicle')
AddEventHandler('farrel-admin:deleteVehicle', function(radius)
    radius = tonumber(radius)
    if radius == 0 then 
        for vehicle in EnumerateVehicles() do
           SetEntityAsMissionEntity(GetVehiclePedIsIn(vehicle, true), 1, 1)
            DeleteEntity(GetVehiclePedIsIn(vehicle, true))
            SetEntityAsMissionEntity(vehicle, 1, 1)
            DeleteEntity(vehicle)
        end
    else
        local playerPed = PlayerPedId()
        radius = tonumber(radius) + 0.01
        local vehArea = ESX.Game.GetVehiclesInArea(GetEntityCoords(playerPed), radius)
        for veh1, veh2 in ipairs(vehArea) do
            local ty = 0

            while not NetworkHasControlOfEntity(veh2) and ty < 50 and DoesEntityExist(veh2) do
                NetworkRequestControlOfEntity(veh2)
                ty = ty + 1
            end

            if DoesEntityExist(veh2) and NetworkHasControlOfEntity(veh2) then
                SetEntityAsMissionEntity(veh2, false, true)
                DeleteVehicle(veh2)
            end
        end
    end
end)

RegisterNetEvent('farrel-admin:teleportUser')
AddEventHandler('farrel-admin:teleportUser', function(x, y, z)
    SetEntityCoords(PlayerPedId(), x, y, z)
end)
