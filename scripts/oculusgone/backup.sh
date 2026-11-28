#!/usr/bin/env bash
# OculusGone: back up every Oculus Go partition (except userdata) to the PC.
#
# READ-ONLY on the headset: each partition is read with `dd if=` and streamed to the
# PC over adb. Nothing is written to the headset. Needs root adbd, which only the
# official unlocked build grants (`adb root`).
#
# persist and the other small config partitions hold device-unique calibration data
# that cannot be recreated, so keep these images safe and keep a second copy off the
# PC. They also contain your serial number: never commit or share them.
#
# Each image is checked against the partition's real size, because a flaky USB hub
# can drop the connection mid-read and leave a silently truncated image.
#
# Usage: scripts/oculusgone/backup.sh [out_dir]      (default: ./backups)
# Throughput is about 3 MB/s, so a full backup (~6.3 GB) takes around 35 minutes.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if grep -qi microsoft /proc/version 2>/dev/null; then
  if ! { command -v adb >/dev/null 2>&1 && adb get-state >/dev/null 2>&1; }; then
    export PATH="$HERE/bin:$PATH"
  fi
fi
OUT="${1:-backups}"
mkdir -p "$OUT"
BYNAME="/dev/block/bootdevice/by-name"

adb get-state >/dev/null 2>&1 || { echo "No device. Check 'adb devices'."; exit 1; }
if [ "$(adb shell id -u | tr -d '\r')" != "0" ]; then
  adb root >/dev/null 2>&1; sleep 3; adb wait-for-device
fi
if [ "$(adb shell id -u | tr -d '\r')" != "0" ]; then
  echo "Not root. This needs the official unlocked build ('adb root'). Aborting."
  exit 1
fi

PARTS=$(adb shell "ls $BYNAME" | tr -d '\r')
for p in $PARTS; do
  case "$p" in
    userdata|cache) echo "skip $p"; continue ;;
  esac
  exp=$(adb shell "blockdev --getsize64 $BYNAME/$p" | tr -d '\r')
  echo ">> $p ($exp bytes)"
  adb exec-out "dd if=$BYNAME/$p bs=4194304 2>/dev/null" > "$OUT/$p.img"
  got=$(stat -c %s "$OUT/$p.img" 2>/dev/null || echo 0)
  if [ -z "$exp" ] || [ "$got" != "$exp" ]; then
    echo "ERROR: $p is $got bytes, expected '$exp'. Connection dropped? Aborting."
    echo "Plug the headset straight into the PC (no hub) and re-run."
    exit 1
  fi
done

( cd "$OUT" && sha256sum ./*.img > SHA256SUMS.txt )
echo
echo "Done: $(ls "$OUT"/*.img | wc -l) images and SHA256SUMS.txt in $OUT/."
echo "Copy $OUT/ somewhere off this PC. persist.img is irreplaceable."
