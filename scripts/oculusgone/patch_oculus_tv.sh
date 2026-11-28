#!/usr/bin/env bash
# OculusGone: patch a store-installed Oculus TV (com.oculus.tv) so it accepts
# OpenPacific's re-signed VrShell. Host-only: builds the APK, installs nothing.
#
# Why: on headsets that have Oculus TV installed from the store, the shell launches
# every 2D app ("TV launch") through com.oculus.tv/.PanelService. Its
# PanelService.verifyVrShellUID() rejects the re-signed shell twice:
#   1. SigCertVerifier -> isTrusted=false
#      "Expected APK com.oculus.vrshell to be signed with trusted certificate"
#   2. PanelVerifier.isVrRunnable() -> false (no Meta store OSIG in VrShell.apk)
#      "Expected APK com.oculus.vrshell to have valid OSIG"
# so 2D apps open and drop straight back to Home. Oculus TV lives on /data, not in the
# system image, so OpenPacific's image build never sees it.
#
# Patch: OpenPacific's trust_flip.py on SigCertVerifier$SigCertInfo, plus
# PanelVerifier.isVrRunnable(int) -> true. Then re-sign with the project key.
#
# Usage: patch_oculus_tv.sh <in.apk> <out.apk>
# shellcheck source=../lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
need_sdk
need apktool python3 keytool
[ $# -ge 2 ] || die "usage: patch_oculus_tv.sh <in.apk> <out.apk>"
IN="$1"; OUT="$2"
[ -f "$IN" ] || die "apk not found: $IN"
mkdir -p "$(dirname "$KS")"
[ -f "$KS" ] || keytool -genkeypair -keystore "$KS" -storepass android -keypass android \
  -alias patch -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=OpenPacific"

WORK="$ROOT/work/oculusgone/OculusTV"
rm -rf "$WORK"
apktool d -r -f -o "$WORK" "$IN" >/dev/null

SC="$(find_one "$WORK" '*com/oculus/vrshell/panel/SigCertVerifier$SigCertInfo.smali' "SigCertVerifier\$SigCertInfo.smali")"
PV="$(find_one "$WORK" '*com/oculus/vrshell/panel/PanelVerifier.smali' "PanelVerifier.smali")"
[ "$(find "$WORK" -name 'SigCertVerifier$SigCertInfo.smali' | wc -l)" = 1 ] \
  || die "more than one SigCertVerifier\$SigCertInfo in Oculus TV; patch would be incomplete"

python3 "$ROOT/scripts/trust_flip.py" "$SC"
python3 - "$PV" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
new = """.method public isVrRunnable(I)Z
    .locals 1

    const/4 v0, 0x1

    return v0
.end method"""
s2 = re.sub(r'\.method public isVrRunnable\(I\)Z.*?\.end method', new, s, count=1, flags=re.S)
assert s2 != s, "isVrRunnable not found"
open(p, 'w').write(s2); print("  patched isVrRunnable -> true")
PY

build_sign_apk "$WORK" "$OUT"
