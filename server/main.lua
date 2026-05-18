local ESX = exports['es_extended']:getSharedObject()

local Contracts = {}
local nextId = 1
local CONTRACT_TYPES = {
	sale = 'sale',
	buyback = 'buyback',
	company_sale = 'company_sale'
}

local function isAllowedJob(job)
	return job and Config.AllowedJobs[job] ~= nil
end

local function toHash(entry)
	if type(entry) == 'number' then return entry end
	if type(entry) == 'string' then return GetHashKey(entry) end
	return nil
end

local function normalizeModel(model)
	if type(model) == 'string' then
		return GetHashKey(model)
	end
	if type(model) == 'number' then
		return model
	end
	return nil
end

local function isVehicleBlacklisted(model)
	local list = Config.BlacklistedVehicles
	if not list or #list == 0 then return false end
	model = normalizeModel(model)
	if not model or model == 0 then return false end
	for _, entry in ipairs(list) do
		local h = toHash(entry)
		if h and h == model then
			return true
		end
	end
	return false
end

local function debugLog(msg)
	if Config.DebugLogs then
		print(('[radahn_contract] %s'):format(msg))
	end
end

local function notify(target, msg, ntype)
	TriggerClientEvent('ox_lib:notify', target, {
		title = 'Compraventa',
		description = msg,
		type = Config.NotifyType[ntype or 'info'] or 'inform'
	})
end

local function closeUi(contract)
	TriggerClientEvent('radahn_contract:close', contract.seller)
	TriggerClientEvent('radahn_contract:close', contract.buyer)
	TriggerClientEvent('radahn_contract:close', contract.intermediary)
end

local function cancelContract(contract, reason)
	if not contract or contract.status == 'cancelled' or contract.status == 'executed' then return end
	contract.status = 'cancelled'
	debugLog(('Contrato %d cancelado: %s'):format(contract.id, reason or ''))
	notify(contract.seller, ('Contrato cancelado: %s'):format(reason or ''), 'error')
	notify(contract.buyer, ('Contrato cancelado: %s'):format(reason or ''), 'error')
	notify(contract.intermediary, ('Contrato cancelado: %s'):format(reason or ''), 'error')
	sendUpdate(contract)
	closeUi(contract)
	SetTimeout(1500, function()
		Contracts[contract.id] = nil
	end)
end

local function jobCfg(xPlayer)
	if not xPlayer or not xPlayer.job then return nil end
	return Config.AllowedJobs[xPlayer.job.name]
end

local function moneyBalance(xPlayer, account)
	if not xPlayer then return 0 end
	if xPlayer.getAccount then
		local acc = xPlayer.getAccount(account)
		if acc and acc.money then return acc.money end
	end
	if account == 'money' and xPlayer.getMoney then return xPlayer.getMoney() end
	return 0
end

local function debugBalances(tag, xPlayer)
	if not Config.DebugLogs or not xPlayer then return end
	local id = (xPlayer.source or 0)
	local identifier = (xPlayer.getIdentifier and xPlayer:getIdentifier()) or xPlayer.identifier or 'n/a'
	local bank = moneyBalance(xPlayer, 'bank')
	local money = moneyBalance(xPlayer, 'money')
	debugLog(('%s [src %s | %s] bank=%d money=%d'):format(tag, tostring(id), tostring(identifier), bank, money))
end

local function addMoney(xPlayer, account, amount)
	if not xPlayer or not amount or amount <= 0 then return end
	if account == 'money' and xPlayer.addMoney then return xPlayer.addMoney(amount) end
	if xPlayer.addAccountMoney then xPlayer.addAccountMoney(account, amount) end
end

local function removeMoney(xPlayer, account, amount)
	if not xPlayer or not amount or amount <= 0 then return end
	if account == 'money' and xPlayer.removeMoney then return xPlayer.removeMoney(amount) end
	if xPlayer.removeAccountMoney then xPlayer.removeAccountMoney(account, amount) end
end

local function serializeContract(contract)
	return {
		id = contract.id,
		type = contract.type,
		sellerID = contract.sellerLabel,
		buyerID = contract.buyerLabel,
		vehicle = contract.vehicle,
		make = contract.make,
		plate = contract.plate,
		price = contract.price,
		commission = contract.commission,
		commissionRate = contract.commissionRate,
		sellerName = contract.sellerSignature,
		buyerName = contract.buyerSignature,
		date = contract.date,
		status = contract.status
	}
