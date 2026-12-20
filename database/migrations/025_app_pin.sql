-- Optional 4-digit app PIN for SR / DSR, next to the password. Setting one turns the shared 1234 off for that account.
ALTER TABLE `users` ADD COLUMN `pin` VARCHAR(255) NULL AFTER `password`;
