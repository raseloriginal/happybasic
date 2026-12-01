-- Lot receiving details (design: "লট · মাল আসা"): where the goods came from, challan, vehicle,
-- who received them, a photo of the challan, and per product the challan quantity vs counted quantity and batch.
-- Additive only: every new column is nullable or has a default, existing rows keep working.

ALTER TABLE `lots`
    ADD COLUMN `source` VARCHAR(20) NOT NULL DEFAULT 'company' AFTER `received_date`,
    ADD COLUMN `challan_no` VARCHAR(60) NULL DEFAULT NULL AFTER `source`,
    ADD COLUMN `vehicle` VARCHAR(100) NULL DEFAULT NULL AFTER `challan_no`,
    ADD COLUMN `received_by` VARCHAR(100) NULL DEFAULT NULL AFTER `vehicle`,
    ADD COLUMN `challan_photo` VARCHAR(255) NULL DEFAULT NULL AFTER `received_by`;

ALTER TABLE `lot_items`
    ADD COLUMN `invoice_pcs` INT UNSIGNED NULL DEFAULT NULL AFTER `qty_pcs`,
    ADD COLUMN `batch_no` VARCHAR(60) NULL DEFAULT NULL AFTER `invoice_pcs`;
