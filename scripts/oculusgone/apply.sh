#!/usr/bin/env bash
# OculusGone: apply the post-OpenPacific fixes to a headset that is already running
# OpenPacific (after scripts/deploy.sh). Every step was tested on a real Oculus Go.
#
#   1. Library    : rebuild OCMS with OculusGone's InstalledApps (installed apps only,
#                   real usage sorting, optional pins), install it as an update over
#                   the system copy, and grant it the GET_USAGE_STATS app-op.
#   2. 2D apps    : trust-patch VrDesktopService.odex (the system service that starts
#                   2D apps inside Oculus TV) and swap it into /system.
#   3. Oculus TV  : if a store-installed Oculus TV is present, trust-patch and reinstall
#                   it (skipped if absent or already patched).
#   4. Wake prompt: persist.ovr.wakeupdialog.enable=false
#   5. Pins       : persist.oculusgone.pinned from $PINNED (optional)
#   then reboot.
#
# Usage:  scripts/oculusgone/apply.sh
# Env:    SRC=<stock system.img>   default work/firmware/system.img (from deploy.sh)
#         PINNED="pkg1,pkg2"       optional; sets the library pins
#         NO_REBOOT=1              skip the final reboot
#         ADB_EXE=<adb.exe>        WSL only, see scripts/oculusgone/bin/adb
#
# Writes to the headset: /data (OCMS update, Oculus TV update, properties,
# /data/local/tmp scratch) and ONE file in /system:
# /system/priv-app/VrDesktopService/oat/arm64/VrDesktopService.odex.
# The stock odex is saved to work/oculusgone/backup/VrDesktopService.stock.odex for rollback (see docs/GUIDE.md).

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Under WSL with no Linux adb that sees the device, use the Windows adb.exe bridge.
if grep -qi microsoft /proc/version 2>/dev/null; then
  if ! { command -v adb >/dev/null 2>&1 && adb get-state >/dev/null 2>&1; }; then
    export PATH="$HERE/bin:$PATH"
  fi
fi
# shellcheck source=../lib.sh
source "$HERE/../lib.sh"
need_sdk
need adb java python3 apktool zip unzip keytool javac javap

SRC="${SRC:-$ROOT/work/firmware/system.img}"
OG="$ROOT/work/oculusgone"
mkdir -p "$OG/backup"
VDS_APK=/system/priv-app/VrDesktopService/VrDesktopService.apk
VDS_ODEX=/system/priv-app/VrDesktopService/oat/arm64/VrDesktopService.odex

require_device
ensure_adb_root || die "adb root failed; this needs the official unlocked build"
[ "$(adb shell getprop persist.openpacific.setup_done | tr -d '\r')" = 1 ] \
  || die "OpenPacific does not look active on this slot (persist.openpacific.setup_done != 1). Run scripts/deploy.sh first."
echo "[*] headset on slot $(adb shell getprop ro.boot.slot_suffix | tr -d '\r'), OpenPacific active"

# --- 1. Library ------------------------------------------------------------------
echo "== 1/5 library (OCMS)"
if [ ! -f "$ROOT/work/ocms/OCMS.apk" ]; then
  [ -f "$SRC" ] || die "stock OCMS.apk not in work/ocms/ and no base image at SRC=$SRC"
  need_debugfs
  mkdir -p "$ROOT/work/ocms"
  "$DBG" -R "dump /system/priv-app/OCMS/OCMS.apk $ROOT/work/ocms/OCMS.apk" "$SRC" >/dev/null 2>&1
  [ -s "$ROOT/work/ocms/OCMS.apk" ] || die "could not extract OCMS.apk from $SRC"
fi
rm -rf "$ROOT/work/ocms/smali" "$ROOT/work/ocms/classes" "$ROOT/work/ocms/merge"
"$ROOT/scripts/patch_ocms.sh" "$ROOT/work/ocms/OCMS.apk" "$OG/OCMS_oculusgone.apk"
adb install -r "$OG/OCMS_oculusgone.apk" || die "OCMS install failed"
# Must come AFTER the install: (re)installing a package resets its app-ops.
adb shell appops set com.oculus.ocms GET_USAGE_STATS allow
echo "[*] OCMS updated, usage stats: $(adb shell appops get com.oculus.ocms GET_USAGE_STATS | tr -d '\r')"