end

local function sendUpdate(contract)
	local data = serializeContract(contract)
	TriggerClientEvent('radahn_contract:update', contract.seller, data)
	TriggerClientEvent('radahn_contract:update', contract.buyer, data)
	TriggerClientEvent('radahn_contract:update', contract.intermediary, data)
end

local function openFor(target, role, contract)
	TriggerClientEvent('radahn_contract:open', target, role, serializeContract(contract))
end

local function startMonitor(contract)
	CreateThread(function()
		while Contracts[contract.id] and contract.status ~= 'executed' and contract.status ~= 'cancelled' do
			local sellerPed = GetPlayerPed(contract.seller)
			local buyerPed = GetPlayerPed(contract.buyer)
			local interPed = GetPlayerPed(contract.intermediary)

			if sellerPed == 0 or buyerPed == 0 or interPed == 0 then
				cancelContract(contract, 'Un participante se desconectó')
				return
			end

			local function isDead(ped)
				return (GetEntityHealth(ped) or 0) <= 0
			end

			if isDead(sellerPed) or isDead(buyerPed) or isDead(interPed) then
				cancelContract(contract, 'Un participante murió')
				return
			end

			local maxDist = Config.MaxSeparation or 30.0
			local sCoords = GetEntityCoords(sellerPed)
			local bCoords = GetEntityCoords(buyerPed)
			local iCoords = GetEntityCoords(interPed)

			local function far(a, b)
				return #(a - b) > maxDist
			end

			if far(sCoords, bCoords) or far(sCoords, iCoords) or far(bCoords, iCoords) then
				cancelContract(contract, 'Un participante se alejó demasiado')
				return
			end

			Wait(Config.DistanceCheckInterval or 3000)
		end
	end)
end

local function cancelByPlayer(src, reason)
	for _, contract in pairs(Contracts) do
		if contract.seller == src or contract.buyer == src or contract.intermediary == src then
			cancelContract(contract, reason)
		end
	end
end

lib.callback.register('radahn_contract:getNames', function(_, ids)
	local result = {}
	if not ids then return result end
	for _, id in ipairs(ids) do
		local xP = ESX.GetPlayerFromId(id)
		if xP then
			local nm = (xP.getName and xP:getName()) or GetPlayerName(id) or ('ID ' .. id)
			result[id] = nm
		end
	end
	return result
end)

-- Garage: listar vehículos de empresa disponibles (stored)
lib.callback.register('radahn_contract:getJobVehicles', function(source)
	if not Config.GarageEnabled then return {} end
	local xP = ESX.GetPlayerFromId(source)
	if not xP or not isAllowedJob(xP.job and xP.job.name) then return {} end
	local jobName = xP.job.name
	local rows = MySQL.query.await('SELECT plate, vehicle FROM owned_vehicles WHERE job = ? AND owner = ? AND (stored IS NULL OR stored = 1)', { jobName, jobName })
	local list = {}
	for _, row in ipairs(rows or {}) do
		local props = {}
		if row.vehicle then
			local ok, decoded = pcall(json.decode, row.vehicle)
			if ok and decoded then props = decoded end
		end
		local label = row.plate
		if props.modelLabel then
			label = props.modelLabel
		elseif props.model then
			label = tostring(props.model)
		elseif props.name then
			label = props.name
		end
		list[#list + 1] = {
			plate = row.plate,
			label = label or row.plate
		}
	end
	return list
end)

-- Garage: sacar vehículo de empresa
lib.callback.register('radahn_contract:garageTakeOut', function(source, plate)
	if not Config.GarageEnabled or not plate then return nil end
	local xP = ESX.GetPlayerFromId(source)
	if not xP or not isAllowedJob(xP.job and xP.job.name) then return nil end
	local jobName = xP.job.name
	plate = plate:gsub('%s+', ''):upper()
	local row = MySQL.single.await('SELECT plate, vehicle, stored FROM owned_vehicles WHERE plate = ? AND job = ? AND owner = ?', { plate, jobName, jobName })
	if not row or (row.stored ~= nil and row.stored ~= 1) then return nil end
	MySQL.update.await('UPDATE owned_vehicles SET stored = 0 WHERE plate = ? AND job = ? AND owner = ?', { plate, jobName, jobName })
	local props = {}
	if row.vehicle then
		local ok, decoded = pcall(json.decode, row.vehicle)
		if ok and decoded then props = decoded end
	end
	props.plate = row.plate
	return props
end)

