# RazerTune

A native macOS menu bar app for Razer Bluetooth headsets (built for the Barracuda X). It is a small SwiftUI replacement for the Razer Audio app.

- Battery level in the menu bar
- Switch which paired phone or computer the headset is connected to (Quick Connect)
- Equalizer, Gaming Mode, Auto Power Off
- Updates itself from GitHub Releases

## Install

Download `RazerTune.zip` from the [latest release](https://github.com/hanzlah101/razertune/releases/latest), unzip, and move `RazerTune.app` to `/Applications`. The app is ad-hoc signed, so the first launch needs right-click › Open.

## Build

```sh
./build.sh            # builds RazerTune.app
./build.sh --install  # builds, copies to /Applications, launches
swift test
```

## Release

```sh
git tag v0.2.0 && git push origin v0.2.0
```

CI builds the app and publishes the release. Installed copies show an **Update** button within the hour.

Not affiliated with Razer Inc.
