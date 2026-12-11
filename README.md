# PanoramaX

**Panorama Wallpapers are back.** PanoramaX restores the wallpaper that Apple pulled in iOS 7 beta 5: a wide panoramic photo that slides sideways as you tilt your iPhone, so you can look around inside it.

It lives where you'd expect it, inside Apple's own **Add New Wallpaper** screen, as its own **Panorama** button.

*Version 1.0.0 · by miron302*

---

## Install

1. Make sure **PreferenceLoader** is installed (it comes with most jailbreaks). Then open **Sileo**, **Zebra** or **Installer**.
2. Add this repo: `https://miron302.github.io/repo/`
3. Search for **PanoramaX** and install it.
4. Tap **Respring** when asked.

## How to use it

1. Go to **Settings → Wallpaper → Add New Wallpaper** (or touch and hold the Lock Screen and tap **+**).
2. Tap the **Panorama** button in the top row, next to Photos, People, Photo Shuffle and Emoji.
3. Pick a panorama. Tilt your phone to preview it.
4. Tap **Set**, then choose **Lock Screen**, **Home Screen** or **Both**.

You can also pick and import panoramas from **Settings → Panorama**. If the Lock Screen panorama is hidden or covers the clock, change **Lock Screen → Placement** there.

### Add your own panoramas

1. Open the **Panorama** button and tap the **+** in the top corner.
2. Pick one or more photos. The picker has a **Panoramas** album, but any wide photo works.
3. Your photos appear at the top of the grid. Tap one to preview it and set it.

To remove one of your own panoramas, touch and hold it and tap **Delete**. The built-in ones can't be deleted.

PanoramaX saves your imports as screen-height JPEGs so they load instantly and don't eat storage. Your originals in Photos are never touched. Imports are stored in `/var/mobile/Library/PanoramaX/Imported/`.

## Settings

Open **Settings → Panorama** for a few extras:

- **Custom Sensitivity:** turn it on and drag the slider to make the panorama move more or less for the same tilt.
- **LastLook Compatibility:** if you use LastLook, the Lock Screen panorama fades to black together with its always-on display, so everything looks normal instead of a black box over a bright panorama. It does nothing if LastLook isn't installed.

## Battery

PanoramaX only reads the motion sensors while you are actually looking at the Lock Screen or Home Screen. The wallpaper stops moving, and the sensors switch off, when the screen is off or you're inside an app. Your panorama is also decoded ahead of time, so it appears instantly with no stutter.

## Compatibility

| iOS version | Status |
|---|---|
| iOS 16 | ✅ Tested (iPhone X, iOS 16.7.16) |
| iOS 15 | ⚠️ Untested, should work |
| iOS 14 and below | ❌ Not supported |

## Build instructions

You need [Theos](https://theos.dev/docs/installation) and an iOS 15/16 SDK in `$THEOS/sdks`.

```sh
git clone https://github.com/miron302/PanoramaX.git
cd PanoramaX

# Rootless (Dopamine, palera1n rootless), the default for iOS 16
make package THEOS_PACKAGE_SCHEME=rootless

# Rootful (iOS 15 on unc0ver, checkra1n, palera1n rootful)
make package
```

The `.deb` ends up in `packages/`. Install it with your package manager or `make package install THEOS_DEVICE_IP=<your phone's IP>`.

## Credits

Made by **miron302**. Idea inspired by the Panorama Wallpaper from iOS 7 beta 4.
