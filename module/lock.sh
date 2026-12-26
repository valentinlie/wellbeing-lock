#!/system/bin/sh
# Backend of the WebUI: lock.sh list | lock.sh add <package>
# There is deliberately no way to remove a lock here.
M=${0%/*}
DB=${DB:-/data/data/com.google.android.apps.wellbeing/databases/app_config}

# SQLite may create -wal/-shm files next to the database. They inherit our SELinux level, so
# run at the database's level or Wellbeing could not open them.
db=$(stat -c %C "$DB") || exit 1
me=$(cat /proc/self/attr/current | tr -d '\0')
sql() { runcon "${me%%:s0*}:${db#*:*:*:}" "$M/sqlite3" -batch -bail -cmd '.timeout 5000' "$DB" "$@"; }

case $1 in
  list) # package|minutes (empty without a timer)|1 if locked
    sql "SELECT package_name, millis / 60000, locked FROM (
           SELECT a.package_name, l.limit_millis AS millis,
             ifnull(instr(t.sql, '''single_package:' || a.package_name || '''') > 0, 0) AS locked
           FROM apps a
           LEFT JOIN limits l ON l.limit_id = 'single_package:' || a.package_name
           LEFT JOIN sqlite_master t ON t.name = 'lock_limit_delete')
         WHERE locked OR millis IS NOT NULL ORDER BY package_name;" ;;
  add)
    case $2 in ''|*[!A-Za-z0-9._]*) echo "invalid package name" >&2; exit 1 ;; esac
    id="'single_package:$2'"
    n=$(sql "SELECT count(*) FROM limits WHERE limit_id = $id;") || exit 1
    [ "$n" = 1 ] || { echo "$2 has no timer in Digital Wellbeing" >&2; exit 1; }
    # A failed read must stop here, otherwise the existing locks would be dropped.
    old=$(sql "SELECT sql FROM sqlite_master WHERE name = 'lock_limit_delete';") || exit 1
    ids=$({ echo "$old" | grep -o "'single_package:[^']*'"; echo "$id"; } | sort -u | paste -sd, -)
    sed "s/@LOCKED@/$ids/" "$M/lock.sql" | sql ;;
  *) echo "usage: lock.sh list | add <package>" >&2; exit 1 ;;
esac
