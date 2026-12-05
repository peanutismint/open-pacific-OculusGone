#!/usr/bin/env bash
# OculusGone: trust-flip a panel app WITHOUT an apktool rebuild. Host-only: builds the
# APK, installs nothing.
#
# Why: panel apps outside OpenPacific's image build (Oculus Browser, Gallery,
# socialplatform, ...) still run PanelService.verifyVrShellUID() against Meta's cert
# set, so they reject the re-signed shell ("Expected com.oculus.vrshell APK to be
# signed with trusted certificate" in MSG_CREATE_PANEL_APP) and never open.
# patch_trust.sh fixes that with `apktool d -r` + `apktool b`, but that rebuild drops
# <meta-data> under the FileProvider in Oculus Browser's manifest and the browser
# crashes on start.
#
# So this touches nothing but code: find the classesN.dex holding
# SigCertVerifier$SigCertInfo, baksmali only that dex, run trust_flip.py
# (createUntrusted() -> isTrusted=true), smali it back, check that the round trip
# changed nothing but createUntrusted, and swap just that dex into a copy of the
# original APK. Manifest, resources, assets and native libs keep their original bytes.
# The old JAR signature files go (the project key re-signs); Meta's OSIG stays.
#
# Usage: patch_trust_dex.sh <in.apk> <out.apk>
# shellcheck source=../lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
need_sdk
need java python3 unzip zip diff
[ $# -ge 2 ] || die "usage: patch_trust_dex.sh <in.apk> <out.apk>"
IN="$1"; OUT="$2"
[ -f "$IN" ] || die "apk not found: $IN"
ensure_smali_tools
[ -f "$KS" ] || die "keystore not found: $KS (set KS=, or run patch_ocms.sh to create the project key)"

WORK="$ROOT/work/oculusgone/trustdex/$(basename "${IN%.apk}")"
rm -rf "$WORK"
mkdir -p "$WORK/dex"
unzip -q -o "$IN" 'classes*.dex' -d "$WORK/dex" || die "no classes*.dex in $IN (odex-only apk? use patch_trust_odex.sh)"

# Find the dex(es) that define SigCertInfo. Cheap byte search first, then baksmali to
# confirm: the class name can also appear as a mere reference in other dexes.
hits=()
for dex in "$WORK"/dex/classes*.dex; do
  grep -qF 'SigCertVerifier$SigCertInfo;' "$dex" || continue
  name="$(basename "$dex" .dex)"
  java -jar "$BAKSMALI" d -o "$WORK/$name.orig" "$dex"
  if find "$WORK/$name.orig" -name 'SigCertVerifier$SigCertInfo.smali' | grep -q .; then
    hits+=("$name")
  else
    rm -rf "$WORK/$name.orig"
  fi
done
[ "${#hits[@]}" -gt 0 ] || die "SigCertVerifier\$SigCertInfo not found in any dex of $IN"

for name in "${hits[@]}"; do
  echo "[*] $name.dex defines SigCertInfo"
  # The dex format version decides the smali API level: 035 -> 23, 037 -> 25, 038 -> 26.
  case "$(head -c 7 "$WORK/dex/$name.dex" | tail -c 3)" in
    035) api=23 ;; 037) api=25 ;; 038) api=26 ;; 039) api=28 ;;
    *) die "$name.dex: unexpected dex version" ;;
  esac
  cp -r "$WORK/$name.orig" "$WORK/$name.patched"
  # Every copy of the class in this dex gets flipped (an app can bundle the panel SDK twice).
  while IFS= read -r f; do
    python3 "$ROOT/scripts/trust_flip.py" "$f"
  done < <(find "$WORK/$name.patched" -name 'SigCertVerifier$SigCertInfo.smali')
  # Second check, where the app has it (Oculus TV, Gallery; not Browser):
  # PanelService.verifyVrShellUID() also requires PanelVerifier.isVrRunnable(shell uid),
  # i.e. a Meta store OSIG inside VrShell.apk, which the re-signed shell no longer has
  # ("Expected APK com.oculus.vrshell to have valid OSIG"). Same patch as
  # patch_oculus_tv.sh: isVrRunnable(int) -> true.
  while IFS= read -r f; do
    python3 - "$f" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
new = """.method public isVrRunnable(I)Z
    .locals 1

    const/4 v0, 0x1

    return v0
.end method"""
s2 = re.sub(r'\.method public isVrRunnable\(I\)Z.*?\.end method', new, s, count=1, flags=re.S)
if s2 != s:
    open(p, 'w').write(s2); print("  patched isVrRunnable -> true")