-- Garage: guardar vehículo de empresa
lib.callback.register('radahn_contract:garageStore', function(source, plate, props)
	if not Config.GarageEnabled or not plate then return false end
	local xP = ESX.GetPlayerFromId(source)
	if not xP or not isAllowedJob(xP.job and xP.job.name) then return false end
	local jobName = xP.job.name
	plate = plate:gsub('%s+', ''):upper()

	local updated
	if props then
		props.plate = plate
		local payload = json.encode(props)
		updated = MySQL.update.await('UPDATE owned_vehicles SET vehicle = ?, stored = 1 WHERE plate = ? AND job = ? AND owner = ?', { payload, plate, jobName, jobName })
	else
		updated = MySQL.update.await('UPDATE owned_vehicles SET stored = 1 WHERE plate = ? AND job = ? AND owner = ?', { plate, jobName, jobName })
	end

	return updated and updated > 0
end)

local function getSocietyAccount(name)
	if not name then return nil end
	local found
	TriggerEvent('esx_addonaccount:getSharedAccount', name, function(acc)
		found = acc
	end)
	return found
end

local function removeSocietyMoney(name, amount)
	local acc = getSocietyAccount(name)
	if not acc or not amount or amount <= 0 then return false end
	if (acc.money or 0) < amount then return false end
	acc.removeMoney(amount)
	return true
end

AddEventHandler('playerDropped', function()
	cancelByPlayer(source, 'Un participante se desconectó')
end)

AddEventHandler('baseevents:onPlayerDied', function()
	cancelByPlayer(source, 'Un participante murió')
end)

AddEventHandler('baseevents:onPlayerKilled', function()
	cancelByPlayer(source, 'Un participante murió')
end)

RegisterNetEvent('radahn_contract:start', function(sellerId, buyerId, vehicle)
	local src = source
	local xInter = ESX.GetPlayerFromId(src)
	local interJob = jobCfg(xInter)
	if not interJob then
		notify(src, 'No tienes permisos para iniciar una compraventa.', 'error')
		return
	end

	if not sellerId or not buyerId or (sellerId == buyerId and not Config.DebugAllowSamePlayer) then
		notify(src, 'Selecciona vendedor y comprador distintos.', 'error')
		return
	end

	local xSeller = ESX.GetPlayerFromId(sellerId)
	local xBuyer = ESX.GetPlayerFromId(buyerId)

	if not xSeller or not xBuyer then
		notify(src, 'Alguno de los jugadores ya no está disponible.', 'error')
		return
	end

	local sellerIdentifier = (xSeller.getIdentifier and xSeller:getIdentifier()) or xSeller.identifier
	local plate = vehicle and vehicle.plate or ''
	plate = (plate or ''):gsub('%s+', ''):upper()
	if plate == '' then
		notify(src, 'El vehículo no tiene matrícula válida.', 'error')
		return
	end

	local row = MySQL.single.await('SELECT owner, vehicle FROM owned_vehicles WHERE plate = ?', { plate })
	if not row or not row.owner then
		notify(src, 'El vehículo no está registrado en owned_vehicles.', 'error')
		return
	end

	if row.owner ~= sellerIdentifier then
		notify(src, 'El vehículo no pertenece al vendedor.', 'error')
		notify(sellerId, 'No eres el propietario de este vehículo.', 'error')
		return
	end

	local modelFromDb
	if row.vehicle then
		local ok, props = pcall(json.decode, row.vehicle)
		if ok and props then
			modelFromDb = props.model or props.hash
		end
	end
	local modelToCheck = normalizeModel(modelFromDb) or normalizeModel(vehicle and vehicle.model)
	if isVehicleBlacklisted(modelToCheck) then
		notify(src, 'Este vehículo está bloqueado para compraventa.', 'error')
		notify(sellerId, 'Este vehículo está bloqueado para compraventa.', 'error')
		return
	end

	local sellerLabel = (xSeller.getName and xSeller:getName()) or GetPlayerName(sellerId) or ('ID ' .. sellerId)
	local buyerLabel = (xBuyer.getName and xBuyer:getName()) or GetPlayerName(buyerId) or ('ID ' .. buyerId)
	sellerLabel = ('%s (ID %d)'):format(sellerLabel, sellerId)
	buyerLabel = ('%s (ID %d)'):format(buyerLabel, buyerId)

	local id = nextId
	nextId = nextId + 1

	Contracts[id] = {
		id = id,
		type = CONTRACT_TYPES.sale,
		intermediary = src,
		seller = sellerId,
		buyer = buyerId,
		vehicleNetId = vehicle and vehicle.netId or nil,
		jobSociety = interJob.society,
		sellerLabel = sellerLabel,
		buyerLabel = buyerLabel,
		vehicle = vehicle and vehicle.vehicle or '---',
		make = vehicle and vehicle.make or vehicle and vehicle.vehicle or '---',
		plate = vehicle and vehicle.plate or '---',
		price = 0,
		commission = 0,
		commissionRate = Config.RetainedPercent,
		sellerSignature = nil,
		buyerSignature = nil,
		status = 'awaiting_seller',
		date = os.date('%d/%m/%Y')
	}

	notify(src, 'Solicitud enviada al vendedor.', 'info')
	TriggerClientEvent('radahn_contract:confirm', sellerId, { id = id, step = 'seller' })
	debugLog(('Contrato %d iniciado por %d. Seller %s, Buyer %s, Veh %s / %s [%s]'):format(id, src, sellerLabel, buyerLabel, Contracts[id].make, Contracts[id].vehicle, Contracts[id].plate))
	startMonitor(Contracts[id])

	-- Limpieza por timeout
	SetTimeout(Config.ConfirmTimeout, function()
		local c = Contracts[id]
		if c and (c.status == 'awaiting_seller' or c.status == 'awaiting_buyer') then
			Contracts[id] = nil
			notify(src, 'Proceso cancelado por falta de respuesta.', 'error')
		end
	end)
end)

