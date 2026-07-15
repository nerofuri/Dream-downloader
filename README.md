# Dream Downloader

An **Internet Download Manager–style** download manager for iOS, with a
**built-in browser**. Built in SwiftUI.

<p align="center">
  <img src="DreamDownloader/DreamDownloader/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="140" alt="Dream Downloader icon">
</p>

## Features

- **Multi-connection (segmented) downloads** — large files are split into
  several byte ranges (up to 32) and fetched in parallel over separate HTTP
  connections, exactly like IDM.
- **Download many files at once** — a queue with a configurable number of
  simultaneous downloads (1–8).
- **Pause / resume** — uses the system's resume tokens so paused transfers
  continue where they left off; survives app relaunch.
- **Built-in Chrome-style browser** — a full `WKWebView` with address
  bar/search, bookmarks, history, **ad blocker** (native content-blocking
  rules), **password manager** (Keychain-backed save + autofill), private
  browsing, desktop-site mode, pop-up blocking and a search-engine picker.
- **Automatic download capture** — any link that resolves to a downloadable
  file is captured into the queue, with the browser's cookies attached so
  authenticated downloads work.
- **On-page video detection & download** — videos playing on a page are
  detected and can be downloaded (direct files) or streamed.
- **VLC-powered video player** — plays virtually any format (MP4, MOV, MKV,
  AVI, FLV, WMV, HLS…) via VLCKit, for both downloaded files and web videos.
- **Live progress** — per-file progress with a multi-connection bar, speed
  and ETA.
- **Files app integration** — finished files land in *On My iPhone → Dream
  Downloader*, so you can open, move or share them from anywhere.

> **Note:** VLCKit adds a large binary, so the app and its IPA are
> substantially bigger than a plain SwiftUI app, and the first CI build takes
> longer while it downloads the framework.

## Repository layout

```
DreamDownloader/
├─ project.yml                     # XcodeGen spec (generates the .xcodeproj)
└─ DreamDownloader/
   ├─ DreamDownloaderApp.swift     # App entry point
   ├─ Models/DownloadModels.swift  # DownloadItem / DownloadSegment / status
   ├─ Managers/
   │  ├─ DownloadManager.swift     # The engine: queue, segmenting, resume, assembly
   │  ├─ FileStore.swift           # On-disk locations + state persistence
   │  └─ SettingsStore.swift       # User preferences
   ├─ Views/                       # SwiftUI UI + WKWebView bridge
   └─ Assets.xcassets              # App icon + accent color
.github/workflows/build-ipa.yml    # CI that produces an unsigned .ipa
```

---

## ⬇️ Getting the IPA

> **Why it isn't just a click-to-install file:** Apple requires every iOS app
> to be **code-signed** before a device will run it. Signing needs an Apple ID
> (a free one works). This repo produces an **unsigned** `.ipa`; you sign it as
> the last step using a free sideloading tool. There is no way around the
> signing requirement on a non-jailbroken device.

### Option A — Let GitHub build the IPA for you (no Mac needed)

1. Push this branch to GitHub (already done if you're reading this there).
2. Open the **Actions** tab → **Build unsigned IPA** → **Run workflow**
   (or just wait for the push-triggered run).
3. When it finishes, download the **`DreamDownloader-unsigned-ipa`** artifact.
   Inside is `DreamDownloader.ipa`.
4. Sign & install it with one of the tools below.

Tagging a commit (`git tag v1.0.0 && git push --tags`) additionally publishes
the IPA on a **GitHub Release**.

### Option B — Build it yourself on a Mac

Requires macOS + Xcode 15+.

```bash
brew install xcodegen
cd DreamDownloader
xcodegen generate          # creates DreamDownloader.xcodeproj
open DreamDownloader.xcodeproj
```

Then in Xcode: select your device, set **Signing → Team** to your Apple ID
under *Signing & Capabilities*, change the bundle id if needed, and press
**Run** (⌘R) to install straight to your iPhone.

---

## 📲 Installing the unsigned IPA on your iPhone

Pick whichever fits you (all re-sign the app with your own Apple ID):

| Tool | Needs a computer? | Notes |
|------|-------------------|-------|
| **[Sideloadly](https://sideloadly.io)** | Yes (Mac/PC) | Simplest one-off install. Free Apple ID = app works 7 days, then re-install. |
| **[AltStore](https://altstore.io) / [SideStore](https://sidestore.io)** | Yes (initial setup) | Auto-refreshes the 7-day signature over Wi-Fi so it keeps working. |
| **[TrollStore](https://github.com/opa334/TrollStore)** | No (on supported iOS versions) | Permanent install, no 7-day limit — only on exploitable iOS versions. |

**Sideloadly quick path:** install Sideloadly on your Mac/PC → plug in your
iPhone → drag `DreamDownloader.ipa` in → enter your Apple ID → **Start**. On
the phone, trust the developer profile under
*Settings → General → VPN & Device Management*.

> Free Apple developer accounts sign apps for **7 days**; after that just
> re-install/refresh. A paid Apple Developer account signs for a year.

---

## Notes & limitations

- Downloads run while the app is in the foreground (and briefly in the
  background). For very long transfers, keep the app open.
- Segmented downloading requires the server to support HTTP range requests
  (`Accept-Ranges: bytes`). Servers that don't are handled automatically with a
  single connection. If a server *claims* to support ranges but doesn't, the
  download fails with a clear message — set **Connections per file = 1** in
  Settings and retry.
- `NSAllowsArbitraryLoads` is enabled so the browser and downloader can reach
  plain-HTTP hosts, which a general-purpose download manager needs.
- The default bundle id is `com.dream.downloader`; change it in `project.yml`
  (or in Xcode) if it collides with something you already have installed.

## License

Provided as-is for personal use.
