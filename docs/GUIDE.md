# OculusGone: the full guide, from a stock Oculus Go to an offline, de-Meta'd headset

This guide takes an Oculus Go from stock firmware to:

- a Home screen that boots offline, with no Meta account, login loop or "three dots",
- a library that lists your installed apps, sideloaded ones included, sorted by use, with
  your favourites pinned to the top,
- 2D apps (Artemis, Downloader, phone apps) opening on the virtual screen as before,
- head and controller tracking working as normal.

It uses [OpenPacific](https://github.com/Poket-Jony/open-pacific) for the heavy lifting,
then this fork's `scripts/oculusgone/apply.sh` for the remaining fixes. The
[README](../README.md) explains what each fix does and why.

Every step marks where it comes from:

- **[Meta]** Meta's official unlock instructions.
- **[OpenPacific]** OpenPacific's own documentation.
- **[Tested]** Run end to end on a real Go while writing this fork (Windows 11, WSL2 Ubuntu).

Take it one part at a time. Each part ends with a check, so don't move on until it passes.

---

## Part 0: Read this first

- **Unlocking is permanent, and it wipes the headset.** Meta: unlocking "is not reversible
  and you will no longer receive OTA updates". `fastboot oem unlock` erases all data.
- **There is no known recovery tool (EDL/firehose) for the Go.** If the *bootloader*
  partitions get damaged, the headset is very likely gone for good. Nothing in this guide
  writes them. Never run `fastboot flash` on `xbl`, `aboot`, `abl`, `rpm`, `tz`, `hyp`,
  `pmic`, `persist`, `modem`, `devcfg`, `keymaster` or `cmnlib*`.
- **Your safety net is A/B slots.** OpenPacific keeps stock on slot `_a` and runs on slot
  `_b`. If anything goes wrong, `fastboot set_active a` brings back stock (Part 9).
- **Once unlocked, never pair the headset with the Meta Horizon phone app.** There are
  reports that this factory-resets unlocked headsets.
- **Security trade-off:** OpenPacific has to weaken Android's signature checks to run a
  re-signed shell. Only install apps you trust (see OpenPacific's "Scope" section).
- Plan on a few hours the first time, mostly waiting.

## Part 1: What you need

- An Oculus Go, charged, and a **good USB cable plugged straight into the PC**. A hub can
  slow things down and drop the connection mid-way.
- A PC. This guide is written for **Windows 10/11 with WSL2** (the setup it was tested on).
  OpenPacific also runs natively on Linux and macOS. There, skip the Windows-only steps.
- About **15 GB free** disk space (firmware, build files, ~6.3 GB of backups).
- From Meta (free, you accept their licence terms):
  - **Oculus Go SW Unlock** package: <https://developers.meta.com/horizon/downloads/package/oculus-go-sw-unlock/>
  - **Oculus ADB Drivers** (Windows): <https://developers.meta.com/horizon/downloads/package/oculus-adb-drivers/>

## Part 2: Set up the PC

### 2.1 Android platform tools (adb, fastboot) on Windows **[Tested]**

In PowerShell:

```powershell
winget install Google.PlatformTools
```

Open a new terminal and check `adb version` works.

### 2.2 Oculus ADB driver **[Meta]** **[Tested]**

The Go needs a driver in **two** modes: normal (adb) and bootloader (fastboot). Without the
second, `fastboot devices` shows nothing.

1. Unzip the Oculus ADB Drivers package.
2. Right-click `android_winusb.inf` and choose **Install** (Meta's instruction).
3. Later, when the headset is in bootloader mode, check **Device Manager**. If it shows as
   "HMD" under *Other devices* with no driver: right-click, **Update driver**,
   **Browse my computer**, **Let me pick**, **Have Disk**, point it at the unzipped folder,
   and pick the bootloader interface. Once it works it shows as "Pacific".

**usbipd trap [Tested]:** if you have ever shared the headset with WSL using
`usbipd bind --force`, usbipd replaces its Windows driver, and Windows `fastboot` sees
nothing. Check with `usbipd list`. If the headset (VID `2833`) says **Shared (forced)**, run
this in an **administrator** terminal, using its BUSID:

```powershell
usbipd unbind --busid 1-7
```

### 2.3 WSL2 and build tools **[OpenPacific]** **[Tested]**

OpenPacific's build is POSIX shell, Python and Java, so on Windows it runs in WSL2:

```powershell
wsl --install -d Ubuntu
```

Then inside Ubuntu:

```sh
sudo apt update
sudo apt install -y default-jdk apktool e2fsprogs python3 python3-pip python3-venv zip unzip git adb fastboot
```

**Android SDK build-tools** (for `zipalign`, `apksigner`, `d8`) and a platform `android.jar`.
Download the "command line tools only" package for Linux from
<https://developer.android.com/studio#command-line-tools-only>, then:

```sh
mkdir -p ~/android-sdk/cmdline-tools
unzip ~/Downloads/commandlinetools-linux-*.zip -d ~/android-sdk/cmdline-tools
mv ~/android-sdk/cmdline-tools/cmdline-tools ~/android-sdk/cmdline-tools/latest
~/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root="$HOME/android-sdk" \
  "build-tools;34.0.0" "platforms;android-34"
echo 'export ANDROID_HOME=$HOME/android-sdk ANDROID_SDK=$HOME/android-sdk' >> ~/.bashrc
```

(Adjust the `unzip` path to wherever you saved the zip. Your Windows Downloads folder is
`/mnt/c/Users/<you>/Downloads` from WSL.)

**payload_dumper**, which OpenPacific uses to unpack Meta's firmware:

```sh
python3 -m venv ~/op-venv && ~/op-venv/bin/pip install payload_dumper
echo 'export PATH=$HOME/op-venv/bin:$PATH' >> ~/.bashrc
```

### 2.4 Get this fork **[Tested]**

Clone it **inside WSL**, not on the Windows drive. That's faster, and it avoids Windows
line-ending and permission problems:

```sh
cd ~
git clone https://github.com/peanutismint/open-pacific-OculusGone.git
cd open-pacific-OculusGone
```

**Check:** `bash -n scripts/deploy.sh && echo ok` prints `ok`. If you see `$'\r'` errors
anywhere, the files have Windows line endings. Re-clone inside WSL, as above.

## Part 3: Enable developer mode (stock firmware) **[Meta]**

`adb` only works once developer mode is on. On stock firmware, Meta enables it through the
Meta Horizon phone app and a (free) developer organisation on your Meta account. Meta's
unlock post links to their current developer-mode instructions. Follow those.

This is the **only** time the phone app is involved, and it's before unlocking.

**Check:** with the headset plugged in and awake, `adb devices` lists it as `device`. If it
says `unauthorized`, put the headset on and accept the USB debugging prompt.

## Part 4: Unlock the bootloader **[Meta]**

From Meta's official steps. Unzip the Oculus Go SW Unlock package first. It contains the
unlocked build zip and Meta's own instructions; read those too.

1. With the headset connected and adb working, reboot into sideload mode:
   ```sh
   adb reboot sideload
   ```
   Or reboot to the bootloader (`adb reboot bootloader`, or hold **Volume Up** while
   powering on), choose the sideload option, and press **Power**. On the Go this menu is
   called "USB Update Mode", and the option may read "Enable sideloading update".
2. Install the unlocked build:
   ```sh
   adb sideload unlocked_build.zip
   ```
   (Use the real file name from Meta's package.) Wait for it to finish and the headset to
   reboot.
3. Reboot to the bootloader again (`adb reboot bootloader`, or Volume Up while powering on),
   then:
   ```sh
   fastboot oem unlock
   ```
   **This factory-resets the headset and erases everything on it.**

Meta: "The device is now unlocked and commands like `fastboot flash` and `adb root` will
now be accepted." The Go shows a warning screen at boot from now on. That's expected.

**Check:** after it boots, `adb root` followed by `adb shell id` shows `uid=0(root)`.
Running `adb shell getprop ro.build.version.incremental` gives the unlocked build number
(`20480400000200000` on the tested headset).

## Part 5: Back up everything **[Tested]**

Before changing anything else, take a full partition backup. It's read-only, and takes
about 35 minutes at ~3 MB/s:

```sh
cd ~/open-pacific-OculusGone
scripts/oculusgone/backup.sh ~/go-backups
```

It uses `adb root`, reads every partition except `userdata`, checks each image against the
partition size, and writes `SHA256SUMS.txt`. If USB drops mid-way, it stops and tells you;
just re-run it.

From WSL, the script uses Windows' `adb.exe` through `scripts/oculusgone/bin/adb`, so it
needs no usbipd. If `adb.exe` isn't on your Windows PATH, set
`ADB_EXE=/mnt/c/path/to/adb.exe` first.

**Copy the backup folder somewhere off the PC.** `persist.img` holds factory calibration
unique to your headset, and can't be recreated. The images also contain your serial
number, so never share or commit them.

**Check:** the script ends with `Done: 50 images` (the count may differ slightly by model).

## Part 6: Install OpenPacific **[OpenPacific]**

This is OpenPacific's one-command install. It builds everything from Meta's unlock zip,
writes **stock to slot `_a`** (only if it differs) and **OpenPacific to slot `_b`**, then
switches to `_b`:

```sh
cd ~/open-pacific-OculusGone
scripts/deploy.sh /mnt/c/Users/<you>/Downloads/<the Oculus Go SW Unlock zip>
```

It runs unattended until it asks you to connect the headset. A first run takes a while.
OpenPacific's README and `docs/troubleshooting.md` cover what it does, and what to do if
`_b` doesn't boot (the bootloader falls back to `_a` by itself).

**Windows note:** `deploy.sh` uses `adb` *and* `fastboot` inside WSL. Unlike the
OculusGone scripts, it does not use the Windows `adb.exe` bridge, so the headset has to be
attached to WSL with [usbipd-win](https://github.com/dorssel/usbipd-win) (OpenPacific's
documented approach):

```powershell
# administrator PowerShell, once per device ID
usbipd list
usbipd bind --busid <BUSID>
usbipd attach --wsl --busid <BUSID>
```

Normal mode and bootloader mode show up as **different USB devices**, so you'll need to
bind and attach again when the headset reboots into the bootloader. When `deploy.sh` has
finished, give the headset back to Windows (`usbipd detach --busid <BUSID>`, then
`usbipd unbind --busid <BUSID>`). Otherwise Windows tools, and the OculusGone scripts,
won't see it.

**Check:** the headset boots into Home with no login or setup. `deploy.sh` ends with
something like *"OpenPacific runs on slot _b; the offline library serves N installed apps"*.

## Part 7: Apply the OculusGone fixes **[Tested]**

Install your apps first, if you like (Part 8 covers sideloading). The Oculus TV fix only
applies if Oculus TV is already installed.

```sh
cd ~/open-pacific-OculusGone
PINNED="com.google.android.apps.youtube.vr.oculus,com.limelight.noir" \
  scripts/oculusgone/apply.sh
```

`PINNED` is optional. Leave it out for no pins, or list your own package names (find them
with `adb shell pm list packages -3`). It runs five steps and then reboots:

1. **Library:** rebuilds OCMS with the OculusGone library code, installs it as an update
   (`/system` is not touched), and grants the usage-stats permission.
2. **2D apps:** rebuilds `VrDesktopService.odex` from the stock copy with the trust flip,
   compiles it on the headset, and swaps that **one file** into `/system` on the active
   slot. It saves the stock file to `work/oculusgone/backup/VrDesktopService.stock.odex`.
3. **Oculus TV:** if installed, trust-patches and reinstalls it. It keeps the original in
   `work/oculusgone/backup/`.
4. **Wake prompt:** turns off "point your controller forward and hold the Oculus button".
5. **Pins:** sets `persist.oculusgone.pinned` if you passed `PINNED`.

It's safe to run again: steps already done are detected and skipped. On Windows it runs
from WSL and uses Windows' `adb.exe` automatically (via `scripts/oculusgone/bin/adb`). If
you attached the headset with usbipd for Part 6, detach it first, or the WSL `adb` will be
used instead, which also works.

**Check, in the headset:**
- Home loads without three dots or login.
- The library shows your apps, with any pinned apps first under "Most used".
- A 2D app (e.g. Artemis) opens on the virtual screen, closes, and opens again.
- No "point your controller forward" prompt after the headset sleeps and wakes.

## Part 8: Day-to-day

- **Sideload apps** from the PC with `adb install some-app.apk`, or on the headset with
  Downloader. They appear in the library automatically.
- **Change pins** any time, no rebuild needed:
  ```sh
  adb root
  adb shell setprop persist.oculusgone.pinned "pkg.one,pkg.two"
  ```
  Leave the library and come back to see the change. `persist.oculusgone.keep` and
  `persist.oculusgone.hide` work the same way (see the README).
- **If you ever reinstall OCMS** (for example by re-running OpenPacific's `deploy.sh`),
  re-run `apply.sh`. Reinstalling resets the usage-stats permission and replaces the
  patched files.
- **Don't** pair the headset with the Meta phone app.

## Part 9: Rollback

From least to most drastic:

| To undo | Run |
| --- | --- |
| Pins | `adb shell setprop persist.oculusgone.pinned ""` |
| Wake prompt fix | `adb root && adb shell setprop persist.ovr.wakeupdialog.enable true` |
| Library (OCMS) update | `adb uninstall com.oculus.ocms` (removes only the update, falls back to OpenPacific's library) |
| Oculus TV patch | `adb install -r work/oculusgone/backup/OculusTV.original.apk` |
| 2D-app (VrDesktopService) patch | `adb root && adb remount`, push `work/oculusgone/backup/VrDesktopService.stock.odex` to `/data/local/tmp/`, `cp` it over `/system/priv-app/VrDesktopService/oat/arm64/VrDesktopService.odex`, then `chown root:root`, `chmod 644`, `chcon u:object_r:system_file:s0` on it, and reboot |
| All of OpenPacific | `adb reboot bootloader`, then `fastboot set_active a`, then `fastboot reboot`: back to stock unlocked on slot `_a` |

Note: Oculus TV lives in `/data`, which both slots share. If you go back to stock `_a`, the
patched Oculus TV won't work there until you run `adb uninstall com.oculus.tv` and install
the original APK.

## Part 10: Troubleshooting (all hit while writing this) **[Tested]**

| Symptom | Cause, fix |
| --- | --- |
| Backup slow (~3 MB/s), or USB drops mid-backup | The slow speed is normal. Drops come from hubs, so plug straight into the PC and re-run. |
| `fastboot devices` empty, headset on "USB Update Mode" | No bootloader driver (Part 2.2), or usbipd still holds the device (`usbipd list`, then `usbipd unbind`). |
| Scripts fail with `$'\r': command not found` | Windows line endings. Clone inside WSL (Part 2.4). |
| Git Bash: `adb pull /data/...` fails with `C:/Program Files/Git/data/...` | Git Bash rewrites paths. Prefix the command with `MSYS_NO_PATHCONV=1`, or use WSL. |
| 2D app opens and drops straight back to Home | Oculus TV not patched. Run `apply.sh` (step 3). |
| Oculus TV launcher opens, app freezes, log says "Insufficient privileges to use this API" | `VrDesktopService` not patched. Run `apply.sh` (step 2). |
| "Most used" never changes | Usage permission missing, e.g. after reinstalling OCMS: `adb shell appops set com.oculus.ocms GET_USAGE_STATS allow`, or re-run `apply.sh`. |
| `mount -o remount,rw /` fails as root | Toybox can't remount this system-as-root layout. `adb root` then `adb remount` works, and `apply.sh` uses that. |
| An app says it's missing store credentials | It checks its licence online against Meta's (blocked) servers. Not fixable here. Use the stock slot for that app. |

For anything deeper, see OpenPacific's `docs/troubleshooting.md` and `docs/recovery.md`.
