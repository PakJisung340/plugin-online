ESX = nil

TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)

Citizen.CreateThread(function()
    RegisterServerEvent("farrel-admin:banPlayeron")
    AddEventHandler('farrel-admin:banPlayeron', function(playerId,reason,expires)
        local xPlayer = ESX.GetPlayerFromId(source)
        if not havePermission(xPlayer) then
            print(('farrel-admin: %s attempted to ban player!'):format(GetPlayerIdentifiers(source)[1]))
            return
        end
        if playerId ~= nil then
            local bannedIdentifiers = GetPlayerIdentifiers(playerId)
            local time = os.date('%d/%m/%Y 	%H:%M:%S', jumlahhari)
            local jumlahhari = expires * 86400
            local hari = os.time()+jumlahhari
            local kapanunban = os.date('%d/%m/%Y 	%H:%M:%S', hari)

            reason = reason.. _U("reasonadd", GetPlayerName(playerId), GetPlayerName(source))
            local ban = {banid = GetFreshBanId(),identifiers = bannedIdentifiers, reason = reason, expire = hari }
            updateBlacklist( ban )
            DropPlayer(playerId, _U("banned", reason, kapanunban))
        end
    end)
   
    function GetFreshBanId()
        if blacklist[#blacklist] then
            return blacklist[#blacklist].banid+1
        else
            return 1
        end
    end

    function addBan(data)
        if data then
            table.insert(blacklist, data)
        end
    end

    function updateBlacklist(data,remove, forceChange)
        local change= (forceChange or false)
        local content = LoadResourceFile(GetCurrentResourceName(), "banlist.json")
        if not content then
            SaveResourceFile(GetCurrentResourceName(), "banlist.json", json.encode({}), -1)
            content = json.encode({})
        end
        blacklist = json.decode(content)

        if data and not remove then
            addBan(data)
            change=true
        end
        if change then
            SaveResourceFile(GetCurrentResourceName(), "banlist.json", json.encode(blacklist, {indent = true}), -1)
        end
    end

    AddEventHandler('playerConnecting', function(playerName, setKickReason)
        loopUpdateBlacklist()
        local numIds = GetPlayerIdentifiers(source)
        if not blacklist then
            print("ADMIN: Ban List Errorr!\n")
            print("ADMIN: Please check this error soon, Bans will not work\n")
            return
        end
        for bi,blacklisted in ipairs(blacklist) do
            for i,theId in ipairs(numIds) do
                for ci,identifier in ipairs(blacklisted.identifiers) do
                    -- tolak hanya kalau identifier cocok dan masa ban belum habis
                    if identifier == theId and blacklisted.expire > os.time() then
                        local time = os.date('%d/%m/%Y 	%H:%M:%S', blacklisted.expire)
                        setKickReason(_U("bannedjoin",blacklisted.reason,time))
                        CancelEvent()
                    end
                end
            end
        end
    end)
	
    function loopUpdateBlacklist()
        updateBlacklist()
        SetTimeout(300000, loopUpdateBlacklist)
    end

    loopUpdateBlacklist()
end)
RegisterServerEvent("farrel-admin:kickPlayer")
AddEventHandler('farrel-admin:kickPlayer', function(playerId,reason)
    local sourceXPlayer = ESX.GetPlayerFromId(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if havePermission(xPlayer) then
        DropPlayer(playerId,reason .. " oleh : " ..sourceXPlayer.name)
    else
        print(('farrel-admin: %s attempted to kick player!'):format(GetPlayerIdentifiers(source)[1]))
    end
end)

RegisterServerEvent("farrel-admin:dv")
AddEventHandler("farrel-admin:dv", function(radius)
    local xPlayer = ESX.GetPlayerFromId(source)
    if havePermission(xPlayer) then
        TriggerClientEvent('farrel-admin:deleteVehicle', source, radius)
    else
        print(('farrel-admin: %s attempted to delete vehicle!'):format(GetPlayerIdentifiers(source)[1]))
    end
end)

ESX.RegisterServerCallback("farrel-admin:getadminRank", function(source, cb)
    local player = ESX.GetPlayerFromId(source)

    if player ~= nil then
        local playerGroup = player.getGroup()

        if playerGroup ~= nil then 
            cb(playerGroup)
        else
            cb("user")
        end
    else
        cb("user")
    end
end)
