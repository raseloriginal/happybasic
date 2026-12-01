-- Partner settings page: owner name + logo for prints, and per-partner company on/off (off = hidden when adding new lots).
ALTER TABLE `partners`
    ADD COLUMN `owner_name` VARCHAR(150) NULL DEFAULT NULL AFTER `name`,
    ADD COLUMN `logo_path` VARCHAR(255) NULL DEFAULT NULL AFTER `address`;

ALTER TABLE `partner_companies`
    ADD COLUMN `is_active` TINYINT(1) NOT NULL DEFAULT 1 AFTER `platform_fee_per_lakh`;
