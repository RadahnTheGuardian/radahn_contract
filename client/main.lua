local currentContractId
local ESX = exports['es_extended']:getSharedObject()

local function isAllowedJob(job)
	if not Config.AllowedJobs then return false end
	return job and Config.AllowedJobs[job] ~= nil
end

local function playerJob()
	local xPlayer = ESX.GetPlayerData() or {}
	return xPlayer.job and xPlayer.job.name or nil
end

local function toHash(entry)
	if type(entry) == 'number' then return entry end
	if type(entry) == 'string' then
		if joaat then return joaat(entry) end
		return GetHashKey(entry)
	end
	return nil
end

local function isVehicleBlacklisted(model)
	local list = Config.BlacklistedVehicles
	if not list or #list == 0 then return false end
	if not model or model == 0 then return false end
	for _, entry in ipairs(list) do
		local h = toHash(entry)
		if h and h == model then
			return true
		end
	end
	return false
end

local function notify(msg, ntype)
	if lib and lib.notify then
		lib.notify({
			title = 'Compraventa',
			description = msg,
			type = Config.NotifyType[ntype or 'info'] or 'inform'
		})
	else
		print(('[radahn_contract] %s'):format(msg))
	end
end

local function vecFromRot(rot)
	local z = math.rad(rot.z)
	local x = math.rad(rot.x)
	local num = math.abs(math.cos(x))
	return vector3(-math.sin(z) * num, math.cos(z) * num, math.sin(x))
end

local function raycastVehicle(distance)
	local camCoord = GetGameplayCamCoord()
	local direction = vecFromRot(GetGameplayCamRot(2))
	local dest = camCoord + (direction * distance)
	local handle = StartShapeTestRay(camCoord.x, camCoord.y, camCoord.z, dest.x, dest.y, dest.z, 10, PlayerPedId(), 0)
	local _, hit, _, _, entityHit = GetShapeTestResult(handle)
	if hit == 1 and DoesEntityExist(entityHit) and IsEntityAVehicle(entityHit) then
		return entityHit
	end
	return 0
end

local function trimPlate(plate)
	return plate and plate:gsub('%s+', '') or ''
end

local function getVehicleData()
	local ped = PlayerPedId()
	local veh = 0
	if IsPedInAnyVehicle(ped, false) then
		veh = GetVehiclePedIsIn(ped, false)
	else
		veh = raycastVehicle(Config.SelectionDistance or 5.0)
	end

	if veh == 0 or not DoesEntityExist(veh) then return nil end

	local plate = trimPlate(GetVehicleNumberPlateText(veh))
	local model = GetEntityModel(veh)
	local make = GetDisplayNameFromVehicleModel(model)
	local label = GetLabelText(make)
	if label == 'NULL' then label = make end

	local netId = NetworkGetNetworkIdFromEntity(veh)

	return {
		plate = plate or '---',
		vehicle = label or '---',
		make = make or '---',
		model = model,
		netId = netId,
	}
end

local function getNearbyPlayers(radius)
	local ped = PlayerPedId()
	local coords = GetEntityCoords(ped)
	local list = {}

	for _, ply in ipairs(GetActivePlayers()) do
		local isSelf = (ply == PlayerId())
		if not isSelf or Config.DebugAllowSamePlayer then
			local target = GetPlayerPed(ply)
			local dist = #(coords - GetEntityCoords(target))
			if isSelf or dist <= radius then
				list[#list + 1] = {
					serverId = GetPlayerServerId(ply),
					name = GetPlayerName(ply)
				}
			end
		end
	end

	return list
end

local function fetchCharacterNames(ids)
	if not ids or #ids == 0 then return {} end
	if lib and lib.callback then
		local map = lib.callback.await('radahn_contract:getNames', false, ids)
		return map or {}
	end
	return {}
end

