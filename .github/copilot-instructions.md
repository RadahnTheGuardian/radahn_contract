# Copilot Instructions

- Scope: FiveM/ESX resource `radahn_contract` that runs a guided compraventa between jugadores via NUI + ox_lib. Uses ESX shared imports and ox_lib; config-driven percentages.
- Entry points: fxmanifest loads [config.lua](config.lua), [client/main.lua](client/main.lua), [server/main.lua](server/main.lua); NUI assets are [web/ui.html](web/ui.html), [web/script.js](web/script.js), [web/styles.css](web/styles.css).

## Flujo y roles
- Solo jobs permitidos (Config.AllowedJobs, default `cardealer`) pueden lanzar `/compraventa`. El gestor debe apuntar/sentarse en el vehículo a vender; se autollenan modelo/marca/matrícula.
- Al iniciar: el gestor elige vendedor y comprador cercanos (radio Config.SelectionDistance). Server pide confirmación primero al vendedor y luego al comprador; tiempo límite Config.ConfirmTimeout.
- Estados del contrato en server: awaiting_seller → awaiting_buyer → draft → pending_signatures → signed → executed | cancelled. Datos viven en memoria; id incremental.
- Orden de acciones: vendedor fija precio (botón `createContract`) y firma; luego comprador firma; finalmente el gestor sella con `executeContract`. Cancelación vía `rejectContract` (gestor o vendedor) marca `cancelled`.

## NUI
- Mensajes: abrir `{ action:'openContract', role, contractData }`, actualizar `{ action:'updateContract', contractData }`, cerrar `{ action:'closeUI' }`.
- State esperado en script.js: id, sellerID/buyerID, vehicle/make/plate, price, commission, commissionRate, sellerName, buyerName, date, status. CommissionRate es dinámico (Config.RetainedPercent) y se muestra en `commission-rate-display`.
- Controles: precio editable en draft para seller/intermediary; createContract adjunta contractId. Firma con `signContract` envía `signedName`. Execute y reject solo visibles para intermediary en `signed`/`pending`.
- Dev panel en ui.html sigue disponible para tests en navegador cuando no existe GetParentResourceName.

## Eventos y callbacks
- Client inicia flujo: `TriggerServerEvent('radahn_contract:start', sellerId, buyerId, vehicleData)` desde el comando configurado. Confirmaciones se responden con `radahn_contract:confirmResponse`.
- NUI callbacks registrados en client: `createContract`, `signContract`, `executeContract`, `rejectContract`, `closeUI` (se reenvían a server con contractId actual y manejan focus con SetNuiFocus).
- Server reenvía UI: `radahn_contract:open` (abre con role), `radahn_contract:update` (sync de estado), `radahn_contract:close` (quita focus). Notificaciones vía `ox_lib:notify`.

## Pagos
- Cuenta usada: Config.PaymentAccount (default bank). Buyer paga el precio completo; se retiene Config.RetainedPercent. De lo retenido, Config.ManagerCutPercent va al gestor; el resto se descuenta del sistema. Seller recibe precio - retenido.

## Estilo y testing
- styles.css combina reset Tailwind embebido con estética de papel; no quites el reset salvo que reemplaces utilidades en ui.html. Fuentes Google + Material Symbols en el head.
- Para iterar en navegador, usa el mock embebido y downloadSource en script.js. En FiveM, requiere ox_lib y ESX; oxmysql solo si persistes datos.
