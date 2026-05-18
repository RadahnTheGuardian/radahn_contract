local ESX = exports['es_extended']:getSharedObject()
local points = {}
local markerCfg = Config.GarageMarker or {}

local function notify(msg, ntype)
	if lib and lib.notify then
		lib.notify({ title = 'Garaje', description = msg, type = Config.NotifyType[ntype or 'info'] or 'inform' })
	else
		print(('[radahn_contract] %s'):format(msg))
	end
end

local function trimPlate(plate)
	return (plate or ''):gsub('%s+', '')
end

local function isAllowedJob(job)
	return job and Config.AllowedJobs[job] ~= nil
end

local function playerJob()
	local xPlayer = ESX.GetPlayerData() or {}
	return xPlayer.job and xPlayer.job.name or nil
end

local function ensureEnabled()
	if not Config.GarageEnabled then
		notify('Garaje desactivado en la configuración.', 'error')
		return false
	end
	return true
end

local function getGarage(job)
	return Config.Garages and Config.Garages[job]
end

local function vec3From(any)
	if type(any) == 'vector3' then return any end
	if type(any) == 'vector4' then return vector3(any.x, any.y, any.z) end
	if type(any) == 'table' then return vector3(any.x or any[1], any.y or any[2], any.z or any[3]) end
	return vector3(0.0, 0.0, 0.0)
end

local function inRange(coords, dist)
	local ped = PlayerPedId()
	local p = GetEntityCoords(ped)
	local v = vec3From(coords)
	return #(p - v) <= dist
end

local function loadModel(model)
	if not model or model == 0 then return false end
	if type(model) == 'string' then model = joaat(model) end
	if not IsModelInCdimage(model) or not IsModelAVehicle(model) then return false end
	RequestModel(model)
	while not HasModelLoaded(model) do Wait(10) end
	return true, model
end

local function setVehicleProps(vehicle, props)
	if ESX and ESX.Game and ESX.Game.SetVehicleProperties then
		ESX.Game.SetVehicleProperties(vehicle, props)
	else
		if props.plate then SetVehicleNumberPlateText(vehicle, props.plate) end
	end
end

local function deleteVehicleSafe(veh)
	if not veh or veh == 0 or not DoesEntityExist(veh) then return end
	local ped = PlayerPedId()
	if GetPedInVehicleSeat(veh, -1) == ped then
		TaskLeaveVehicle(ped, veh, 16)
		Wait(400)
	end
	SetVehicleEngineOn(veh, false, true, true)
	SetEntityAsMissionEntity(veh, true, true)
	NetworkRequestControlOfEntity(veh)
	for _ = 1, 25 do
		if NetworkHasControlOfEntity(veh) then break end
		NetworkRequestControlOfEntity(veh)
		Wait(0)
	end
	if ESX and ESX.Game and ESX.Game.DeleteVehicle then
		ESX.Game.DeleteVehicle(veh)
	else
		DeleteVehicle(veh)
	end
	if DoesEntityExist(veh) then
		DeleteVehicle(veh)
	end
end

local function spawnFromGarage(data, garage)
	local spawn = garage.spawn or garage.coords
	local sp = vec3From(spawn)
	local model = data.model or data.hash or (data.vehicle and data.vehicle.model)
	local ok, mdl = loadModel(model)
	if not ok then
		notify('No se pudo cargar el modelo del vehículo.', 'error')
		return
	end
	local heading = spawn.w or spawn.h or spawn.heading or 0.0
	local veh = CreateVehicle(mdl, sp.x, sp.y, sp.z, heading, true, false)
	if veh ~= 0 then
		setVehicleProps(veh, data)
		SetVehicleOnGroundProperly(veh)
		SetVehicleEngineOn(veh, false, true, true)
		SetVehicleDirtLevel(veh, 0.0)
		SetVehicleHasBeenOwnedByPlayer(veh, true)
		if Config.GiveKeys then Config.GiveKeys(veh) end
		notify('Vehículo retirado del garaje.', 'success')
	else
		notify('No se pudo crear el vehículo.', 'error')
	end
	SetModelAsNoLongerNeeded(mdl)
end

