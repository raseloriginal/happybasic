-- Accounts fixes: goods taken back lower the sale, ready-sale price fixed at dispatch, missing goods / lowered
-- damage settled on approval, day gap kept as short + excess, and shop credit (damage above the bill).

ALTER TABLE `order_items`
    ADD COLUMN `back_pcs` INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Pieces taken back later against the due',
    ADD COLUMN `back_cost` DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT 'Buying cost of back_pcs';

ALTER TABLE `trip_van_stocks`
    ADD COLUMN `ready_rate_pc` DECIMAL(12, 4) NULL DEFAULT NULL COMMENT 'Dealer price in force at dispatch, used for ready sale' AFTER `base_rate_pc`;

-- NULL = settled before these rules existed
ALTER TABLE `trip_settlements`
    ADD COLUMN `missing_cost` DECIMAL(12, 2) NULL DEFAULT NULL COMMENT 'Buying cost of van goods that did not come back' AFTER `partner_damage_note`,
    ADD COLUMN `missing_charge` DECIMAL(12, 2) NULL DEFAULT NULL COMMENT 'Part of it written to the DM (dealer price)' AFTER `missing_cost`,
    ADD COLUMN `damage_charge` DECIMAL(12, 2) NULL DEFAULT NULL COMMENT 'Damage the partner did not accept, written to the DM' AFTER `missing_charge`;

ALTER TABLE `day_closings`
    ADD COLUMN `gap_fix_over` VARCHAR(10) NULL DEFAULT NULL AFTER `gap_fix`,
    ADD COLUMN `short_amount` DECIMAL(12, 2) NULL DEFAULT NULL AFTER `gap_fix_over`,
    ADD COLUMN `over_amount` DECIMAL(12, 2) NULL DEFAULT NULL AFTER `short_amount`;

-- Money a partner owes a shop: damage = damage above the bill, advance = cash above the bill, use = taken off a later bill
CREATE TABLE IF NOT EXISTS `shop_credits` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `partner_id` INT UNSIGNED NOT NULL,
    `trip_id` INT UNSIGNED NOT NULL,
    `retailer_id` INT UNSIGNED NOT NULL,
    `kind` ENUM('damage', 'advance', 'use') NOT NULL,
    `amount` DECIMAL(12, 2) NOT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY `uq_shop_credits` (`trip_id`, `retailer_id`, `kind`),
    KEY `idx_shop_credits_shop` (`partner_id`, `retailer_id`),
    CONSTRAINT `fk_shop_credits_partner` FOREIGN KEY (`partner_id`) REFERENCES `partners` (`id`) ON DELETE CASCADE,
    CONSTRAINT `fk_shop_credits_trip` FOREIGN KEY (`trip_id`) REFERENCES `trips` (`id`) ON DELETE CASCADE,
    CONSTRAINT `fk_shop_credits_retailer` FOREIGN KEY (`retailer_id`) REFERENCES `retailers` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Goods already taken back before this migration
UPDATE `order_items` oi
JOIN (
    SELECT i.id, SUM(CAST(JSON_UNQUOTE(JSON_EXTRACT(e.detail_json, CONCAT('$.items."', i.product_id, '"'))) AS UNSIGNED)) AS pcs
    FROM `due_entries` e JOIN `order_items` i ON i.order_id = e.order_id
    WHERE e.kind = 'return' AND JSON_EXTRACT(e.detail_json, CONCAT('$.items."', i.product_id, '"')) IS NOT NULL
    GROUP BY i.id
) b ON b.id = oi.id
SET oi.back_pcs = LEAST(b.pcs, oi.delivered_pcs),
    oi.back_cost = ROUND(oi.fifo_cost_total * LEAST(b.pcs, oi.delivered_pcs) / GREATEST(oi.delivered_pcs, 1), 2);
