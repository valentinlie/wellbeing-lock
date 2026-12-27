#!/system/bin/sh
# Wellbeing unpauses the app before the database refuses the delete, so make it rebuild
# its timers (its own midnight routine) whenever one of its screens closes.
# The log is filtered to Wellbeing's process, so nothing wakes up while it is idle. A new
# process always opens the database, which is the cue to move the listener to the new PID.
W=com.google.android.apps.wellbeing
B=/system/bin # KernelSU runs this in busybox, whose own versions of these tools differ
M=${0%/*}

listen() {
  $B/sh "$M/lock.sh" pause
  $B/logcat -b events -v brief -T 1 --pid="$1" -s wm_on_paused_called | while read -r line; do
    case "$line" in
      *"$W"*)
        sleep 1
        $B/am broadcast -a $W.appconfig.limit.action.MIDNIGHT_ALARM_TRIGGERED -n $W/.appconfig.limit.impl.MidnightAlarmBroadcastReceiver_Receiver >/dev/null 2>&1 </dev/null
        $B/sh "$M/lock.sh" pause </dev/null ;;
    esac
  done
}

(while true; do
  # The leading echo attaches to an already running process.
  { echo; $B/inotifyd - /data/data/$W/databases/app_config:r; } | while read -r _; do
    # Cheap check first: is the known process still Wellbeing? (comm holds only the last 15 characters)
    read -r name 2>/dev/null < "/proc/$pid/comm" && [ "$name" = .apps.wellbeing ] && continue
    new=$($B/pidof $W)
    [ "$new" = "$pid" ] && continue
    $B/pkill -f "^$B/logcat -b events .*wm_on_paused_called"
    pid=$new
    [ -n "$pid" ] && listen "$pid" &
  done
  sleep 5 # also covers the time before the first unlock, when the file is not readable yet
done) >/dev/null 2>&1 </dev/null &
