#!/bin/sh
# Tests module/lock.sh on the phone against a copy of the Wellbeing database.
set -e
cd "$(dirname "$0")"
T=/data/local/tmp/wellbeing-lock-test
adb push module "$T" >/dev/null
adb shell su -c "'sh -s'" <<'EOF'
T=/data/local/tmp/wellbeing-lock-test
trap 'rm -rf $T' EXIT
fail() { echo "FAIL: $*"; exit 1; }
chmod 755 $T/sqlite3
export DB=$T/app_config
export PM=echo # print the pause commands instead of pausing real apps
cp /data/data/com.google.android.apps.wellbeing/databases/app_config $DB || fail copy
q() { $T/sqlite3 $DB "$1" 2>&1; }
locks() { sh $T/lock.sh list | grep -c '|1$'; }
q "INSERT INTO groups VALUES (9001);
   INSERT INTO apps(package_name) VALUES ('test.timer');
   INSERT INTO group_apps(group_id,package_id) SELECT 9001,_id FROM apps WHERE package_name='test.timer';
   INSERT INTO limits(limit_id,group_id,limit_millis) VALUES ('single_package:test.timer',9001,1200000);"
before=$(locks)
sh $T/lock.sh list | grep -qx 'test.timer|20|0' || fail "new timer not listed as unlocked"
q "UPDATE limits SET limit_millis=1260000 WHERE group_id=9001;" # an unlocked timer can be raised
sh $T/lock.sh add test.timer || fail add
sh $T/lock.sh add test.timer || fail "adding twice"
sh $T/lock.sh list
[ "$(locks)" = $((before + 1)) ] || fail "existing locks changed"
q "DELETE FROM limits WHERE group_id=9001;" | grep -q 'timer locked' || fail "delete allowed"
q "DELETE FROM groups WHERE _id=9001;" | grep -q 'timer locked' || fail "group delete allowed"
q "UPDATE limits SET limit_millis=9999999 WHERE group_id=9001;" | grep -q 'timer locked' || fail "raise allowed"
[ -z "$(q "UPDATE limits SET limit_millis=600000 WHERE group_id=9001;")" ] || fail "lowering refused"
sh $T/lock.sh pause | grep -q 'test.timer' && fail "paused an app with time left"
q "UPDATE limits SET limit_millis=0 WHERE group_id=9001;"
sh $T/lock.sh pause | grep -qx 'suspend --user 0 test.timer' || fail "0-minute app not paused"
sh $T/lock.sh add test.notimer 2>/dev/null && fail "locked an app without a timer"
sh $T/lock.sh add "x');--" 2>/dev/null && fail "accepted an invalid name"
[ "$(locks)" = $((before + 1)) ] || fail "a refused add changed the locks"
# first lock ever: no triggers yet
for t in limit_delete limit_update limit_replace group_delete group_app_delete; do q "DROP TRIGGER lock_$t;"; done
sh $T/lock.sh add test.timer || fail "first lock"
[ "$(locks)" = 1 ] || fail "first lock not listed"
echo PASS
EOF
