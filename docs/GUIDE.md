# The simple guide: give your Oculus Go a second life

This guide turns an Oculus Go into a headset that:

- **starts straight to the home screen**, with no Meta account and no login,
- **never gets stuck on the "three dots"** again,
- **shows all your apps in one place**, with your favourites at the top,
- **runs flat Android apps** (like Artemis for streaming from your PC) on a big virtual screen.

You don't need to be a programmer. You will need to copy and paste some commands, and be
patient. Set aside an afternoon.

> **What this won't do:** make the Go a modern headset. It's from 2018, so newer apps like
> Disney+ or HBO Max probably won't work on it. The trick is to stream from your computer
> instead (see the end of this guide).

---

## Before you start: the honest bit

Please read this. It's short.

1. **This wipes your headset.** Everything on it gets erased in Part 4. Apps you bought
   from the Meta store can't be downloaded again afterwards, because the store is gone.
2. **It can't be undone.** Once the Go is "unlocked" (Part 4), it stays unlocked forever,
   and Meta's updates stop. That's fine, there won't be any more anyway.
3. **There's a safety net.** Your Go has two copies of its system, like two drawers, called
   **slot A** and **slot B**. We keep the original in slot A and put the new one in slot B.
   If anything goes wrong, you can switch back to slot A (see "Undo button" at the end).
4. **There's one thing you must never do:** after unlocking, **don't connect the Go to
   the Meta phone app**. People report it wipes unlocked headsets.
5. **Only copy the commands in this guide.** Some other commands can break the Go
   permanently, in a way no one knows how to fix.

## Words you'll see (that's all the jargon, promise)

| Word | What it means |
| --- | --- |
| **adb** | A free tool from Google that lets your computer talk to the Go over the USB cable. |
| **fastboot** | The same idea, but for when the Go is in its special start-up menu. |
| **Bootloader / "USB Update Mode"** | That start-up menu. A plain screen with a few options. |
| **Unlocking** | Telling the Go it's allowed to run software that isn't Meta's. |
| **Slot A / slot B** | The two copies of the system (the "two drawers" above). |
| **WSL** | A free part of Windows that lets it run Linux programs. The building happens in here. |
| **Terminal** | The window where you type or paste commands. |
| **APK** | An Android app file, like a `.exe` on Windows. |

---

## Part 1: Gather what you need

- ☐ Your **Oculus Go**, charged, and its **controller**.
- ☐ A **USB cable**, plugged **straight into the computer**, not into a USB hub. Hubs can
  cut out halfway through and spoil things.
- ☐ A **Windows 10 or 11 computer** with about **15 GB of free space**. (Linux and Mac work
  too, but this guide is written for Windows.)
