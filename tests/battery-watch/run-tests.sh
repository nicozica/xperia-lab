#!/bin/sh
# Simulated-input tests for battery-watch v2 (run on the build host, never on the phone).
# Usage: tests/run-tests.sh [SHELL] [WATCHDOG]   e.g. tests/run-tests.sh "busybox sh"
#   SHELL     shell that runs the watchdog (default: "busybox sh", Alpine's /bin/sh is busybox ash)
#   WATCHDOG  script under test (default: rootfs/opt/xperia/battery-watch in this repository)
# Each case is a list of per-reading sensor lines "voltage_uV temp_0.1C current_uA usb_online";
# the token X removes that sysfs file (missing sensor), any other token is written as-is.
# A fake sleep advances to the next line; a fake to-recovery records the reading index and fails
# (returns 1), so every trip also exercises the "reset failed" retry path.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SH=${1:-busybox sh}
WD=${2:-$HERE/../../rootfs/opt/xperia/battery-watch}
WORK=${TMPDIR:-/tmp}/bw-tests.$$
mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0

# fake sleep: only the main-loop interval (30) advances the scenario; retry/trip sleeps are no-ops
cat > "$WORK/fake-sleep" <<'EOF'
#!/bin/sh
[ "$1" = 30 ] || exit 0
n=$(cat "$T/idx"); n=$((n + 1)); echo $n > "$T/idx"
"$T/load" $n
EOF
cat > "$WORK/load" <<'EOF'
#!/bin/sh
# load reading N of the scenario into the fake sysfs
line=$(sed -n "${1}p" "$T/scenario")
[ -n "$line" ] || exit 0
set -- $line
put() { if [ "$2" = X ]; then rm -f "$1"; else echo "$2" > "$1"; fi; }
put "$T/bat/voltage_now" "$1"; put "$T/bat/temp" "$2"; put "$T/bat/current_now" "$3"; put "$T/usb/online" "$4"
EOF
cat > "$WORK/fake-recovery" <<'EOF'
#!/bin/sh
echo "$(cat "$T/idx")" >> "$T/recovery-calls"
exit 1
EOF
chmod +x "$WORK/fake-sleep" "$WORK/load" "$WORK/fake-recovery"

# run_case NAME EXPECT(trip@N|notrip) LINE...
run_case() {
    name=$1; expect=$2; shift 2
    T=$WORK/case.$((pass + fail)); export T
    mkdir -p "$T/bat" "$T/usb"
    : > "$T/scenario"; for l in "$@"; do echo "$l" >> "$T/scenario"; done
    echo 1 > "$T/idx"; echo Discharging > "$T/bat/status"; echo 80 > "$T/bat/capacity"; echo Charging > "$T/usb/status"
    cp "$WORK/load" "$T/load"; "$T/load" 1
    BAT=$T/bat USB=$T/usb TO_RECOVERY=$WORK/fake-recovery KMSG=$T/kmsg LOGGER=true SLEEP=$WORK/fake-sleep \
        INTERVAL=30 RETRY_DELAY=7 MAX_LOOPS=$# MAX_RETRIES=3 \
        $SH "$WD" > "$T/out" 2>&1
    rc=$?
    calls=$( (wc -l < "$T/recovery-calls") 2>/dev/null || echo 0); calls=$((calls + 0))
    first=$(head -1 "$T/recovery-calls" 2>/dev/null)
    case $expect in
        notrip) [ $rc -eq 0 ] && [ $calls -eq 0 ] && ! grep -q 'integer expression\|unexpected\|bad number' "$T/out"; ok=$? ;;
        trip@*) [ $rc -eq 3 ] && [ $calls -eq 3 ] && [ "$first" = "${expect#trip@}" ] \
                && grep -q 'TRIP' "$T/kmsg" && grep -q 'attempt 3' "$T/kmsg"; ok=$? ;;
    esac
    if [ $ok -eq 0 ]; then
        pass=$((pass + 1)); echo "PASS  $name  (expect $expect; rc=$rc calls=$calls first=${first:--})"
    else
        fail=$((fail + 1)); echo "FAIL  $name  (expect $expect; rc=$rc calls=$calls first=${first:--})"; sed 's/^/      | /' "$T/out"
    fi
    grep -h 'TRIP' "$T/out" 2>/dev/null | head -1 | sed 's/^/      > /'
}

