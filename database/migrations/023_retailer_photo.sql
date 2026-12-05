-- Shop photo, set by the SR when editing a shop from the app (SR3 "দোকানের তথ্য").
ALTER TABLE `retailers` ADD COLUMN `photo_path` VARCHAR(255) NULL DEFAULT NULL AFTER `owner_name`;
