-- Warehouse ready sale (partner sells straight from the godown, no SR / no trip).
-- One ready_sales row per invoice; it creates one order per company (orders.ready_sale_id) so dues work as usual.
CREATE TABLE IF NOT EXISTS `ready_sales` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `partner_id` INT UNSIGNED NOT NULL,
    `sale_code` VARCHAR(40) NOT NULL UNIQUE,
    `sale_date` DATE NOT NULL,
    `retailer_id` INT UNSIGNED NULL DEFAULT NULL,
    `customer_name` VARCHAR(150) NOT NULL,
    `customer_phone` VARCHAR(30) NULL DEFAULT NULL,
    `total` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `paid` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `due` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `prev_due` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `created_by` INT UNSIGNED NULL DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY `idx_ready_sales_day` (`partner_id`, `sale_date`),
    CONSTRAINT `fk_ready_sales_partner` FOREIGN KEY (`partner_id`) REFERENCES `partners` (`id`),
    CONSTRAINT `fk_ready_sales_retailer` FOREIGN KEY (`retailer_id`) REFERENCES `retailers` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- FIFO layers each sold line took (used for the stock book and for taking goods back on a due).
CREATE TABLE IF NOT EXISTS `ready_sale_allocations` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `ready_sale_id` INT UNSIGNED NOT NULL,
    `order_item_id` INT UNSIGNED NOT NULL,
    `product_id` INT UNSIGNED NOT NULL,
    `lot_item_id` INT UNSIGNED NOT NULL,
    `pcs` INT UNSIGNED NOT NULL,
    `cost_pc` DECIMAL(12, 4) NOT NULL DEFAULT 0.0000,
    KEY `idx_rsa_sale` (`ready_sale_id`),
    KEY `idx_rsa_item` (`order_item_id`),
    KEY `idx_rsa_product` (`product_id`),
    CONSTRAINT `fk_rsa_sale` FOREIGN KEY (`ready_sale_id`) REFERENCES `ready_sales` (`id`) ON DELETE CASCADE,
    CONSTRAINT `fk_rsa_lot_item` FOREIGN KEY (`lot_item_id`) REFERENCES `lot_items` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE `orders`
    ADD COLUMN `ready_sale_id` INT UNSIGNED NULL DEFAULT NULL AFTER `trip_id`,
    ADD KEY `idx_orders_ready_sale` (`ready_sale_id`);

ALTER TABLE `retailers`
    ADD COLUMN `owner_name` VARCHAR(150) NULL DEFAULT NULL AFTER `name`;
