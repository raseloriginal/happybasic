-- Selling price either from margin % or fixed per unit (carton); product change history;
-- order/damage snapshots so later product edits never alter past records.
ALTER TABLE `products`
    ADD COLUMN `price_mode` ENUM('margin', 'price') NOT NULL DEFAULT 'margin' AFTER `dealer_margin`,
    ADD COLUMN `sell_price_unit` DECIMAL(12, 2) NULL DEFAULT NULL AFTER `price_mode`,
    MODIFY `base_price` DECIMAL(12, 4) NOT NULL DEFAULT 0.0000;

CREATE TABLE IF NOT EXISTS `product_history` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `product_id` INT UNSIGNED NOT NULL,
    `changes` TEXT NOT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX `idx_product_history_product` (`product_id`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE `order_items`
    ADD COLUMN `product_name` VARCHAR(150) NULL DEFAULT NULL AFTER `product_id`,
    ADD COLUMN `unit_type` VARCHAR(30) NULL DEFAULT NULL AFTER `product_name`;
UPDATE `order_items` oi JOIN `products` p ON p.id = oi.product_id SET oi.product_name = p.name, oi.unit_type = p.unit_type;

ALTER TABLE `delivery_damages` ADD COLUMN `cost_pc` DECIMAL(12, 4) NULL DEFAULT NULL AFTER `qty_pcs`;
UPDATE `delivery_damages` d JOIN `products` p ON p.id = d.product_id SET d.cost_pc = p.company_price;