local function openGarage(jobOverride, garageOverride)
	if not ensureEnabled() then return end
	local job = jobOverride or playerJob()
	if not isAllowedJob(job) then
		notify('No tienes acceso al garaje de empresa.', 'error')
		return
	end

	local garage = garageOverride or getGarage(job)
	if not garage then
		notify('No hay garaje configurado para tu facción.', 'error')
		return
	end

	local dist = Config.GarageInteractDist or 5.0
	if not inRange(garage.coords, dist) then
		notify('Debes estar en el garaje de la empresa.', 'error')
		return
	end

	local ped = PlayerPedId()
	if IsPedInAnyVehicle(ped, false) then
		local veh = GetVehiclePedIsIn(ped, false)
		if GetPedInVehicleSeat(veh, -1) ~= ped then
			notify('Debes ser el conductor para guardar el vehículo.', 'error')
			return
		end
		local plate = trimPlate(GetVehicleNumberPlateText(veh))
		local props = (ESX.Game and ESX.Game.GetVehicleProperties) and ESX.Game.GetVehicleProperties(veh) or { plate = plate }
		local display = props.model and GetDisplayNameFromVehicleModel(props.model)
		local label = display and GetLabelText(display)
		if label and label ~= 'NULL' then
			props.modelLabel = label
		elseif display then
			props.modelLabel = display
		end
		local ok = lib and lib.callback and lib.callback.await('radahn_contract:garageStore', false, plate, props)
		if ok then
			notify('Vehículo guardado en el garaje.', 'success')
			deleteVehicleSafe(veh)
		else
			notify('No se pudo guardar (¿pertenece a la empresa?).', 'error')
		end
		return
	end

	local vehicles = lib and lib.callback and lib.callback.await('radahn_contract:getJobVehicles', false) or {}
	if not vehicles or #vehicles == 0 then
		notify('No hay vehículos disponibles en el garaje.', 'error')
		return
	end

	local options = {}
	for _, v in ipairs(vehicles) do
		options[#options + 1] = { label = ('%s [%s]'):format(v.label, v.plate), value = v.plate }
	end

	local result = lib.inputDialog('Garaje empresa', {
		{ type = 'select', label = 'Vehículo', options = options }
	})
	if not result then return end
	local plate = result[1]
	if not plate then return end

	local data = lib.callback.await('radahn_contract:garageTakeOut', false, plate)
	if not data then
		notify('No se pudo retirar el vehículo.', 'error')
		return
	end

	spawnFromGarage(data, garage)
end

RegisterCommand(Config.GarageCommand or 'garajeventa', function()
	openGarage()
end, false)

local function createGaragePoints()
	if not Config.GarageEnabled or not Config.Garages then return end
	for job, garage in pairs(Config.Garages) do
		local coords = vec3From(garage.coords)
		local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
		SetBlipSprite(blip, 225)
		SetBlipScale(blip, 0.8)
		SetBlipColour(blip, 3)
		SetBlipAsShortRange(blip, true)
		BeginTextCommandSetBlipName('STRING')
		AddTextComponentString('Garaje Venta')
		EndTextCommandSetBlipName(blip)

		local point = lib.points.new({
			coords = coords,
			distance = (Config.GarageInteractDist or 5.0) + 3.0,
			onEnter = function()
				if playerJob() == job then
					lib.showTextUI('[E] Garaje de empresa')
				end
			end,
			onExit = function()
				lib.hideTextUI()
			end,
			nearby = function(self)
				if markerCfg.enabled and self.currentDistance <= (markerCfg.drawDist or 30.0) then
					DrawMarker(
						markerCfg.type or 36,
						coords.x, coords.y, coords.z + (markerCfg.zOffset or 0.0),
						0.0, 0.0, 0.0,
						0.0, 0.0, 0.0,
						(markerCfg.scale and markerCfg.scale.x) or 1.5,
						(markerCfg.scale and markerCfg.scale.y) or 1.5,
						(markerCfg.scale and markerCfg.scale.z) or 0.5,
						(markerCfg.color and markerCfg.color.r) or 0,
						(markerCfg.color and markerCfg.color.g) or 153,
						(markerCfg.color and markerCfg.color.b) or 255,
						(markerCfg.color and markerCfg.color.a) or 140,
						false, false, 2, false, nil, nil, false
					)
				end
				if self.currentDistance <= (Config.GarageInteractDist or 5.0) and IsControlJustPressed(0, 38) then
					openGarage(job, garage)
				end
			end
		})
		points[#points + 1] = point
	end
end

createGaragePoints()
