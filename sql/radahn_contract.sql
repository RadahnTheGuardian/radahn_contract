-- Schema/migration for radahn_contract buyback ownership

-- Ensure owned_vehicles has a job column to store company ownership
ALTER TABLE `owned_vehicles`
	ADD COLUMN IF NOT EXISTS `job` varchar(64) NULL;

-- Track whether vehicle is stored in garage (1) or out (0)
ALTER TABLE `owned_vehicles`
	ADD COLUMN IF NOT EXISTS `stored` TINYINT(1) NOT NULL DEFAULT 1;

-- Index plate for faster lookups (if not present)
CREATE INDEX IF NOT EXISTS `idx_owned_vehicles_plate` ON `owned_vehicles` (`plate`);

-- Example: existing rows owned by a job should have both owner and job set to the job name
-- UPDATE owned_vehicles SET job = owner WHERE owner LIKE 'society_%';
