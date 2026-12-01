-- Day closing lock (design: ডে-ক্লোজিং). One row per partner per day once the partner closes it.
-- gap_fix records how a cash gap was settled: dm = written to the DM (dsr_adjustments short rows,
-- their ids kept in fix_refs so reopening removes them), loss = counted as a day expense,
-- baki = came from an old due, adv = shop's advance, none = no gap.

CREATE TABLE IF NOT EXISTS `day_closings` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `partner_id` INT UNSIGNED NOT NULL,
    `close_date` DATE NOT NULL,
    `gap_amount` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `gap_fix` VARCHAR(10) NOT NULL DEFAULT 'none',
    `fix_refs` VARCHAR(255) NULL DEFAULT NULL,
    `closed_by` INT UNSIGNED NULL,
    `closed_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY `uq_day_closings_partner_date` (`partner_id`, `close_date`),
    CONSTRAINT `fk_day_closings_partner` FOREIGN KEY (`partner_id`) REFERENCES `partners` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