RegisterNetEvent('radahn_contract:startBuyback', function(sellerId, vehicle)
	local src = source
	local xInter = ESX.GetPlayerFromId(src)
	local interJob = jobCfg(xInter)
	if not interJob then
		notify(src, 'No tienes permisos para comprar vehículos como empresa.', 'error')
		return
	end

	if not sellerId then
		notify(src, 'Selecciona un vendedor válido.', 'error')
		return
	end

	local xSeller = ESX.GetPlayerFromId(sellerId)
	if not xSeller then
		notify(src, 'El vendedor ya no está disponible.', 'error')
		return
	end

	local sellerIdentifier = (xSeller.getIdentifier and xSeller:getIdentifier()) or xSeller.identifier
	local plate = vehicle and vehicle.plate or ''
	plate = (plate or ''):gsub('%s+', ''):upper()
	if plate == '' then
		notify(src, 'El vehículo no tiene matrícula válida.', 'error')
		return
	end

	local row = MySQL.single.await('SELECT owner, vehicle FROM owned_vehicles WHERE plate = ?', { plate })
	if not row or not row.owner then
		notify(src, 'El vehículo no está registrado en owned_vehicles.', 'error')
		return
	end

	if row.owner ~= sellerIdentifier then
		notify(src, 'El vehículo no pertenece al vendedor.', 'error')
		notify(sellerId, 'No eres el propietario de este vehículo.', 'error')
		return
	end

	local modelFromDb
	if row.vehicle then
		local ok, props = pcall(json.decode, row.vehicle)
		if ok and props then
			modelFromDb = props.model or props.hash
		end
	end
	local modelToCheck = normalizeModel(modelFromDb) or normalizeModel(vehicle and vehicle.model)
	if isVehicleBlacklisted(modelToCheck) then
		notify(src, 'Este vehículo está bloqueado para compraventa.', 'error')
		notify(sellerId, 'Este vehículo está bloqueado para compraventa.', 'error')
		return
	end

	local sellerLabel = (xSeller.getName and xSeller:getName()) or GetPlayerName(sellerId) or ('ID ' .. sellerId)
	sellerLabel = ('%s (ID %d)'):format(sellerLabel, sellerId)
	local buyerLabel = ('Empresa: %s'):format(xInter.job.name)

	local id = nextId
	nextId = nextId + 1

	Contracts[id] = {
		id = id,
		type = CONTRACT_TYPES.buyback,
		intermediary = src,
		seller = sellerId,
		buyer = src, -- firma como representante
		vehicleNetId = vehicle and vehicle.netId or nil,
		jobSociety = interJob.society,
		jobName = xInter.job.name,
		sellerLabel = sellerLabel,
		buyerLabel = buyerLabel,
		vehicle = vehicle and vehicle.vehicle or '---',
		make = vehicle and vehicle.make or vehicle and vehicle.vehicle or '---',
		plate = vehicle and vehicle.plate or '---',
		price = 0,
		commission = 0,
		commissionRate = Config.RetainedPercent,
		sellerSignature = nil,
		buyerSignature = nil,
		status = 'awaiting_seller',
		date = os.date('%d/%m/%Y')
	}

	notify(src, 'Solicitud enviada al vendedor.', 'info')
	TriggerClientEvent('radahn_contract:confirm', sellerId, { id = id, step = 'seller' })
	debugLog(('Buyback %d iniciado por %d. Seller %s, Empresa %s, Veh %s / %s [%s]'):format(id, src, sellerLabel, buyerLabel, Contracts[id].make, Contracts[id].vehicle, Contracts[id].plate))
	startMonitor(Contracts[id])

	SetTimeout(Config.ConfirmTimeout, function()
		local c = Contracts[id]
		if c and c.status == 'awaiting_seller' then
			Contracts[id] = nil
			notify(src, 'Proceso cancelado por falta de respuesta.', 'error')
		end
	end)
end)