# --- 2. VrDesktopService ---------------------------------------------------------
echo "== 2/5 2D apps (VrDesktopService)"
# dex2oat output is not byte-identical between runs, so "already patched" is tracked
# with a marker property holding the md5 of the odex this script installed.
have="$(adb shell md5sum "$VDS_ODEX" | tr -d '\r' | awk '{print $1}')"
mark="$(adb shell getprop persist.oculusgone.vds_md5 | tr -d '\r')"
if [ -n "$mark" ] && [ "$mark" = "$have" ]; then
  echo "[*] VrDesktopService.odex already patched"
else
  # Rebuild from the STOCK odex in the base image (patch_trust_odex.sh reads SRC), so
  # it never tries to flip an already-flipped odex.
  SRC="$SRC" "$ROOT/scripts/patch_trust_odex.sh" "$OG/VrDesktopService.odex" "" "$VDS_APK" "$VDS_ODEX"
  want="$(md5_of "$OG/VrDesktopService.odex")"
  # Rollback copy: the stock odex patch_trust_odex.sh extracted from the base image
  # (never the device's copy, which may already be patched).
  cp "$ROOT/work/fw/deodex/VrDesktopService.odex" "$OG/backup/VrDesktopService.stock.odex"
  adb push "$OG/VrDesktopService.odex" /data/local/tmp/og_vds.odex >/dev/null
  # Toybox mount cannot remount system-as-root here; adbd's remount can.
  adb remount >/dev/null 2>&1 || die "adb remount failed"
  adb shell "cp /data/local/tmp/og_vds.odex $VDS_ODEX && chown root:root $VDS_ODEX && chmod 644 $VDS_ODEX && chcon u:object_r:system_file:s0 $VDS_ODEX && sync" \
    || die "could not replace $VDS_ODEX"
  adb shell rm -f /data/local/tmp/og_vds.odex
  have="$(adb shell md5sum "$VDS_ODEX" | tr -d '\r' | awk '{print $1}')"
  [ "$want" = "$have" ] || die "VrDesktopService.odex verification failed"
  adb shell setprop persist.oculusgone.vds_md5 "$have"
  echo "[*] VrDesktopService.odex replaced (stock copy: work/oculusgone/backup/VrDesktopService.stock.odex)"
fi

# --- 3. Oculus TV ----------------------------------------------------------------
echo "== 3/5 Oculus TV"
TV_PATH="$(adb shell pm path com.oculus.tv 2>/dev/null | tr -d '\r' | sed -n 's/^package://p' | head -1)"
if [ -z "$TV_PATH" ]; then
  echo "[*] Oculus TV not installed; nothing to do"
else
  adb pull "$TV_PATH" "$OG/OculusTV.current.apk" >/dev/null
  if keytool -printcert -jarfile "$OG/OculusTV.current.apk" 2>/dev/null | grep -q "CN=OpenPacific"; then
    echo "[*] Oculus TV already patched"
  else
    cp "$OG/OculusTV.current.apk" "$OG/backup/OculusTV.original.apk"
    "$HERE/patch_oculus_tv.sh" "$OG/OculusTV.current.apk" "$OG/OculusTV_oculusgone.apk"
    adb install -r "$OG/OculusTV_oculusgone.apk" || die "Oculus TV install failed"
    echo "[*] Oculus TV patched (original kept in work/oculusgone/backup/)"
  fi
fi

# --- 4. Wake prompt --------------------------------------------------------------
echo "== 4/5 wake-up prompt"
adb shell setprop persist.ovr.wakeupdialog.enable false
echo "[*] persist.ovr.wakeupdialog.enable=$(adb shell getprop persist.ovr.wakeupdialog.enable | tr -d '\r')"

# --- 5. Pins ---------------------------------------------------------------------
echo "== 5/5 library pins"
if [ -n "${PINNED:-}" ]; then
  adb shell setprop persist.oculusgone.pinned "\"$PINNED\""
fi
echo "[*] pinned: '$(adb shell getprop persist.oculusgone.pinned | tr -d '\r')' (empty = none)"

if [ "${NO_REBOOT:-0}" != 1 ]; then
  echo "[*] rebooting"
  adb reboot
fi
echo "[*] OculusGone applied."
