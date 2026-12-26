-- Locks existing Wellbeing timers: no delete, no raise. Lowering is allowed.
-- Template: lock.sh replaces @LOCKED@ with the locked timers.
-- The "parent still exists" checks let Wellbeing clean up after an uninstalled app.
BEGIN IMMEDIATE;
DROP TRIGGER IF EXISTS lock_limit_delete;
DROP TRIGGER IF EXISTS lock_limit_update;
DROP TRIGGER IF EXISTS lock_limit_replace;
DROP TRIGGER IF EXISTS lock_group_delete;
DROP TRIGGER IF EXISTS lock_group_app_delete;
CREATE TRIGGER lock_limit_delete BEFORE DELETE ON limits
WHEN OLD.limit_id IN (@LOCKED@) AND EXISTS (SELECT 1 FROM groups WHERE _id = OLD.group_id)
BEGIN SELECT RAISE(ABORT,'timer locked'); END;
CREATE TRIGGER lock_limit_update BEFORE UPDATE OF limit_id,group_id,limit_millis ON limits
WHEN OLD.limit_id IN (@LOCKED@) AND (NEW.limit_millis > OLD.limit_millis OR NEW.limit_id <> OLD.limit_id OR NEW.group_id <> OLD.group_id)
BEGIN SELECT RAISE(ABORT,'timer locked'); END;
-- INSERT OR REPLACE does not fire delete triggers, so guard it separately.
CREATE TRIGGER lock_limit_replace BEFORE INSERT ON limits
WHEN EXISTS (SELECT 1 FROM limits l WHERE l.limit_id = NEW.limit_id AND NEW.limit_millis > l.limit_millis AND l.limit_id IN (@LOCKED@))
BEGIN SELECT RAISE(ABORT,'timer locked'); END;
CREATE TRIGGER lock_group_delete BEFORE DELETE ON groups
WHEN EXISTS (SELECT 1 FROM limits l WHERE l.group_id = OLD._id AND l.limit_id IN (@LOCKED@)) AND EXISTS (SELECT 1 FROM group_apps WHERE group_id = OLD._id)
BEGIN SELECT RAISE(ABORT,'timer locked'); END;
CREATE TRIGGER lock_group_app_delete BEFORE DELETE ON group_apps
WHEN EXISTS (SELECT 1 FROM limits l WHERE l.group_id = OLD.group_id AND l.limit_id IN (@LOCKED@)) AND EXISTS (SELECT 1 FROM apps WHERE _id = OLD.package_id)
BEGIN SELECT RAISE(ABORT,'timer locked'); END;
COMMIT;