- ☐ A **free Meta developer account.** You need one to turn on "developer mode" in Part 3.
- ☐ Two free downloads from Meta (you'll have to accept their terms):
  - **Oculus Go SW Unlock**: <https://developers.meta.com/horizon/downloads/package/oculus-go-sw-unlock/>
  - **Oculus ADB Drivers**: <https://developers.meta.com/horizon/downloads/package/oculus-adb-drivers/>

Save both downloads in your **Downloads** folder.

---

## Part 2: Get your computer ready

### Step 2.1: Install the "talk to the Go" tools

1. Click **Start**, type **PowerShell**, and open it.
2. Paste this and press **Enter**:
   ```powershell
   winget install Google.PlatformTools
   ```
3. Close PowerShell and open it again.

✅ **What you should see:** typing `adb version` and pressing Enter shows a version number.

### Step 2.2: Install the Oculus driver

A driver is what lets Windows recognise the Go. The Go needs it in **two** modes, normal and
start-up menu, so we'll check it twice.

1. Find the **Oculus ADB Drivers** download, right-click it, and choose **Extract All**.
2. In the extracted folder, right-click **`android_winusb.inf`** and choose **Install**.

We'll check the second mode later, in Part 4.

> **Did you ever use a tool called "usbipd"?** If so, it may be hogging the Go's
> connection. Open PowerShell **as administrator** (right-click, *Run as administrator*),
> type `usbipd list`, and look for a line with **2833** in it. If it says
> **Shared (forced)**, type `usbipd unbind --busid 1-7` (use the number shown at the
> start of that line instead of `1-7`). If you've never heard of usbipd, skip this.

### Step 2.3: Install WSL (where the building happens)

1. In PowerShell, paste:
   ```powershell
   wsl --install -d Ubuntu
   ```
2. Restart the computer if it asks.
3. An **Ubuntu** window opens. It asks you to pick a username and password. Choose anything
   you'll remember (the password won't show as you type, that's normal).

From now on, "**the Ubuntu window**" means this window. You can always reopen it from the
Start menu by typing **Ubuntu**.

### Step 2.4: Install the building tools

In the **Ubuntu window**, paste these one block at a time. Each may take a few minutes.

**Basic tools:**
```sh
sudo apt update
sudo apt install -y default-jdk apktool e2fsprogs python3 python3-pip python3-venv zip unzip git adb fastboot
```
(It will ask for the password you chose.)

**Android building tools.** Download the **"Command line tools only"** file for **Linux** from
<https://developer.android.com/studio#command-line-tools-only> into your Downloads folder.
Then paste this, but change **`YOURNAME`** to your Windows username first:
```sh
mkdir -p ~/android-sdk/cmdline-tools
unzip /mnt/c/Users/YOURNAME/Downloads/commandlinetools-linux-*.zip -d ~/android-sdk/cmdline-tools
mv ~/android-sdk/cmdline-tools/cmdline-tools ~/android-sdk/cmdline-tools/latest
~/android-sdk/cmdline-tools/latest/bin/sdkmanager --sdk_root="$HOME/android-sdk" "build-tools;34.0.0" "platforms;android-34"
echo 'export ANDROID_HOME=$HOME/android-sdk ANDROID_SDK=$HOME/android-sdk' >> ~/.bashrc
```
Type `y` and press Enter if it asks you to accept licences.

**A tool for unpacking Meta's files:**
```sh
python3 -m venv ~/op-venv && ~/op-venv/bin/pip install payload_dumper
echo 'export PATH=$HOME/op-venv/bin:$PATH' >> ~/.bashrc
```

Close the Ubuntu window and open it again, so it picks up the changes.

### Step 2.5: Download this project

In the **Ubuntu window**:
```sh
cd ~
git clone https://github.com/peanutismint/open-pacific-OculusGone.git
cd open-pacific-OculusGone
```

✅ **What you should see:** a folder called `open-pacific-OculusGone`. Typing `ls` shows
files like `README.md` and `scripts`.

---

## Part 3: Turn on developer mode

This lets your computer talk to the Go. It's Meta's process, so follow their current
instructions, which are linked from Meta's unlock page. In short: in the Meta Horizon
phone app, open your Go's settings and switch **Developer Mode** on. You need your free
developer account for this.

**This is the only time you'll use the phone app.** Never again after Part 4.

✅ **What you should see:**
1. Plug the Go into the computer and put it on. If it asks **"Allow USB debugging?"**,
   choose **Always allow** and **OK**.
2. In **PowerShell**, type `adb devices`. You should see a line of letters and numbers
   followed by the word **device**.

---

## Part 4: Unlock the Go

These steps come straight from Meta's official instructions. **This erases everything on
the headset.**

1. **Find the unlock file.** Right-click the **Oculus Go SW Unlock** download and choose
   **Extract All**. Inside is a `.zip` file with the new system in it (Meta's instructions
   call it `unlocked_build.zip`). Note its exact name.
2. **Put the Go in "update" mode.** In **PowerShell**, go to the folder you extracted
   (tip: type `cd ` with a space, drag the folder from File Explorer into the
   PowerShell window, and press Enter). Then type:
   ```powershell
   adb reboot sideload
   ```
   The Go restarts into a plain menu. (If that doesn't work: hold **Volume Up** while
   turning the Go on, use the volume buttons to choose the **sideload** option, which may
   be called "Enable sideloading update", and press **Power**.)
3. **Send the new system to the Go:**
   ```powershell
   adb sideload unlocked_build.zip
   ```
   (Use the real file name from step 1.) Wait until it finishes and the Go restarts by
   itself. This can take a while.
4. **Go back into the start-up menu:**
   ```powershell
   adb reboot bootloader
   ```
   The Go shows its **USB Update Mode** screen.

   > **Check the driver now.** Type `fastboot devices`. If nothing appears, Windows needs
   > the driver for this mode: open **Device Manager**, find **HMD** (probably under
   > *Other devices*), right-click it, then **Update driver**, **Browse my computer**,
   > **Let me pick**, **Have Disk**, and choose the Oculus driver folder from Part 2.2.
   > Pick the bootloader option. Try `fastboot devices` again. It should now list the Go.

5. **Unlock it.** This is the step that **erases everything**:
   ```powershell
   fastboot oem unlock
   ```

The Go restarts. From now on it shows a warning screen every time it starts. **That's
normal.** It just means it's unlocked.

✅ **What you should see:** in PowerShell, type `adb root`, then `adb shell id`. The answer
starts with **uid=0(root)**. That means the unlock worked.

---

## Part 5: Make a backup (do not skip!)

Your Go has some settings that are **unique to your headset**, like the fine-tuning for
its motion sensors. If they were ever lost, nothing could replace them. So we copy
everything onto the computer first. This only *reads* from the Go; it changes nothing.

In the **Ubuntu window**:
```sh
cd ~/open-pacific-OculusGone
scripts/oculusgone/backup.sh ~/go-backups
```

It takes about **35 minutes**. Leave the Go plugged in and don't use it.

✅ **What you should see:** at the end, **Done: 50 images** (the number might be slightly
different). If it stops with an error, the cable probably wiggled or the connection
dropped. Plug it straight into the computer and run the same command again.

**Afterwards:** copy the `go-backups` folder somewhere safe **off this computer**, like a
USB stick or cloud storage. You can find it in File Explorer by typing
`\\wsl$\Ubuntu\home` in the address bar. **Don't share these files with anyone.** They
contain your headset's serial number.

> **If it says it can't find `adb.exe`:** your Windows tools are somewhere unusual. Ask
> for help in the project's Issues page on GitHub.

---

## Part 6: Install OpenPacific (the big one)

OpenPacific is the main project this is built on. It builds the new home screen from
Meta's unlock file, then installs it: the **original goes into slot A**, the **new
one into slot B**.

**First, connect the Go to the Ubuntu window.** This step needs a free tool called
**usbipd** (<https://github.com/dorssel/usbipd-win>), because the Ubuntu window can't see
USB devices by itself.

1. Install usbipd from its website.
2. Open PowerShell **as administrator** and type `usbipd list`. Find the line with
   **2833** in it and note the number at the start (like `1-7`).
3. Type these two, using your number:
   ```powershell
   usbipd bind --busid 1-7
   usbipd attach --wsl --busid 1-7
   ```

> **Heads-up:** when the Go restarts into its start-up menu, Windows sees it as a
> *different* device. If the install says it's waiting for the Go, run `usbipd list`
> again and attach the new line the same way.

**Then run the installer** in the **Ubuntu window** (change `YOURNAME` and the file name
to match your Oculus Go SW Unlock download):
```sh
cd ~/open-pacific-OculusGone
scripts/deploy.sh /mnt/c/Users/YOURNAME/Downloads/the-oculus-go-unlock-file.zip
```

It does most of the work by itself, and tells you when to plug the Go in. It takes a
while. If slot B doesn't start properly, the Go automatically goes back to slot A, so
it can't get stuck.

**When it's finished, give the Go back to Windows** (PowerShell as administrator, your
number again):
```powershell
usbipd detach --busid 1-7
usbipd unbind --busid 1-7
```

✅ **What you should see:** the installer finishes with a message like *"OpenPacific
runs on slot _b; the offline library serves N installed apps"*. Put the Go on: it goes
straight to the home screen, with no login.

---

## Part 7: Install your apps

Now's the time to put apps on. Two easy ways:

- **From the computer:** in PowerShell, `adb install` followed by the app file, e.g.
  `adb install Artemis.apk`.
- **On the Go itself:** install the **Downloader** app once, then use it to download apps
  from the web.

Good ones to start with: **Artemis** or **Moonlight** (stream your PC to the Go),
**YouTube VR** (if you still have it), and a video player.

---

## Part 8: Add the OculusGone fixes

This part fixes the remaining problems: flat apps that won't open, a messy app list,
sorting that never changes, and a nagging "hold the Oculus button" message.

**Pick your favourites first (optional).** Pinned apps always sit at the top of the
library. To pin some, you need their *package names*. In PowerShell, type:
```powershell
adb shell pm list packages -3
```
You'll see lines like `package:com.limelight.noir` (that's Artemis). The part after
`package:` is the name.

