-- Consolidated database setup and upgrades (formerly migrations v2, v3, v4).
-- Run: START_APP.bat /setup
-- Or: psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres -f setup_database.sql
-- Requires psql; its backslash commands are not pgAdmin SQL statements.
-- New databases receive the original sample data. Existing databases are upgraded.
-- Preserves the previous migration behavior, including removal of test_records.
\set ON_ERROR_STOP on
SELECT EXISTS (SELECT FROM pg_database WHERE datname = 'pdfencryptionfolder') AS database_exists \gset
\if :database_exists
\else
CREATE DATABASE pdfencryptionfolder;
\endif
\connect pdfencryptionfolder
BEGIN;
\if :database_exists
\else
-- Patients
CREATE TABLE IF NOT EXISTS patients (
    patient_number  VARCHAR(50)  PRIMARY KEY,
    first_name      VARCHAR(100) NOT NULL,
    last_name       VARCHAR(100) NOT NULL,
    dob             DATE         NOT NULL
);

-- Tests (lookup table)
CREATE TABLE IF NOT EXISTS tests (
    test_id   SERIAL      PRIMARY KEY,
    test_name VARCHAR(100) NOT NULL UNIQUE
);

-- Doctors (lookup table)
CREATE TABLE IF NOT EXISTS doctors (
    doctor_id   SERIAL      PRIMARY KEY,
    doctor_name VARCHAR(100) NOT NULL UNIQUE
);

-- Technicians (lookup table)
CREATE TABLE IF NOT EXISTS technicians (
    technician_id   SERIAL      PRIMARY KEY,
    technician_name VARCHAR(100) NOT NULL UNIQUE
);

-- Test records (main data + encrypted file)
CREATE TABLE IF NOT EXISTS test_records (
    record_id        SERIAL      PRIMARY KEY,
    patient_number   VARCHAR(50) NOT NULL REFERENCES patients(patient_number),
    test_id          INTEGER     NOT NULL REFERENCES tests(test_id),
    doctor_id        INTEGER     NOT NULL REFERENCES doctors(doctor_id),
    technician_id    INTEGER     NOT NULL REFERENCES technicians(technician_id),
    test_date        DATE        NOT NULL,
    test_status      VARCHAR(50) NOT NULL,
    encrypted_file   BYTEA,
    created_at       TIMESTAMP   DEFAULT NOW()
);

-- ============================================================
--  SEED DATA  (sample rows so dropdowns are pre-populated)
-- ============================================================

INSERT INTO tests (test_name) VALUES
    ('Blood Test'),
    ('X-Ray'),
    ('MRI'),
    ('CT Scan'),
    ('COVID-19 PCR')
ON CONFLICT (test_name) DO NOTHING;

INSERT INTO doctors (doctor_name) VALUES
    ('Dr. Smith'),
    ('Dr. Brown'),
    ('Dr. Johnson')
ON CONFLICT (doctor_name) DO NOTHING;

INSERT INTO technicians (technician_name) VALUES
    ('Tech A'),
    ('Tech B'),
    ('Tech C')
ON CONFLICT (technician_name) DO NOTHING;

-- Sample patients
INSERT INTO patients (patient_number, first_name, last_name, dob) VALUES
    ('P1001', 'John',  'Doe',   '1990-03-15'),
    ('P1002', 'Jane',  'Smith', '1985-07-22'),
    ('P1003', 'Alice', 'Brown', '2000-11-05')
ON CONFLICT (patient_number) DO NOTHING;


\endif

-- Phase 2: users, medical files, and keys.
-- Users table: PBKDF2-hashed credentials + role
CREATE TABLE IF NOT EXISTS users (
    user_id       SERIAL       PRIMARY KEY,
    username      VARCHAR(50)  UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    salt          VARCHAR(100) NOT NULL,
    role          VARCHAR(20)  NOT NULL CHECK (role IN ('ADMIN','TECHNICIAN','DOCTOR')),
    full_name     VARCHAR(100) NOT NULL,
    active        BOOLEAN      DEFAULT TRUE,
    created_at    TIMESTAMP    DEFAULT NOW()
);

