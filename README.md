# Canvas Session Multiplexer

*A Concurrent Per-User HTTP Proxy for LMS Attendance*

[![CI](https://github.com/yzxoi/tongji-canvas-iOS/actions/workflows/ci.yml/badge.svg)](https://github.com/yzxoi/tongji-canvas-iOS/actions/workflows/ci.yml)
[![Version](https://img.shields.io/badge/Version-1.3.2-3B52B8)](https://github.com/yzxoi/tongji-canvas-iOS/releases)
[![Swift](https://img.shields.io/badge/Swift-6.0-FA7343?logo=swift)](https://swift.org)
[![iOS](https://img.shields.io/badge/iOS-17.0%2B-000000?logo=apple)](https://developer.apple.com/ios)
[![Xcode](https://img.shields.io/badge/Xcode-16.0%2B-147EFB?logo=xcode)](https://developer.apple.com/xcode)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)

A Swift 6 iOS app for Tongji Canvas. Each selected identity uses its own session cookie. Scan submissions and login verification use up to five staggered requests to handle intermittent empty HTTP 404 responses.

---

## Preview

<div align="center">

|  **Main (Indigo)**  |  **Multiplexer**  |  **QR Scanner**  |  **Dark Theme**  |
|:-------------------:|:-----------------:|:----------------:|:----------------:|
| <img src="docs/screenshots/main.png" width="190" alt="Main — Material 3 Expressive Indigo roster" /> | <img src="docs/screenshots/multiplexer.png" width="190" alt="Multiplexer — live per-identity progress and response preview" /> | <img src="docs/screenshots/scanner.png" width="190" alt="QR Scanner — viewfinder with torch and 2x zoom" /> | <img src="docs/screenshots/main-dark.png" width="190" alt="Main Dark Mode — adaptive Indigo dark surfaces" /> |
| Dynamic themes &<br/>segmented roster | Concurrent fan-out &<br/>HTML response preview | Clean viewfinder &<br/>floating pill toolbar | Adaptive dark mode &<br/>6 dynamic palettes |

### iPhone Duo (iOS 27.1+ Foldable Adaptive)

|  **Unfolded Landscape Roster**  |  **Master-Detail Multiplexer**  |
|:-------------------------------:|:-------------------------------:|
| <img src="docs/screenshots/duo-landscape.png" width="380" alt="iPhone Duo unfolded landscape two-pane roster" /> | <img src="docs/screenshots/duo-batch.png" width="380" alt="iPhone Duo unfolded landscape Master-Detail multiplexer" /> |
| Hinge-aligned 2-pane layout (`951 × 669 pt`) | Live response inspector beside results |

|  **Cover Display (`466 × 678 pt`)**  |  **Half-Folded Tabletop Scanner**  |
|:------------------------------------:|:----------------------------------:|
| <img src="docs/screenshots/duo-cover.png" width="240" alt="iPhone Duo cover display compact layout" /> | <img src="docs/screenshots/duo-tabletop.png" width="240" alt="iPhone Duo half-folded tabletop QR scanner" /> |
| Horizontal group pills & full-width cover bar | Upper viewfinder & lower armed control deck |

</div>

---

## Features

- **One-tap multi-account fan-out** — pick any subset of stored identities, scan an attendance QR, and every account submits in parallel within milliseconds of each other.
- **Two ways to add an identity** — sign in through the embedded Tongji IAM WebView (cookie is captured automatically) or paste a raw `Cookie` string manually.
- **Course-based grouping** — bundle identities into named groups (one card per course). Tap the card body to select / deselect every member at once; combine multiple courses freely.
- **Live per-identity status** — circular progress ring for the batch, plus a pulsing status icon on every per-identity card. Failed requests get a one-tap retry; successful ones can be inspected as the rendered HTML.
- **QR scanner with auto-zoom** — automatically zooms in when the detected code is too small in the frame; supports manual pinch-to-zoom and 2× double-tap toggle.
- **Keychain-backed credential storage** — every access token lives in the iOS Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`; metadata (display name, course membership) is in UserDefaults. No iCloud sync, no analytics, no third-party SDKs.
- **Round-trippable export** — full-JSON or raw-cookie export to the clipboard, with import that round-trips the entire roster.
- **System / Light / Dark theming**, with a single-tap toolbar toggle.

---

## Abstract

Login and identity verification use a fixed `/lms/mobile/forscan` URL with the three-part token `2233_NORMAL_2233`. The previous single-part token could produce intermittent HTTP 404 responses containing `{}` even with a valid `_canvas_middle_session` cookie.

Scans accept any HTTPS URL on `https://canvas.tongji.edu.cn` (default port 443, without userinfo), without restricting the subpath, so standard (`forscan`), free attendance (`drop_session2`), and future attendance routes all work. The app sends the scanned URL with its original query parameters. Only `/lms/mobile/forscan` can trigger verification in the login WebView.

Each request sets its own Cookie header on a shared ephemeral `URLSession` with automatic cookie handling disabled. Swift task groups run the selected identities concurrently. The client can schedule up to five requests per identity, subject to connection limits and server response times.

Built for research, testing, and educational purposes.

---

## Experimental Setup

### Problem Statement

```
                ┌──────────────────────────────┐
                │  canvas.tongji.edu.cn         │
                │  GET /lms/mobile/forscan?...  │
                │  ── identifies user by Cookie │
                └──────────┬───────────────────┘
                           │
              ┌────────────┼────────────┐
              │            │            │
           User A       User B       User C
        (cookie_a)    (cookie_b)    (cookie_c)

   Naive approach:   shared Cookie jar      → data race
   Serial approach:  sequential requests    → O(N) wall time
   This approach:    isolated per-request   → O(1) wall time
                     headers + task group
```

### Hypothesis

Per-request `Cookie` header injection with `URLSessionConfiguration.ephemeral` (no shared cookie store) can achieve the same correctness guarantee as serial execution while exploiting HTTP connection reuse for latency comparable to a single request.

### Variables

| Variable | Control (Android) | Experiment (iOS) |
|---|---|---|
| Cookie storage | `CookieManager` (process singleton) | None (`httpShouldSetCookies = false`) |
| Credential injection | Per-session `CookieManager` mutation | Per-request `Cookie` header |
| Concurrency model | Sequential (`for` loop) | Structured (`withTaskGroup`) |
| Actor isolation | None (manual serialisation) | `@MainActor` + `nonisolated` network path |
| Connection reuse | Implicit | Explicit (`static let urlSession`) |

---

## Architecture

```
TongJiCanvas/
├── TongJiCanvasApp.swift          # Entry point; injects SessionRepository
├── Models/
│   ├── UserSession.swift          # Value type; accessToken excluded from CodingKeys
│   └── Course.swift               # Course / group model
├── Data/
│   └── SessionRepository.swift    # @MainActor ObservableObject; Keychain-backed persistence
├── Extensions/
│   └── Color+Hex.swift            # Hex initialiser + Palette / Radius / Spacing tokens
├── Utils/
│   ├── CanvasMobileRequest.swift  # Staggered requests and redirect policy
│   ├── CookieHelper.swift         # Cookie string ↔ HTTPCookie conversion
│   ├── KeychainHelper.swift       # SecItem wrapper; kSecAttrAccessibleWhenUnlockedThisDeviceOnly
│   └── AVCaptureDevice+Zoom.swift # Static + dynamic zoom helpers (ported from CodeScanner, MIT)
├── Components/
│   ├── WebView.swift              # WKWebView UIViewRepresentable
│   └── SessionCard.swift          # Identity row with custom selection indicator
└── Views/
    ├── MainView.swift             # Roster, course cards, fan-out dock, theme toggle
    ├── LoginView.swift            # IAM OAuth2 WebView shell
    ├── LoginViewModel.swift       # Mobile session validation
    ├── ManualAddView.swift        # Raw cookie paste import
    ├── EditSessionView.swift      # Identity editor (display name, token, group membership)
    ├── AddCourseView.swift        # Course creation
    ├── EditCourseView.swift       # Course membership editor
    ├── ScannerView.swift          # AVFoundation QR scanner with auto / pinch / 2× zoom
    ├── BatchSignView.swift        # Fan-out progress + per-identity status cards
    └── AboutView.swift            # Credits, links, version

TongJiCanvasTests/
├── BatchSignViewModelTests.swift  # State machine coverage
├── CookieHelperTests.swift        # Parsing edge cases
├── UserSessionTests.swift         # Codable invariants
├── SessionRepositoryTests.swift   # CRUD + Keychain persistence
└── KeychainHelperTests.swift      # SecItem correctness
```

### Session Isolation Design

```swift
// Each request is an independent HTTP transaction.
// No shared Cookie jar. No cross-account state.

static let urlSession: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.httpCookieStorage = nil
    config.httpShouldSetCookies = false
    config.httpCookieAcceptPolicy = .never
    config.httpMaximumConnectionsPerHost = 8  // reuse TCP for fan-out
    return URLSession(configuration: config)
}()

// Cookie injected per-request, not per-session
request.setValue(cookieValue, forHTTPHeaderField: "Cookie")
```

### Concurrency Model

```swift
@MainActor
final class BatchSignViewModel: ObservableObject {

    // Network path: off-actor, true parallel execution
    private nonisolated static func performSign(
        url: URL, cookieValue: String
    ) async -> SignResult { ... }

    // Coordinate independent identities on the main actor
    private func signAll() async {
        await withTaskGroup(of: Void.self) { group in
            for session in sessions {
                group.addTask { [weak self] in
                    await self?.sign(session: session)
                }
            }
        }
    }
}
```

The network path runs off the main actor. The view model coordinates the results.

1. **Network I/O never blocks the main thread.**
2. **Status updates are data-race–free.** (All `@Published` writes happen on `@MainActor`.)
3. **Connection reuse persists across sign-in rounds.** (`static let urlSession` outlives individual ViewModel instances.)

### Credential Lifecycle

```
User logs in (WKWebView)
       │
       ▼
WebKit snapshots _canvas_middle_session before the landing request
       │
       ▼
Fixed login probe verifies both name and ID before saving
       │
       ▼
Stored in Keychain (kSecClassGenericPassword, scoped to session UUID)
       │  ┌─ UserDefaults:   displayName, UUID, course membership (metadata only)
       │  └─ Keychain:       accessToken (sensitive)
       ▼
On app launch, SessionRepository restores each credential from Keychain.
At scan time, the app sets the Cookie header for that identity's request.
```

Login uses one interactive WebKit session in an isolated store. An empty JSON 404 on the initial login page can trigger up to four sequential reloads of the fixed login URL. Before allowing the post-login landing request, the app reads the mobile cookie set by the redirect. A 404 uses this snapshot whether or not the error page changed the cookie. A 200 can supply a refreshed cookie. Verification requires both a name and an ID. The app decodes HTML character references in both fields before matching an existing identity.

Keychain updates replace an existing value in place. The app publishes the new identity only after the write succeeds. If an import stops on a write error, earlier successful entries remain saved. A stored cookie can survive an app restart. Canvas determines how long the session is valid.

### Staggered requests

Scan submissions and post-login verification use the same schedule. Five attempts can start at 0, 50, 150, 350 and 750 ms. Each keeps the original Cookie header and HTTPS Canvas URL. Automatic redirects and cookie updates are disabled.

- The first confirmed result wins. A scan must show a visible success or already-signed message. Verification requires a complete identity.
- An empty JSON 404 with no `Retry-After` header leaves the schedule running. Other failures stop new attempts. In-flight requests can still confirm success.
- Cancellation stops pending work. **Multiple submissions can reach the server** before the client sees a successful response. The client cannot undo those submissions or guarantee exactly-once delivery.

### Design System

UI surfaces flow from a small set of tokens declared in `Extensions/Color+Hex.swift`:

| Token | Use |
|---|---|
| `Palette.accent`        | Saturated violet for CTAs, active borders, key glyphs |
| `Palette.accentLight`   | Endpoint colour for gradient CTAs |
| `Palette.accentDeep`    | Emphasis text on light accent surfaces |
| `Palette.accentMuted`   | Selected-state tints; corner accents at rest |
| `Palette.accentSurface` | Pale accent panels (info chips, tip cards) |
| `Palette.accentGradient`| Primary CTA fill |
| `Palette.heroGradient`  | About / empty-state hero |
| `Radius.{card, panel, inner, pill}` | 24 / 20 / 16 / 999 corner radii |
| `Spacing.{xs…xxl}`      | 4 / 8 / 12 / 16 / 20 / 28 padding scale |
| `PressableButtonStyle`  | Shared scale + opacity tactile feedback |

---

## Test Suite

79 tests across 7 suites under Swift Testing with `ENABLE_TESTABILITY = YES`.

| Suite | Count | Coverage |
|---|---|---|
| `BatchSignViewModelTests` | 12 | Progress computation, counts, `hasActiveSigning`, `toggleExpanded`, `SignStatus` labels/icons |
| `CanvasResponseTests`     | 18 | Login probe, callback preservation, identity parsing, QR paths and query preservation, overlapping attempts, cancellation, 404s, redirects and destination checks |
| `AdaptiveLayoutTests`     | 10 | Phone and foldable layouts, hinge placement and scanner overlay bounds |
| `CookieHelperTests`       |  9 | Single / multiple / empty / equals-in-value parsing, custom domain, real-world cookie string |
| `UserSessionTests`        |  6 | UUID generation, `hasCredentials`, Codable round-trip (token exclusion verified), `Equatable` |
| `SessionRepositoryTests`  | 17 | CRUD, identity refresh and course membership, reload, credential write failures, nil-token removal, import / export round-trip, `selectedIds` persistence |
| `KeychainHelperTests`     |  7 | `SecItemAdd` / `Update` / `CopyMatching` / `Delete`, overwrite, empty value, special characters, `deleteAll` |

`SessionRepositoryTests` is annotated `@Suite(.serialized)` to prevent concurrent `UserDefaults` mutation. `KeychainHelperTests` uses per-case UUID-scoped keys for full concurrency safety.

---

## Build & Run

```bash
# Prerequisites
brew install xcodegen

# Generate Xcode project
xcodegen generate

# Open in Xcode
open TongJiCanvas.xcodeproj

# Run tests
xcodebuild test -scheme TongJiCanvas \
                -destination 'platform=iOS Simulator,name=iPhone 16'
```

The CI workflow (`.github/workflows/ci.yml`) regenerates the project with `xcodegen` and tests on the macOS-15 GitHub runner with ad-hoc signing, so a fresh checkout matches the CI environment without an Apple Developer account.

### TestFlight releases

Publishing a stable GitHub Release tagged `vMAJOR.MINOR.PATCH` on `main` runs **Release / TestFlight**. The workflow uses the source and build number from that tag. To send an existing release, run the workflow from `main` with its tag, for example `v1.2.1`. Use the same tag to resume an upload already recorded by Apple.

Set up an iOS app record for `com.yzx.tongji-canvas-ios` in App Store Connect. Add these secrets to the repository's `testflight` GitHub Actions environment.

| Secrets | Value |
| --- | --- |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY_BASE64` | An App Store Connect team API key with access to the app. Use a role with permission to manage TestFlight when submitting for beta review. Base64-encode the `.p8` key. |
| `IOS_DISTRIBUTION_P12_BASE64`, `IOS_P12_PASSWORD` | The Base64-encoded Apple Distribution `.p12` and its export password. |
| `IOS_PROFILE_BASE64` | The Base64-encoded App Store distribution profile for this bundle ID and certificate. |

Set the `TESTFLIGHT_EXTERNAL_GROUP_ID` environment variable to submit the processed build to Beta App Review for that external group. First complete the app's TestFlight information and beta review contact and sign-in details in App Store Connect. Leave the variable unset for upload and processing only. The workflow summary shows the Apple build and the beta review status. GitHub Releases provide source archives.

### Requirements

| Item                    | Version |
|---                      |---      |
| Xcode                   | 16.0+   |
| iOS Deployment Target   | 17.0    |
| Swift                   |  6.0    |
| Dependencies            | None    |

---

## Related Work

| Project | Platform | Concurrency Strategy |
|---|---|---|
| [TongJi_Canvas](https://github.com/mmmlllnnn/TongJi_Canvas)         | Android (Kotlin) | Sequential `CookieManager` mutation |
| [TongJi_Canvas_Web](https://github.com/mmmlllnnn/TongJi_Canvas_Web) | Web (JS)         | Single-user, URL-param–based |
| **This project**                                                    | iOS (Swift 6)    | Per-request header injection + `withTaskGroup` fan-out |

---

## Acknowledgements

The Android and Web reference implementations by [mmmlllnnn](https://github.com/mmmlllnnn) provided the initial problem analysis and endpoint documentation. This iOS port explores the same problem space under a different set of platform constraints and concurrency primitives.

The QR scanner's static close-range zoom compensation is ported under MIT from Paul Hudson's [twostraws/CodeScanner](https://github.com/twostraws/CodeScanner), itself derived from Apple's WWDC 2021 `AVCamBarcode` sample.

Built as an experiment in structured concurrency, HTTP client isolation, and credential storage patterns on Apple platforms.

---

## License

This project is provided for educational and research purposes.
