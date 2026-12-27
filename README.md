# Wellbeing Timer Lock

A KernelSU module that locks Digital Wellbeing app timers. A locked timer can be lowered, but not raised or deleted.

> [!WARNING]
> This module runs as root and changes Digital Wellbeing's private database, which Google does not support. It could break Digital Wellbeing or your timers. Use it at your own risk.
>
> Uninstalling the module does **not** remove the locks. See [Remove all locks](#remove-all-locks) first.

## Use

Open KernelSU → Modules → Wellbeing Timer Lock. The page lists the locked apps with their daily limits.

To add a lock:

1. Set a timer for the app in Digital Wellbeing.
2. Go back to the page and tap **Lock** next to the app.

The page has no way to remove a lock. That is on purpose, but you can [remove all locks](#remove-all-locks) from a computer.

## Install

You need a rooted arm64 phone with KernelSU, Digital Wellbeing, and `adb` with root access. Developed with KernelSU 3.3.2.

```sh
adb push module /data/local/tmp/wellbeing-lock
adb shell "su -c 'cp -r /data/local/tmp/wellbeing-lock /data/adb/modules/ && chmod 755 /data/adb/modules/wellbeing-lock/sqlite3 && rm -r /data/local/tmp/wellbeing-lock'"
```

Reboot afterwards so that `boot-completed.sh` starts. The same commands update an existing install. A reboot is then only needed if `boot-completed.sh` changed.

## How it works

- **The locks** are SQLite triggers in Wellbeing's `app_config` database. They make the database refuse to delete or raise a locked timer. The list of locked apps is stored only in these triggers.
- **`boot-completed.sh`** covers a gap: Wellbeing unpauses an app before the database refuses the delete. Whenever a Wellbeing screen closes, the script makes Wellbeing rebuild its timers.
- **0-minute timers** are skipped by that rebuild. The module therefore pauses locked 0-minute apps itself, as root, which Wellbeing cannot undo.

| File | Purpose |
|---|---|
| `module/webroot/index.html` | The page in KernelSU |
| `module/lock.sh` | Lists and adds locks (`list`, `add <package>`), pauses locked 0-minute apps (`pause`) |
| `module/lock.sql` | Template for the triggers |
| `module/sqlite3` | SQLite for arm64, as Android has no `sqlite3` command by default ([how it was built](#the-sqlite3-binary)) |
| `module/boot-completed.sh` | Rebuilds the timers and pauses 0-minute apps after a Wellbeing screen closes |
| `test.sh` | Tests `lock.sh` |
| `unlock.sql` | Removes **all** locks |

## Good to know

- Locks stay in the database if the module is disabled or removed. Only the timer rebuild stops. Locked 0-minute apps stay paused too.
- Clearing Digital Wellbeing's data deletes the timers and the locks.
- Anything that writes to the database as root should run at the database's SELinux level, as `lock.sh` does. Otherwise SQLite can leave files behind that Wellbeing cannot open.
- A Wellbeing update that changes the database layout could break the locks.

## The sqlite3 binary

`module/sqlite3` is the unmodified SQLite 3.55.0 command-line shell, built from the [official source](https://sqlite.org/2026/sqlite-amalgamation-3550000.zip) with Android NDK r27b (27.1.12297006). To check it, build it yourself on Linux:

```sh
NDK=~/Android/Sdk/ndk/27.1.12297006
D=/tmp/tmp.zc6XyoyjOD # the path ends up in the binary, so keep it for an identical file
mkdir "$D"
curl -fL -o "$D/sqlite.zip" https://sqlite.org/2026/sqlite-amalgamation-3550000.zip
unzip "$D/sqlite.zip" -d "$D"
S=$D/sqlite-amalgamation-3550000
"$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android35-clang" -O2 \
  -DSQLITE_OMIT_LOAD_EXTENSION "$S/shell.c" "$S/sqlite3.c" -o "$D/sqlite3"
sha256sum "$D/sqlite3" module/sqlite3
```

Both lines should show `a9cdd6cff9e9ccecacc0cb628bd64f2d014f0b3da6b4e37ac572f7d8f774b5ea`.

## Remove all locks

This keeps the timers, lifts the module's own pause of 0-minute apps, and also works if the module is already uninstalled. Run it from this folder, with the phone connected over `adb`:

```sh
adb push module/sqlite3 unlock.sql /data/local/tmp/
adb shell su -c "'sh -s'" <<'EOF'
cd /data/local/tmp && chmod 755 sqlite3 || exit 1
DB=/data/data/com.google.android.apps.wellbeing/databases/app_config
# Run at the database's SELinux level, so that Wellbeing can still open its files.
db=$(stat -c %C "$DB") || exit 1
me=$(tr -d '\0' < /proc/self/attr/current)
sql() { runcon "${me%%:s0*}:${db#*:*:*:}" ./sqlite3 -batch -bail -cmd '.timeout 5000' "$DB" "$@"; }
sql < unlock.sql && echo "All locks removed" &&
  for p in $(sql "SELECT substr(limit_id, 16) FROM limits WHERE limit_id LIKE 'single_package:%' AND limit_millis < 60000;" </dev/null); do
    pm unsuspend --user 0 "$p" </dev/null
  done
rm sqlite3 unlock.sql
EOF
```

## Test

```sh
./test.sh
```

This needs the phone connected over `adb` with root. It works on a copy of the database, so your real timers and locks are not touched.