-- Medical files: encrypted blob + all metadata in one table
-- Replaces the test_records approach of mixing blob with metadata
CREATE TABLE IF NOT EXISTS medical_files (
    file_id        SERIAL      PRIMARY KEY,
    patient_number VARCHAR(50) NOT NULL REFERENCES patients(patient_number),
    encrypted_data BYTEA       NOT NULL,
    original_name  VARCHAR(255),
    test_id        INTEGER     REFERENCES tests(test_id),
    doctor_id      INTEGER     REFERENCES doctors(doctor_id),
    technician_id  INTEGER     REFERENCES technicians(technician_id),
    test_date      DATE,
    test_status    VARCHAR(50) DEFAULT 'Pending',
    status         VARCHAR(20) DEFAULT 'READY' CHECK (status IN ('READY','VIEWED','ARCHIVED')),
    uploaded_by    INTEGER     REFERENCES users(user_id),
    uploaded_at    TIMESTAMP   DEFAULT NOW()
);

-- File keys: per-file DEK (wrapped with master KEK) + IV
-- Completely separate table — only FileService joins these two
CREATE TABLE IF NOT EXISTS file_keys (
    file_id       INTEGER PRIMARY KEY REFERENCES medical_files(file_id) ON DELETE CASCADE,
    encrypted_key BYTEA   NOT NULL,   -- DEK wrapped with application master key
    iv            BYTEA   NOT NULL,   -- 16-byte AES-CBC IV
    algorithm     VARCHAR(50) DEFAULT 'AES/CBC/PKCS5Padding',
    created_at    TIMESTAMP DEFAULT NOW()
);


-- Phase 3: roles and file versions.
-- Drop the old CHECK constraint that includes 'TECHNICIAN'
ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;

UPDATE users SET role = 'RECEPTIONIST' WHERE role = 'TECHNICIAN';

-- Add the new constraint with RECEPTIONIST in place of TECHNICIAN
ALTER TABLE users
    ADD CONSTRAINT users_role_check
    CHECK (role IN ('ADMIN', 'RECEPTIONIST', 'DOCTOR'));

-- ── 2. Drop Phase 1 orphan table ─────────────────────────────

-- test_records was used before medical_files was introduced.
-- No application code references it; dropping it reduces confusion.
DROP TABLE IF EXISTS test_records;

-- ── 3. Add version-tracking columns to medical_files ─────────
-- These columns lay the groundwork for a file-history/revision
-- system that will be surfaced in Command 3/4.
-- file_version : which revision of the record this is (starts at 1)
-- previous_version_id : points to the file_id this record replaced

ALTER TABLE medical_files
    ADD COLUMN IF NOT EXISTS file_version        INTEGER DEFAULT 1,
    ADD COLUMN IF NOT EXISTS previous_version_id INTEGER
        REFERENCES medical_files(file_id) ON DELETE SET NULL;

-- ── 4. Ensure default receptionist user exists ───────────────
-- The Java AuthService will re-seed on first launch if the
-- table is empty, but if you are migrating an existing DB
-- that already has a 'technician' user, rename the username too.

UPDATE users
SET username  = 'receptionist',
    full_name = 'Lab Receptionist'
WHERE username = 'technician';

-- ── Done ─────────────────────────────────────────────────────


-- Phase 4: audit log.
CREATE TABLE IF NOT EXISTS audit_log (
    log_id      SERIAL       PRIMARY KEY,
    user_id     INTEGER      REFERENCES users(user_id) ON DELETE SET NULL,
    username    VARCHAR(50),
    action      VARCHAR(50)  NOT NULL,
    target_type VARCHAR(50),             -- 'file', 'user', 'session', 'system'
    target_id   VARCHAR(100),            -- file_id, user_id, etc.
    details     TEXT,
    created_at  TIMESTAMP    DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_user   ON audit_log(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_action ON audit_log(action);
CREATE INDEX IF NOT EXISTS idx_audit_time   ON audit_log(created_at DESC);


COMMIT;
\echo 'Database setup and upgrades complete.'
