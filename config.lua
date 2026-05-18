Config = {}

Config.AllowedJobs = {
	cardealer = { society = 'society_cardealer' },
}

-- Lista de vehículos NO permitidos para iniciar compraventas.
-- Acepta spawn names (string) o hashes (number).
Config.BlacklistedVehicles = {
	-- 'police',
	-- 'ambulance',
}

-- Comando para iniciar el flujo.
Config.Command = 'compraventa'

-- Comando para que la empresa (cardealer) compre vehículos a jugadores.
Config.CompanyBuyCommand = 'comprarveh'

-- Comando para que la empresa venda vehículos a jugadores.
Config.CompanySellCommand = 'venderveh'

-- Distancia máxima para seleccionar vendedor/comprador y vehículo.
Config.SelectionDistance = 5.0

-- Porcentaje retenido de la venta (ej. 0.10 = 10%).
Config.RetainedPercent = 0.10

-- Porcentaje de lo retenido que va para el gestor (ej. 0.50 = 50% de lo retenido).
Config.ManagerCutPercent = 0.50

-- Cuenta usada para pagos (bank | money u otra dependiendo de tu ESX).
Config.PaymentAccount = 'bank'

-- De dónde sale el dinero cuando la EMPRESA COMPRA un vehículo a un jugador
-- (comando Config.CompanyBuyCommand / evento radahn_contract:startBuyback):
--   - 'society' : de la sociedad del job (Config.AllowedJobs[job].society)
--   - 'bank'    : del banco del empleado (gestor/intermediario)
--   - 'money'   : del efectivo del empleado (gestor/intermediario)
-- Nota: Config.PaymentAccount se sigue usando como cuenta de cobro para pagos/recibos.
Config.BuybackPaymentSource = 'society'

-- Tiempo (ms) que dura el request de confirmación antes de caducar.
Config.ConfirmTimeout = 20000

-- Tiempo (ms) que el sello permanece visible antes de procesar pagos/cierre.
Config.SealHoldMs = 3000

-- Garaje de empresa para vehículos propiedad del job (requiere Config.GarageEnabled = true)
Config.GarageEnabled = true
Config.GarageCommand = 'garajeventa'
Config.GarageInteractDist = 2.0
Config.GarageMarker = {
	enabled = true,
	type = 1,
	scale = vector3(1.8, 1.8, 0.6),
	color = { r = 0, g = 153, b = 255, a = 140 },
	drawDist = 25.0,
	zOffset = -0.8
}
-- Coordenadas por job. Ajusta a tus puntos de garaje.
Config.Garages = {
	cardealer = {
		coords = vector3(-50.3255, -1116.5040, 26.2294),
		spawn = vector4(-53.6501, -1116.2231, 25.7908, 4.1848)
	}
}

-- Modo debug: permite que el mismo jugador sea vendedor y comprador (para pruebas con 1-2 jugadores).
Config.DebugAllowSamePlayer = false

-- Radio máximo (metros) entre participantes tras iniciar; si alguien se aleja más, se cancela.
Config.MaxSeparation = 30.0

-- Frecuencia del chequeo de distancia/vida (ms).
Config.DistanceCheckInterval = 3000

-- Logs en consola para depurar flujos y pagos.
Config.DebugLogs = true

-- Notificaciones sencillas a través de ox_lib (ajusta tipos si usas otro sistema).
Config.NotifyType = {
	info = 'inform',
	success = 'success',
	error = 'error'
}

-- Función cliente opcional para dar llaves al comprador tras la venta.
-- Recibe el entity del vehículo en el cliente.
Config.GiveKeys = function(vehicle)
	TriggerServerEvent("rr_keyfob:giveKey", vehicle)
end
