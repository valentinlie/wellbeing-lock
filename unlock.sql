BEGIN IMMEDIATE;
DROP TRIGGER IF EXISTS lock_limit_delete;
DROP TRIGGER IF EXISTS lock_limit_update;
DROP TRIGGER IF EXISTS lock_limit_replace;
DROP TRIGGER IF EXISTS lock_group_delete;
DROP TRIGGER IF EXISTS lock_group_app_delete;
COMMIT;