RegisterNetEvent('radahn_contract:startCompanySale', function(buyerId, vehicle)
	local src = source
	local xInter = ESX.GetPlayerFromId(src)
	local interJob = jobCfg(xInter)
	if not interJob then
		notify(src, 'No tienes permisos para vender vehículos como empresa.', 'error')
		return
	end

	if not buyerId then
		notify(src, 'Selecciona un comprador válido.', 'error')
		return
	end

	local xBuyer = ESX.GetPlayerFromId(buyerId)
	if not xBuyer then
		notify(src, 'El comprador ya no está disponible.', 'error')
		return
	end

	local plate = vehicle and vehicle.plate or ''
	plate = (plate or ''):gsub('%s+', ''):upper()
	if plate == '' then
		notify(src, 'El vehículo no tiene matrícula válida.', 'error')
		return
	end

	local ownerRow = MySQL.single.await('SELECT owner, job, vehicle FROM owned_vehicles WHERE plate = ?', { plate })
	if not ownerRow then
		notify(src, 'El vehículo no está registrado en owned_vehicles.', 'error')
		return
	end

	local jobName = xInter.job.name
	if ownerRow.owner ~= jobName and ownerRow.job ~= jobName then
		notify(src, 'El vehículo no pertenece a la empresa.', 'error')
		return
	end

	local modelFromDb
	if ownerRow.vehicle then
		local ok, props = pcall(json.decode, ownerRow.vehicle)
		if ok and props then
			modelFromDb = props.model or props.hash
		end
	end
	local modelToCheck = normalizeModel(modelFromDb) or normalizeModel(vehicle and vehicle.model)
	if isVehicleBlacklisted(modelToCheck) then
		notify(src, 'Este vehículo está bloqueado para compraventa.', 'error')
		notify(buyerId, 'Este vehículo está bloqueado para compraventa.', 'error')
		return
	end

	local sellerLabel = ('Empresa: %s'):format(jobName)
	local buyerLabel = (xBuyer.getName and xBuyer:getName()) or GetPlayerName(buyerId) or ('ID ' .. buyerId)
	buyerLabel = ('%s (ID %d)'):format(buyerLabel, buyerId)

	local id = nextId
	nextId = nextId + 1

	Contracts[id] = {
		id = id,
		type = CONTRACT_TYPES.company_sale,
		intermediary = src,
		seller = src,
		buyer = buyerId,
		vehicleNetId = vehicle and vehicle.netId or nil,
		jobSociety = interJob.society,
		jobName = jobName,
		sellerLabel = sellerLabel,
		buyerLabel = buyerLabel,
		vehicle = vehicle and vehicle.vehicle or '---',
		make = vehicle and vehicle.make or vehicle and vehicle.vehicle or '---',
		plate = vehicle and vehicle.plate or '---',
		price = 0,
		commission = 0,
		commissionRate = Config.RetainedPercent,
		sellerSignature = nil,
		buyerSignature = nil,
		status = 'awaiting_buyer',
		date = os.date('%d/%m/%Y')
	}

	notify(src, 'Solicitud enviada al comprador.', 'info')
	TriggerClientEvent('radahn_contract:confirm', buyerId, { id = id, step = 'buyer' })
	debugLog(('Company sale %d iniciado por %d. Empresa %s, Buyer %s, Veh %s / %s [%s]'):format(id, src, sellerLabel, buyerLabel, Contracts[id].make, Contracts[id].vehicle, Contracts[id].plate))
	startMonitor(Contracts[id])

	SetTimeout(Config.ConfirmTimeout, function()
		local c = Contracts[id]
		if c and c.status == 'awaiting_buyer' then
			Contracts[id] = nil
			notify(src, 'Proceso cancelado por falta de respuesta.', 'error')
		end
	end)
end)