local function selectParticipants()
	local nearby = getNearbyPlayers(Config.SelectionDistance or 5.0)

	if not Config.DebugAllowSamePlayer and #nearby < 2 then
		notify('Necesitas al vendedor y comprador cerca.', 'error')
		return nil, nil
	end

	if Config.DebugAllowSamePlayer and #nearby < 1 then
		notify('No hay nadie cerca para pruebas.', 'error')
		return nil, nil
	end

	local ids = {}
	for _, info in ipairs(nearby) do ids[#ids + 1] = info.serverId end
	local nameMap = fetchCharacterNames(ids)

	local options = {}
	for _, info in ipairs(nearby) do
		local labelName = nameMap[info.serverId] or info.name or ('ID ' .. info.serverId)
		options[#options + 1] = { label = ('%s (%d)'):format(labelName, info.serverId), value = info.serverId }
	end

	if lib and lib.inputDialog then
		local result = lib.inputDialog('Proceso de compraventa', {
			{ type = 'select', label = 'Vendedor', options = options },
			{ type = 'select', label = 'Comprador', options = options }
		})
		if not result then return nil, nil end
		local sellerId = tonumber(result[1])
		local buyerId = tonumber(result[2])
		if not sellerId or not buyerId then
			notify('Selecciona personas válidas.', 'error')
			return nil, nil
		end
		if not Config.DebugAllowSamePlayer and sellerId == buyerId then
			notify('Selecciona personas distintas.', 'error')
			return nil, nil
		end
		return sellerId, buyerId
	end

	-- Fallback rápido: si debug permite mismo jugador
	if #nearby == 1 and Config.DebugAllowSamePlayer then
		return nearby[1].serverId, nearby[1].serverId
	end

	-- Fallback por defecto toma los dos primeros
	return nearby[1].serverId, nearby[2].serverId
end

local function selectSellerOnly()
	local nearby = getNearbyPlayers(Config.SelectionDistance or 5.0)
	if #nearby < 1 then
		notify('Necesitas al vendedor cerca.', 'error')
		return nil
	end

	local ids = {}
	for _, info in ipairs(nearby) do ids[#ids + 1] = info.serverId end
	local nameMap = fetchCharacterNames(ids)

	local options = {}
	for _, info in ipairs(nearby) do
		local labelName = nameMap[info.serverId] or info.name or ('ID ' .. info.serverId)
		options[#options + 1] = { label = ('%s (%d)'):format(labelName, info.serverId), value = info.serverId }
	end

	if lib and lib.inputDialog then
		local result = lib.inputDialog('Compra empresa', {
			{ type = 'select', label = 'Vendedor', options = options }
		})
		if not result then return nil end
		local sellerId = tonumber(result[1])
		if not sellerId then
			notify('Selecciona un vendedor válido.', 'error')
			return nil
		end
		return sellerId
	end

	return nearby[1].serverId
end

local function selectBuyerOnly()
	local nearby = getNearbyPlayers(Config.SelectionDistance or 5.0)
	if #nearby < 1 then
		notify('Necesitas al comprador cerca.', 'error')
		return nil
	end

	local ids = {}
	for _, info in ipairs(nearby) do ids[#ids + 1] = info.serverId end
	local nameMap = fetchCharacterNames(ids)

	local options = {}
	for _, info in ipairs(nearby) do
		local labelName = nameMap[info.serverId] or info.name or ('ID ' .. info.serverId)
		options[#options + 1] = { label = ('%s (%d)'):format(labelName, info.serverId), value = info.serverId }
	end

	if lib and lib.inputDialog then
		local result = lib.inputDialog('Venta empresa', {
			{ type = 'select', label = 'Comprador', options = options }
		})
		if not result then return nil end
		local buyerId = tonumber(result[1])
		if not buyerId then
			notify('Selecciona un comprador válido.', 'error')
			return nil
		end
		return buyerId
	end

	return nearby[1].serverId
end

RegisterCommand(Config.Command, function()
	if not isAllowedJob(playerJob()) then
		notify('No tienes permisos para usar este comando.', 'error')
		return
	end
	if currentContractId then
		notify('Ya tienes un contrato en curso.', 'error')
		return
	end

	local vehicle = getVehicleData()
	if not vehicle then
		notify('Apunta o súbete al vehículo que se venderá.', 'error')
		return
	end
	if isVehicleBlacklisted(vehicle.model) then
		notify('Este vehículo no está permitido para compraventa.', 'error')
		return
	end

	local sellerId, buyerId = selectParticipants()
	if not sellerId or not buyerId then return end

	TriggerServerEvent('radahn_contract:start', sellerId, buyerId, vehicle)
end, false)

RegisterCommand(Config.CompanyBuyCommand or 'comprarveh', function()
	if not isAllowedJob(playerJob()) then
		notify('No tienes permisos para usar este comando.', 'error')
		return
	end
	if currentContractId then
		notify('Ya tienes un contrato en curso.', 'error')
		return
	end

	local vehicle = getVehicleData()
	if not vehicle then
		notify('Apunta o súbete al vehículo que comprarás.', 'error')
		return
	end
	if isVehicleBlacklisted(vehicle.model) then
		notify('Este vehículo no está permitido para compraventa.', 'error')
		return
	end

	local sellerId = selectSellerOnly()
	if not sellerId then return end

	TriggerServerEvent('radahn_contract:startBuyback', sellerId, vehicle)
end, false)

RegisterCommand(Config.CompanySellCommand or 'venderveh', function()
	if not isAllowedJob(playerJob()) then
		notify('No tienes permisos para usar este comando.', 'error')
		return
	end
	if currentContractId then
		notify('Ya tienes un contrato en curso.', 'error')
		return
	end

	local vehicle = getVehicleData()
	if not vehicle then
		notify('Apunta o súbete al vehículo que venderás como empresa.', 'error')
		return
	end
	if isVehicleBlacklisted(vehicle.model) then
		notify('Este vehículo no está permitido para compraventa.', 'error')
		return
	end

	local buyerId = selectBuyerOnly()
	if not buyerId then return end

	TriggerServerEvent('radahn_contract:startCompanySale', buyerId, vehicle)
end, false)

-- Confirmaciones de vendedor/comprador
RegisterNetEvent('radahn_contract:confirm', function(payload)
	local text
	if payload.step == 'seller' then
		text = '¿Aceptas iniciar una compraventa como vendedor?'
	else
		text = '¿Aceptas iniciar una compraventa como comprador?'
	end

	local accepted = false
	if lib and lib.alertDialog then
		local result = lib.alertDialog({
			header = 'Compraventa',
			content = text,
			centered = true,
			cancel = true
		})
		accepted = result == 'confirm'
	else
		accepted = true
	end

	TriggerServerEvent('radahn_contract:confirmResponse', payload.id, accepted)
end)

-- Abrir NUI
RegisterNetEvent('radahn_contract:open', function(role, contractData)
	currentContractId = contractData.id
	SetNuiFocus(true, true)
	SendNUIMessage({ action = 'openContract', role = role, contractData = contractData })
end)

-- Actualizar NUI
RegisterNetEvent('radahn_contract:update', function(contractData)
	currentContractId = contractData.id
	SendNUIMessage({ action = 'updateContract', contractData = contractData })
end)

RegisterNetEvent('radahn_contract:giveKeys', function(netId)
	if not Config.GiveKeys or not netId then return end
	local veh = NetToVeh(netId)
	if veh == 0 then veh = NetworkGetEntityFromNetworkId(netId) end
	if veh ~= 0 and DoesEntityExist(veh) then
		Config.GiveKeys(veh)
	end
end)

-- Cerrar NUI desde server
RegisterNetEvent('radahn_contract:close', function()
	currentContractId = nil
	SetNuiFocus(false, false)
	SendNUIMessage({ action = 'closeUI' })
end)

RegisterNUICallback('closeUI', function(_, cb)
	currentContractId = nil
	SetNuiFocus(false, false)
	cb({})
end)

RegisterNUICallback('createContract', function(data, cb)
	data.contractId = data.contractId or currentContractId
	TriggerServerEvent('radahn_contract:createContract', data)
	cb({})
end)

RegisterNUICallback('signContract', function(data, cb)
	data.contractId = data.contractId or currentContractId
	TriggerServerEvent('radahn_contract:signContract', data)
	cb({})
end)

RegisterNUICallback('executeContract', function(data, cb)
	data.contractId = data.contractId or currentContractId
	TriggerServerEvent('radahn_contract:executeContract', data)
	cb({})
end)

RegisterNUICallback('rejectContract', function(data, cb)
	data.contractId = data.contractId or currentContractId
	TriggerServerEvent('radahn_contract:rejectContract', data)
	cb({})
end)
