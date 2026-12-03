-- Due asked from the road: when a DSR leaves a shop with due, the partner must approve it.
-- Rejected → the stop's orders are cancelled and the DSR must bring the goods back (returned_at).
CREATE TABLE IF NOT EXISTS `due_requests` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `partner_id` INT UNSIGNED NOT NULL,
    `trip_id` INT UNSIGNED NOT NULL,
    `retailer_id` INT UNSIGNED NOT NULL,
    `bill` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `paid` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `due` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `status` ENUM('pending', 'approved', 'rejected') NOT NULL DEFAULT 'pending',
    `note` VARCHAR(255) NULL DEFAULT NULL,
    `decided_by` INT UNSIGNED NULL DEFAULT NULL,
    `decided_at` TIMESTAMP NULL DEFAULT NULL,
    `returned_at` TIMESTAMP NULL DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY `uq_due_requests_stop` (`trip_id`, `retailer_id`),
    KEY `idx_due_requests_partner` (`partner_id`, `status`),
    CONSTRAINT `fk_due_requests_partner` FOREIGN KEY (`partner_id`) REFERENCES `partners` (`id`),
    CONSTRAINT `fk_due_requests_trip` FOREIGN KEY (`trip_id`) REFERENCES `trips` (`id`),
    CONSTRAINT `fk_due_requests_retailer` FOREIGN KEY (`retailer_id`) REFERENCES `retailers` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