RegisterNetEvent('radahn_contract:confirmResponse', function(id, accepted)
	local src = source
	local contract = Contracts[id]
	if not contract then return end

	if contract.status == 'awaiting_seller' and src == contract.seller then
		if not accepted then
			notify(contract.intermediary, 'El vendedor rechazó la compraventa.', 'error')
			notify(contract.buyer, 'El vendedor rechazó la compraventa.', 'error')
			Contracts[id] = nil
			return
		end
		if contract.type == CONTRACT_TYPES.buyback then
			contract.status = 'draft'
			notify(contract.intermediary, 'Vendedor aceptó. Fija precio y firma.', 'info')
			openFor(contract.seller, 'seller', contract)
		else
			contract.status = 'awaiting_buyer'
			notify(contract.intermediary, 'Vendedor aceptó, solicitando al comprador.', 'info')
			TriggerClientEvent('radahn_contract:confirm', contract.buyer, { id = id, step = 'buyer' })
		end
		return
	end

	if contract.status == 'awaiting_buyer' and src == contract.buyer then
		if not accepted then
			notify(contract.intermediary, 'El comprador rechazó la compraventa.', 'error')
			notify(contract.seller, 'El comprador rechazó la compraventa.', 'error')
			Contracts[id] = nil
			return
		end
		contract.status = 'draft'
		notify(contract.intermediary, 'Comprador aceptó. El vendedor fija precio y firma.', 'info')
		openFor(contract.seller, 'seller', contract)
		return
	end
end)

RegisterNetEvent('radahn_contract:createContract', function(data)
	local src = source
	local id = data.contractId
	local contract = Contracts[id]
	if not contract or src ~= contract.seller then return end
	if contract.status ~= 'draft' then return end

	local price = tonumber(data.price)
	if not price or price <= 0 then
		notify(src, 'Precio inválido.', 'error')
		return
	end

	contract.price = math.floor(price)
	contract.commissionRate = Config.RetainedPercent
	contract.commission = math.floor(contract.price * contract.commissionRate)
	contract.status = 'pending_signatures'

	notify(contract.seller, 'Precio establecido, firma para continuar.', 'success')
	sendUpdate(contract)
end)

RegisterNetEvent('radahn_contract:signContract', function(data)
	local src = source
	local id = data.contractId
	local contract = Contracts[id]
	if not contract then return end
	if contract.status ~= 'pending_signatures' and contract.status ~= 'signed' then return end

	local signedName = tostring(data.signedName or '')
	if signedName == '' then
		notify(src, 'Debes escribir un nombre para firmar.', 'error')
		return
	end

	if src == contract.seller and not contract.sellerSignature then
		contract.sellerSignature = signedName
		notify(contract.seller, 'Has firmado como vendedor.', 'success')
		openFor(contract.buyer, 'buyer', contract)
		sendUpdate(contract)
		return
	end

	if src == contract.buyer and not contract.buyerSignature then
		contract.buyerSignature = signedName
		contract.status = 'signed'
		notify(contract.buyer, 'Has firmado como comprador.', 'success')
		openFor(contract.intermediary, 'intermediary', contract)
		sendUpdate(contract)
		return
	end
end)