echo "battery-watch tests: shell='$SH' script=$WD"
echo "sha256 $(sha256sum "$WD" | cut -d' ' -f1)"
# --- normal operation (values from the phone, 2026-11-28)
run_case "discharging (-255 mA, 32.0 C)"            notrip "3951000 320 -255000 0" "3950000 320 -250000 0" "3949000 321 -260000 0"
run_case "charging CV plateau (+434..+96 mA)"        notrip "4092000 317 434000 1" "4092000 315 179000 1" "4092383 312 96434 1"
run_case "post-recovery 4.30 V twice (Sony float)"   notrip "4300000 300 -200000 0" "4300000 300 -200000 0" "4295000 300 -200000 0"
run_case "post-recovery 4.35 V exactly (limit, >)"   notrip "4350000 300 0 1" "4350000 300 0 1"
# --- over-voltage
run_case "V 4.36 once (glitch)"                      notrip "4360000 300 0 1" "4100000 300 0 1" "4360000 300 0 1"
run_case "V 4.36 twice"                              trip@3 "4100000 300 0 1" "4360000 300 0 1" "4360000 300 0 1"
# --- temperature
run_case "T 45.1 C twice"                            trip@3 "4000000 440 0 0" "4000000 451 0 0" "4000000 451 0 0"
run_case "T 45.0 C (limit, >)"                       notrip "4000000 450 0 0" "4000000 450 0 0"
run_case "T 45.1 C once"                             notrip "4000000 451 0 0" "4000000 449 0 0"
# --- cold charging (the sign-convention bug)
run_case "T 9.5 C, +200 mA charging"                 trip@2 "4000000 95 200000 1" "4000000 95 200000 1"
run_case "T 9.5 C, -255 mA discharging (old bug)"    notrip "4000000 95 -255000 0" "4000000 95 -255000 0" "4000000 95 -255000 1"
run_case "T 9.5 C, +40 mA (below charge threshold)"  notrip "4000000 95 40000 1" "4000000 95 40000 1"
run_case "T 9.5 C, current missing, USB online"      trip@2 "4000000 95 X 1" "4000000 95 X 1"
run_case "T 9.5 C, current missing, USB offline"     notrip "4000000 95 X 0" "4000000 95 X 0"
run_case "T 9.5 C, current+online missing"           trip@2 "4000000 95 X X" "4000000 95 X X"
run_case "T 9.5 C, current garbage, USB online"      trip@2 "4000000 95 abc 1" "4000000 95 1-2 1"
run_case "T 20 C, current missing (warn only)"       notrip "4000000 200 X 1" "4000000 200 X 1" "4000000 200 X 1"
# --- sensor validation, each sensor on its own
run_case "voltage missing, temp valid, twice"        trip@3 "4000000 300 0 0" "X 300 0 0" "X 300 0 0"
run_case "voltage missing once"                      notrip "X 300 0 0" "4000000 300 0 0" "X 300 0 0"
run_case "temp garbage twice"                        trip@2 "4000000 abc 0 0" "4000000 3x1 0 0"
run_case "temp missing, voltage valid, twice"        trip@2 "4000000 X 0 0" "4000000 X 0 0"
run_case "voltage implausible 9999999"               trip@2 "9999999 300 0 0" "9999999 300 0 0"
run_case "voltage implausible 0"                     trip@2 "0 300 0 0" "0 300 0 0"
run_case "temp implausible -400 (disconnected NTC)"  trip@2 "4000000 -400 0 0" "4000000 -400 0 0"
run_case "temp negative but plausible -5.0 C, disch" notrip "4000000 -50 -100000 0" "4000000 -50 -100000 0"
run_case "temp -5.0 C charging"                      trip@2 "4000000 -50 300000 1" "4000000 -50 300000 1"
run_case "huge number overflow string"               trip@2 "99999999999999999999 300 0 0" "99999999999999999999 300 0 0"
run_case "lone minus sign"                           trip@2 "- 300 0 0" "- 300 0 0"
# --- failure behaviour: every trip case above checks 3 failed to-recovery attempts with CRITICAL in kmsg
echo "RESULT: $pass passed, $fail failed"
[ $fail -eq 0 ]