**Then run the fixes** in the **Ubuntu window**, putting your favourites between the
quotes, separated by commas, in the order you want:
```sh
cd ~/open-pacific-OculusGone
PINNED="com.limelight.noir,com.google.android.apps.youtube.vr.oculus" scripts/oculusgone/apply.sh
```
No favourites? Just run `scripts/oculusgone/apply.sh` on its own.

It takes a few minutes, and the Go restarts at the end. It's safe to run again any time.

✅ **What you should see, in the headset:**
- ☐ It starts straight to the home screen.
- ☐ The library only shows your apps, with your favourites first (sort by **Most
  Recent** or **Most Used**).
- ☐ A flat app like Artemis opens on a big screen, and opens again after you close it.
- ☐ No "point your controller forward and hold the Oculus button" message when you put
  it back on.

**All ticked? You're done. Enjoy your Go!** 🎉

---

## Everyday tips

- **Change your favourites any time.** In PowerShell:
  ```powershell
  adb root
  adb shell setprop persist.oculusgone.pinned "first.app.name,second.app.name"
  ```
  Then leave the library and open it again.
- **New apps show up automatically** in the library.
- **Watching streaming services:** run **Sunshine** or **Apollo** on your PC and
  **Artemis** or **Moonlight** on the Go. Whatever plays on your PC, including Disney+
  or Max in a web browser, then plays on a big screen in the headset.
