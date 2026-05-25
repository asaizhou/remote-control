# AGENTS.md

## Project

Remote Control is a Flutter + Node.js WebRTC remote desktop control MVP.

- `apps/client`: Flutter macOS unified client. The same app can run as Host or Controller.
- `apps/server`: Node.js TypeScript WebSocket signaling server.
- `docs`: task, plan, preview image, and simulated vibe-coding session export.

## Architecture Notes

- Keep UI, signaling, WebRTC, capture, and input injection separated.
- The server only handles signaling, room state, heartbeat, and peer lifecycle. Do not route media or control events through the server.
- Screen video must travel through WebRTC MediaStream.
- Mouse and keyboard control must travel through RTCDataChannel.
- Platform-specific code belongs behind service abstractions:
  - `apps/client/lib/services/capture/`
  - `apps/client/lib/services/input/`
  - `apps/client/lib/services/rtc/`
  - `apps/client/lib/services/signaling/`
- macOS native input injection is registered in `apps/client/macos/Runner/MainFlutterWindow.swift`.

## Development

Use pnpm for the Node workspace and Flutter tooling for the client.

```bash
pnpm install
pnpm dev:server
cd apps/client && flutter run -d macos
```

Run checks before committing:

```bash
pnpm --filter @remote-control/server lint
pnpm --filter @remote-control/server test
pnpm build:server
cd apps/client && flutter analyze
cd apps/client && flutter test
cd apps/client && flutter build macos --debug
```

## Documentation

Keep `README.md` interview-friendly:

- show the preview image from `docs/preview.png`
- explain the demo path
- explain the architecture
- explain future extension points
- keep setup commands current

Keep `docs/PLAN.md` aligned with the implementation and call out MVP limits honestly.

## Git Hygiene

- Do not commit generated build outputs, dependency folders, local IDE files, or Flutter ephemeral files.
- Keep commit messages in standard English conventional style, for example:
  - `feat: implement WebRTC remote control MVP`
  - `docs: add interview delivery plan`
  - `chore: add git ignore rules`
- Prefer focused commits when the task naturally splits into code, docs, and project hygiene.

