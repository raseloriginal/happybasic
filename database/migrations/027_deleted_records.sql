-- A copy of every money / goods record is kept here before it is removed.
USE `happybasic`;

CREATE TABLE IF NOT EXISTS `deleted_records` (
    `id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `table_name` VARCHAR(64) NOT NULL,
    `row_id` BIGINT UNSIGNED NULL,
    `data` LONGTEXT NOT NULL,
    `deleted_by` INT UNSIGNED NULL,
    `deleted_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX `idx_deleted_records_row` (`table_name`, `row_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
