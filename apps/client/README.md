# Remote Control Client

Flutter macOS unified client for the WebRTC remote desktop MVP.

The same app can run in two roles:

- **Host**: shares the local screen and applies incoming mouse/keyboard events.
- **Controller**: renders the remote screen and sends control events through RTCDataChannel.

Most architecture notes live in the root `README.md` and `docs/PLAN.md`. Client-specific extension points are under `lib/services/`:

- `capture/`: screen capture abstraction
- `input/`: platform input injection abstraction
- `rtc/`: PeerConnection, MediaStream, DataChannel lifecycle
- `signaling/`: WebSocket signaling client

Run locally:

```bash
flutter run -d macos
```

Check before committing:

```bash
flutter analyze
flutter test
flutter build macos --debug
```