PY
  done < <(find "$WORK/$name.patched" -path '*/vrshell/panel/PanelVerifier.smali')
  java -jar "$SMALI" a -a "$api" -o "$WORK/$name.new.dex" "$WORK/$name.patched"

  # Round-trip check: disassemble the NEW dex and compare it with the original. Allowed:
  # the one isTrusted const in each SigCertInfo, and the isVrRunnable body above.
  # Anything else means smali changed semantics somewhere, so refuse.
  java -jar "$BAKSMALI" d -o "$WORK/$name.check" "$WORK/$name.new.dex"
  python3 - "$WORK/$name.orig" "$WORK/$name.check" "$WORK/$name.diff" <<'PY' \
    || die "$name.dex: round trip changed more than the trust checks (see $WORK/$name.diff)"
import difflib, os, re, sys
orig, check, report = sys.argv[1:4]
# smali drops static initial values equal to the JVM default ("= false", "= null",
# "= 0x0"): the same thing at runtime, so normalise both sides first.
DEFAULT = re.compile(r'^(\.field .*static .*) = (false|null|0x0|0x0L|0x0t|0x0s|0x0S|0\.0f|0\.0)$', re.M)
VRRUN = re.compile(r'\.method public isVrRunnable\(I\)Z.*?\.end method', re.S)
def tree(root):
    out = {}
    for d, _, fs in os.walk(root):
        for f in fs:
            p = os.path.join(d, f)
            out[os.path.relpath(p, root)] = DEFAULT.sub(r'\1', open(p).read())
    return out
a, b = tree(orig), tree(check)
bad, lines, flips, vrrun = [], [], 0, 0
if set(a) != set(b):
    bad.append("file sets differ: %s" % sorted(set(a) ^ set(b)))
for rel in sorted(set(a) & set(b)):
    if a[rel] == b[rel]:
        continue
    d = [l for l in difflib.unified_diff(a[rel].splitlines(), b[rel].splitlines(), rel, rel, n=0, lineterm='')]
    lines += d
    name = os.path.basename(rel)
    if name == 'SigCertVerifier$SigCertInfo.smali':
        minus = [l for l in d if l.startswith('-') and not l.startswith('---')]
        plus = [l for l in d if l.startswith('+') and not l.startswith('+++')]
        m = len(minus) == 1 and re.fullmatch(r'-\s*const/4 (v\d+), 0x0', minus[0])
        if m and len(plus) == 1 and re.fullmatch(r'\+\s*const/4 %s, 0x1' % m.group(1), plus[0]):
            flips += 1; continue
    elif name == 'PanelVerifier.smali' and VRRUN.sub('', a[rel]) == VRRUN.sub('', b[rel]):
        vrrun += 1; continue
    bad.append(rel)
open(report, 'w').write('\n'.join(lines) + '\n')
if bad or flips == 0:
    sys.exit("unexpected changes: %s" % (bad or "createUntrusted not flipped"))
print("[*] round trip clean: %d isTrusted flip(s), %d isVrRunnable stub(s)" % (flips, vrrun))
PY
  echo "[*] $name.dex diff: $WORK/$name.diff"
  cp "$WORK/$name.new.dex" "$WORK/dex/$name.dex"
done

# Swap the dex(es) into a copy of the original. `zip` copies untouched entries as they
# are, so stored native libs stay stored (zipalign -p then page-aligns them).
cp "$IN" "$WORK/unsigned.apk"
zip -q -d "$WORK/unsigned.apk" 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC' 'META-INF/MANIFEST.MF' >/dev/null 2>&1 || true
(cd "$WORK/dex" && for name in "${hits[@]}"; do zip -q -9 "$WORK/unsigned.apk" "$name.dex"; done)
# Oculus Browser only: blank the start page's Meta section instead of "No Internet".
# resources.pak is stored uncompressed, and must stay that way (-0).
if unzip -Z1 "$IN" 2>/dev/null | grep -x assets/resources.pak >/dev/null; then
  mkdir -p "$WORK/pak"
  unzip -q -o "$IN" assets/resources.pak -d "$WORK/pak"
  if python3 "$ROOT/scripts/oculusgone/ntp_no_internet.py" "$WORK/pak/assets/resources.pak"; then
    (cd "$WORK/pak" && zip -q -0 "$WORK/unsigned.apk" assets/resources.pak)
  fi
fi
sign_apk "$WORK/unsigned.apk" "$OUT"