- **Never** connect the Go to the Meta phone app.

---

## Undo button

If something's not right, you can always go back to the original system:

1. In PowerShell, type `adb reboot bootloader` (or hold **Volume Up** while turning the Go
   on).
2. Type `fastboot set_active a`.
3. Type `fastboot reboot`.

The Go starts up on its original (unlocked) system in slot A. Your apps stay installed.
To return to the new system later, do the same with `set_active b`.

**Smaller undos**, if you just want to reverse one thing:

| To undo | Type in PowerShell |
| --- | --- |
| Your favourites | `adb root`, then `adb shell setprop persist.oculusgone.pinned ""` |
| The "hold the Oculus button" fix | `adb root`, then `adb shell setprop persist.ovr.wakeupdialog.enable true` |
| The tidy library | `adb uninstall com.oculus.ocms` (this only removes the update) |

The more technical undos, for the flat-app fixes, are at the bottom of this page.

---

## If something goes wrong

| What happens | What to do |
| --- | --- |
| `adb devices` shows nothing | Check the cable is plugged straight into the computer. Put the Go on and accept "Allow USB debugging". |
| `adb devices` says **unauthorized** | Put the Go on and press **OK** on the USB debugging message. |
| `fastboot devices` shows nothing (Go on "USB Update Mode") | The driver for that mode is missing. See the box in Part 4, step 4. Or usbipd is hogging it: see the box in Part 2.2. |
| The backup is slow | That's normal (about 35 minutes). |
| The backup stops with an error | The connection dropped. Plug straight into the computer and run it again. |
| Errors mentioning `$'\r'` | The project was downloaded on the Windows side. Download it again inside the Ubuntu window (Part 2.5). |
| A flat app opens then disappears | Run the fixes again (Part 8). |
| An app says "missing store credentials" | It checks its purchase with Meta's servers, which this blocks. Use slot A for that app (see Undo button). |
| Disney+, Max or similar won't work | Expected, the Go is too old. Stream from your PC with Artemis or Moonlight instead. |
| Take Photo or Gallery do nothing | A known limitation of this setup. |

Still stuck? Open an issue on the project's GitHub page and describe what you see.

---

## For the curious: what the fixes actually do

- **Flat apps:** the Go opens flat apps through the **Oculus TV** app and a hidden system
  service. Both double-check that the home screen is signed by Meta. Since OpenPacific's
  home screen isn't, they refused. The fixes teach both to accept it.
- **Tidy library:** the list now only shows apps you installed (plus Settings, Files and
  Oculus Browser at the bottom), and uses Android's own record of what you use to sort it.
- **Favourites:** pinned apps get a "used a lot, just now" score that nothing else can
  beat, so they stay on top.
- **Wake message:** one setting turns off the "hold the Oculus button" prompt.

The [README](../README.md) has the full technical table.

### Technical undo for the flat-app fixes

- **Oculus TV:** `adb install -r work/oculusgone/backup/OculusTV.original.apk` (from the
  project folder in the Ubuntu window).
- **The hidden system service** (`VrDesktopService`): in PowerShell, `adb root`, then
  `adb remount`. Copy `work/oculusgone/backup/VrDesktopService.stock.odex` to the Go
  with `adb push` into `/data/local/tmp/`. Then, in `adb shell`, copy it over
  `/system/priv-app/VrDesktopService/oat/arm64/VrDesktopService.odex` and run
  `chown root:root`, `chmod 644` and `chcon u:object_r:system_file:s0` on it. Restart
  the Go.
- **If you go back to slot A for good:** Oculus TV is shared between both slots, so on
  slot A you'll need `adb uninstall com.oculus.tv` and then reinstall the original
  Oculus TV APK.

### Where the steps come from

- **Parts 3 and 4** follow Meta's official unlock instructions.
- **Part 6** is OpenPacific's own installer. See its README and `docs/troubleshooting.md`
  for more detail.
- **Parts 5 and 8** were run start to finish on a real Oculus Go (32 GB, Meta's unlocked
  build `user-20480400000200000`, Windows 11 with WSL).
