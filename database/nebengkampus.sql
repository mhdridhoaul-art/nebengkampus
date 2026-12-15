-- NebengKampus | MySQL 8 / MariaDB 11 | Import hanya ke database kosong.
-- 20 tabel, 16 migrasi, 3 lokasi awal. Pilih database tujuan sebelum impor.
SET NAMES utf8mb4;

CREATE TABLE `migrations` (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  migration VARCHAR(255) NOT NULL,
  batch INT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `users` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(255) NOT NULL,
  `nim` VARCHAR(30) NULL,
  `email` VARCHAR(255) NOT NULL,
  `email_verified_at` TIMESTAMP NULL,
  `password` VARCHAR(255) NOT NULL,
  remember_token VARCHAR(100) NULL,
  created_at TIMESTAMP NULL,
  updated_at TIMESTAMP NULL,
  `is_admin` TINYINT(1) NOT NULL DEFAULT 0,
  `active_role` VARCHAR(12) NOT NULL DEFAULT 'passenger',
  UNIQUE KEY users_email_unique (`email`),
  UNIQUE KEY users_nim_unique (`nim`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `password_reset_tokens` (
  `email` VARCHAR(255) NOT NULL PRIMARY KEY,
  `token` VARCHAR(255) NOT NULL,
  `created_at` TIMESTAMP NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `sessions` (
  `id` VARCHAR(255) NOT NULL PRIMARY KEY,
  `user_id` BIGINT UNSIGNED NULL,
  `ip_address` VARCHAR(45) NULL,
  `user_agent` TEXT NULL,
  `payload` LONGTEXT NOT NULL,
  `last_activity` INT NOT NULL,
  INDEX sessions_user_id_index (`user_id`),
  INDEX sessions_last_activity_index (`last_activity`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `cache` (
  `key` VARCHAR(255) NOT NULL PRIMARY KEY,
  `value` MEDIUMTEXT NOT NULL,
  `expiration` INT NOT NULL,
  INDEX cache_expiration_index (`expiration`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `cache_locks` (
  `key` VARCHAR(255) NOT NULL PRIMARY KEY,
  `owner` VARCHAR(255) NOT NULL,
  `expiration` INT NOT NULL,
  INDEX cache_locks_expiration_index (`expiration`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `jobs` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `queue` VARCHAR(255) NOT NULL,
  `payload` LONGTEXT NOT NULL,
  `attempts` TINYINT UNSIGNED NOT NULL,
  `reserved_at` INT UNSIGNED NULL,
  `available_at` INT UNSIGNED NOT NULL,
  `created_at` INT UNSIGNED NOT NULL,
  INDEX jobs_queue_index (`queue`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `job_batches` (
  `id` VARCHAR(255) NOT NULL PRIMARY KEY,
  `name` VARCHAR(255) NOT NULL,
  `total_jobs` INT NOT NULL,
  `pending_jobs` INT NOT NULL,
  `failed_jobs` INT NOT NULL,
  `failed_job_ids` LONGTEXT NOT NULL,
  `options` MEDIUMTEXT NULL,
  `cancelled_at` INT NULL,
  `created_at` INT NOT NULL,
  `finished_at` INT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `failed_jobs` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `uuid` VARCHAR(255) NOT NULL,
  `connection` TEXT NOT NULL,
  `queue` TEXT NOT NULL,
  `payload` LONGTEXT NOT NULL,
  `exception` LONGTEXT NOT NULL,
  `failed_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY failed_jobs_uuid_unique (`uuid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `rides` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `origin` VARCHAR(255) NOT NULL,
  `destination` VARCHAR(255) NOT NULL,
  `stops` JSON NOT NULL,
  `depart` DATETIME NOT NULL,
  `seats` TINYINT UNSIGNED NOT NULL,
  `fee` INT UNSIGNED NOT NULL,
  `driver_id` BIGINT UNSIGNED NULL,
  `vehicle` VARCHAR(10) NULL,
  `state` VARCHAR(255) NOT NULL DEFAULT 'active',
  `closed_at` DATETIME(6) NULL,
  `flexible` TINYINT(1) NOT NULL DEFAULT 0,
  `fare_m` INT UNSIGNED NULL,
  `by_road` TINYINT(1) NOT NULL DEFAULT 0,
  CONSTRAINT rides_driver_id_foreign FOREIGN KEY (driver_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `bookings` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `ride_id` BIGINT UNSIGNED NOT NULL,
  `passenger` VARCHAR(255) NOT NULL,
  `stop` VARCHAR(255) NOT NULL,
  CONSTRAINT bookings_ride_id_foreign FOREIGN KEY (ride_id) REFERENCES rides(id) ON DELETE CASCADE,
  UNIQUE KEY bookings_ride_id_passenger_unique (`ride_id`,`passenger`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `pickup_points` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `name` VARCHAR(80) NOT NULL,
  `latitude` DECIMAL(9,6) NOT NULL,
  `longitude` DECIMAL(9,6) NOT NULL,
  created_at TIMESTAMP NULL,
  updated_at TIMESTAMP NULL,
  UNIQUE KEY pickup_points_name_unique (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `personal_access_tokens` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  tokenable_type VARCHAR(255) NOT NULL,
  tokenable_id BIGINT UNSIGNED NOT NULL,
  `name` TEXT NOT NULL,
  `token` VARCHAR(64) NOT NULL,
  `abilities` TEXT NULL,
  `last_used_at` TIMESTAMP NULL,
  `expires_at` TIMESTAMP NULL,
  created_at TIMESTAMP NULL,
  updated_at TIMESTAMP NULL,
  INDEX personal_access_tokens_tokenable_type_tokenable_id_index (tokenable_type,tokenable_id),
  UNIQUE KEY personal_access_tokens_token_unique (`token`),
  INDEX personal_access_tokens_expires_at_index (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `verifications` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` BIGINT UNSIGNED NOT NULL,
  `kind` VARCHAR(255) NOT NULL,
  `document` VARCHAR(255) NOT NULL,
  `motor` VARCHAR(255) NULL,
  `status` VARCHAR(255) NOT NULL DEFAULT 'Menunggu',
  `reason` VARCHAR(255) NULL,
  `reviewer` BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NULL,
  updated_at TIMESTAMP NULL,
  CONSTRAINT verifications_user_id_foreign FOREIGN KEY (user_id) REFERENCES users(id),
  CONSTRAINT verifications_reviewer_foreign FOREIGN KEY (reviewer) REFERENCES users(id),
  INDEX verifications_user_id_kind_status_index (`user_id`,`kind`,`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `cancelled_bookings` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `ride_id` BIGINT UNSIGNED NOT NULL,
  `passenger` VARCHAR(255) NOT NULL,
  `stop` VARCHAR(255) NOT NULL,
  `cancelled_at` TIMESTAMP NOT NULL,
  CONSTRAINT cancelled_bookings_ride_id_foreign FOREIGN KEY (ride_id) REFERENCES rides(id) ON DELETE CASCADE,
  INDEX cancelled_bookings_passenger_index (`passenger`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `hidden_trip_history` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `user_id` BIGINT UNSIGNED NOT NULL,
  `entry` VARCHAR(48) NOT NULL,
  CONSTRAINT hidden_trip_history_user_id_foreign FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE KEY hidden_trip_history_user_id_entry_unique (`user_id`,`entry`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `ride_contacts` (
  `user_id` BIGINT UNSIGNED NOT NULL PRIMARY KEY,
  `phone` VARCHAR(16) NOT NULL,
  `encrypted_phone` TEXT NULL,
  CONSTRAINT ride_contacts_user_id_foreign FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `pickup_requests` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  `ride_id` BIGINT UNSIGNED NOT NULL,
  `user_id` BIGINT UNSIGNED NOT NULL,
  `stop` VARCHAR(80) NOT NULL,
  `link` TEXT NULL,
  `status` VARCHAR(16) NOT NULL DEFAULT 'pending',
  CONSTRAINT pickup_requests_ride_id_foreign FOREIGN KEY (ride_id) REFERENCES rides(id) ON DELETE CASCADE,
  CONSTRAINT pickup_requests_user_id_foreign FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE KEY pickup_requests_ride_id_user_id_unique (`ride_id`,`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Struktur kontak lama dipertahankan agar sesuai dengan migrasi Laravel.
CREATE TABLE `contact_grants` (
  booking_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (booking_id,user_id),
  CONSTRAINT contact_grants_booking_id_foreign FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
  CONSTRAINT contact_grants_user_id_foreign FOREIGN KEY (user_id) REFERENCES ride_contacts(user_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Satu percakapan per pesanan. Aplikasi mengenkripsi pesan sebelum menyimpannya.
CREATE TABLE `booking_messages` (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  booking_id BIGINT UNSIGNED NOT NULL,
  sender_id BIGINT UNSIGNED NOT NULL,
  nonce CHAR(36) NOT NULL,
  ciphertext TEXT NOT NULL,
  sent_at DATETIME NOT NULL,
  seen TINYINT(1) NOT NULL DEFAULT 0,
  UNIQUE KEY booking_messages_booking_id_sender_id_nonce_unique (booking_id,sender_id,nonce),
  INDEX booking_messages_booking_id_id_index (booking_id,id),
  CONSTRAINT booking_messages_booking_id_foreign FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
  CONSTRAINT booking_messages_sender_id_foreign FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO pickup_points (name,latitude,longitude,created_at,updated_at) VALUES
('Royal Plaza',-7.309140,112.734230,NOW(),NOW()),
('UNESA Ketintang',-7.314050,112.728400,NOW(),NOW()),
('UNESA Lidah Wetan',-7.299060,112.665750,NOW(),NOW());

INSERT INTO migrations (migration,batch) VALUES
('0001_01_01_000000_create_users_table',1),
('0001_01_01_000001_create_cache_table',1),
('0001_01_01_000002_create_jobs_table',1),
('2026_12_08_000001_create_rides',1),
('2026_12_11_165144_create_pickup_points_table',1),
('2026_12_12_083117_create_personal_access_tokens_table',1),
('2026_12_12_083552_add_nim_to_users_table',1),
('2026_12_12_090000_add_driver_id_to_rides_table',1),
('2026_12_12_100000_add_vehicle_to_rides_table',1),
('2026_12_12_110000_create_verifications',1),
('2026_12_12_120000_add_trip_history',1),
('2026_12_12_150000_add_active_role',1),
('2026_12_13_150000_manage_trip_history',1),
('2026_12_13_160000_add_pickup_requests',1),
('2026_12_15_130000_protect_contacts',2),
('2026_12_15_200000_create_booking_messages',3);