RegisterNetEvent('radahn_contract:executeContract', function(data)
	local src = source
	local id = data.contractId
	local contract = Contracts[id]
	if not contract or src ~= contract.intermediary then return end

	if contract.status ~= 'signed' then
		notify(src, 'Aún faltan firmas.', 'error')
		return
	end

	local account = Config.PaymentAccount or 'bank'
	local price = contract.price

	-- Validamos fondos antes de sellar
	local xSeller = ESX.GetPlayerFromId(contract.seller)
	local xBuyer = ESX.GetPlayerFromId(contract.buyer)
	local xInter = ESX.GetPlayerFromId(contract.intermediary)
	if not xSeller or not xBuyer then
		notify(src, 'Algún participante se desconectó.', 'error')
		Contracts[id] = nil
		return
	end

	local payerOk
	if contract.type == CONTRACT_TYPES.buyback then
		local buybackSource = tostring(Config.BuybackPaymentSource or 'society')
		if buybackSource == 'society' then
			payerOk = removeSocietyMoney(contract.jobSociety, price)
			if not payerOk then
				notify(src, 'La sociedad no tiene fondos suficientes para comprar el vehículo.', 'error')
				return
			end
		elseif buybackSource == 'bank' or buybackSource == 'money' then
			if not xInter then
				notify(src, 'No se pudo validar los fondos del empleado.', 'error')
				return
			end
			local balanceInter = moneyBalance(xInter, buybackSource)
			payerOk = balanceInter >= price
			if not payerOk then
				notify(src, ('No tienes fondos suficientes en %s para comprar el vehículo.'):format(buybackSource), 'error')
				return
			end
			removeMoney(xInter, buybackSource, price)
		else
			notify(src, 'Config.BuybackPaymentSource inválido (usa: society | bank | money).', 'error')
			return
		end
	elseif contract.type == CONTRACT_TYPES.company_sale then
		local balanceBuyer = moneyBalance(xBuyer, account)
		payerOk = balanceBuyer >= price
		if not payerOk then
			notify(src, 'El comprador no tiene fondos suficientes.', 'error')
			notify(contract.buyer, 'No tienes fondos suficientes para esta compra.', 'error')
			return
		end
	else
		local balanceSeller = moneyBalance(xSeller, account)
		payerOk = balanceSeller >= price
		if not payerOk then
			notify(src, 'El vendedor no tiene fondos suficientes para cubrir la transferencia.', 'error')
			notify(contract.seller, 'No tienes fondos suficientes para esta transferencia.', 'error')
			return
		end
	end

	local retained = math.floor(price * contract.commissionRate)
	local managerCut = math.floor(retained * Config.ManagerCutPercent)
	local societyCut = retained - managerCut
	local sellerReceive = price - retained
	local sealDelay = Config.SealHoldMs or 3000

	debugLog(('Execute %d type=%s price=%d retained=%d managerCut=%d societyCut=%d sellerReceive=%d account=%s'):format(
		contract.id,
		tostring(contract.type),
		price,
		retained,
		managerCut,
		societyCut,
		sellerReceive,
		tostring(account)
	))

	-- Mostramos sello y damos tiempo a la animación antes de procesar pagos
	contract.status = 'executed'
	sendUpdate(contract)
	notify(contract.seller, 'Contrato sellado, procesando pago...', 'info')
	notify(contract.buyer, 'Contrato sellado, procesando pago...', 'info')
	notify(contract.intermediary, 'Contrato sellado, procesando pago...', 'info')

	SetTimeout(sealDelay, function()
		local c = Contracts[id]
		if not c or c.status ~= 'executed' then return end

		local sx = ESX.GetPlayerFromId(c.seller)
		local bx = ESX.GetPlayerFromId(c.buyer)
		local ix = ESX.GetPlayerFromId(c.intermediary)
		if not sx or not bx then
			closeUi(c)
			Contracts[id] = nil
			return
		end

		if c.type == CONTRACT_TYPES.buyback then
			addMoney(sx, account, sellerReceive)
			if managerCut > 0 and ix then addMoney(ix, account, managerCut) end
			debugLog(('Buyback %d pagos => vendedor %s +%d, gestor %s +%d, sociedad %s retiene %d'):format(
				c.id,
				sx.getIdentifier and sx:getIdentifier() or c.seller,
				sellerReceive,
				xInter and (xInter.getIdentifier and xInter:getIdentifier() or c.intermediary) or 'n/a',
				managerCut,
				c.jobSociety or 'n/a',
				societyCut
			))
		elseif c.type == CONTRACT_TYPES.company_sale then
			debugBalances(('CompanySale %d BEFORE buyer'):format(c.id), bx)
			debugBalances(('CompanySale %d BEFORE manager'):format(c.id), ix)
			removeMoney(bx, account, price)
			if managerCut > 0 and ix then addMoney(ix, account, managerCut) end
			debugBalances(('CompanySale %d AFTER buyer'):format(c.id), bx)
			debugBalances(('CompanySale %d AFTER manager'):format(c.id), ix)
			if c.jobSociety then
				TriggerEvent('esx_addonaccount:getSharedAccount', c.jobSociety, function(acc)
					if acc then
						acc.addMoney(price - managerCut)
						debugLog(('Company sale %d sociedad %s +%d, gestor +%d'):format(c.id, c.jobSociety, price - managerCut, managerCut))
					end
				end)
			end
		else
			removeMoney(sx, account, price)
			addMoney(bx, account, price)
			addMoney(sx, account, sellerReceive)
			if managerCut > 0 and ix then addMoney(ix, account, managerCut) end
			if societyCut > 0 and c.jobSociety then
				TriggerEvent('esx_addonaccount:getSharedAccount', c.jobSociety, function(acc)
					if acc then
						acc.addMoney(societyCut)
						debugLog(('Contrato %d sociedad %s +%d'):format(c.id, c.jobSociety, societyCut))
					else
						debugLog(('Contrato %d sin cuenta sociedad %s'):format(c.id, c.jobSociety))
					end
				end)
			end
			debugLog(('Contrato %d pagos => vendedor %s neto +%d, gestor %s +%d, sociedad %s +%d, retenido total %d'):format(
				c.id,
				sx.getIdentifier and sx:getIdentifier() or c.seller,
				sellerReceive,
				ix and (ix.getIdentifier and ix:getIdentifier() or c.intermediary) or 'n/a',
				managerCut,
				c.jobSociety or 'n/a',
				societyCut,
				retained
			))
		end

		local plate = (c.plate or ''):gsub('%s+', ''):upper()
		local newOwner
		if c.type == CONTRACT_TYPES.buyback then
			newOwner = c.jobName or (ix and ix.job and ix.job.name)
		elseif c.type == CONTRACT_TYPES.company_sale then
			newOwner = bx.getIdentifier and bx:getIdentifier() or bx.identifier or nil
		else
			newOwner = bx.getIdentifier and bx:getIdentifier() or bx.identifier or nil
		end
		if newOwner and plate ~= '' then
			if c.type == CONTRACT_TYPES.buyback then
				MySQL.update('UPDATE owned_vehicles SET owner = ?, job = ? WHERE plate = ?', { newOwner, newOwner, plate }, function(rows)
					if rows and rows > 0 then
						debugLog(('Buyback %d ownership actualizado: plate %s -> job %s'):format(c.id, plate, newOwner))
					else
						debugLog(('Buyback %d ownership no encontrado para plate %s'):format(c.id, plate))
					end
				end)
			else
				MySQL.update('UPDATE owned_vehicles SET owner = ?, job = NULL WHERE plate = ?', { newOwner, plate }, function(rows)
					if rows and rows > 0 then
						debugLog(('Contrato %d ownership actualizado: plate %s -> owner %s'):format(c.id, plate, newOwner))
					else
						debugLog(('Contrato %d ownership no encontrado para plate %s'):format(c.id, plate))
					end
				end)
			end
		else
			debugLog(('Contrato %d sin owner/plate válido para transferir'):format(c.id))
		end

		if c.vehicleNetId then
			local recipient = (c.type == CONTRACT_TYPES.buyback) and c.intermediary or c.buyer
			TriggerClientEvent('radahn_contract:giveKeys', recipient, c.vehicleNetId)
		end

		if c.type == CONTRACT_TYPES.buyback then
			notify(c.seller, 'La empresa compró tu vehículo, pago realizado.', 'success')
			notify(c.intermediary, 'Compra sellada y pagada para la empresa.', 'success')
		elseif c.type == CONTRACT_TYPES.company_sale then
			notify(c.buyer, 'Compra realizada con éxito.', 'success')
			notify(c.intermediary, 'Venta de empresa sellada y pagada a la sociedad.', 'success')
		else
			notify(c.seller, 'Venta ejecutada, recibiste el pago neto.', 'success')
			notify(c.buyer, 'Compra realizada con éxito.', 'success')
			notify(c.intermediary, 'Contrato sellado y pagado.', 'success')
		end

		closeUi(c)

		SetTimeout(3000, function()
			Contracts[id] = nil
		end)
	end)
end)

RegisterNetEvent('radahn_contract:rejectContract', function(data)
	local src = source
	local id = data.contractId
	local contract = Contracts[id]
	if not contract then return end
	if src ~= contract.intermediary and src ~= contract.seller then return end

	contract.status = 'cancelled'
	notify(contract.seller, 'Contrato cancelado.', 'error')
	notify(contract.buyer, 'Contrato cancelado.', 'error')
	notify(contract.intermediary, 'Contrato cancelado.', 'error')
	sendUpdate(contract)

	SetTimeout(1500, function()
		Contracts[id] = nil
	end)
end)
