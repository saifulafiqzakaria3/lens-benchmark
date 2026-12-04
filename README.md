# Lens benchmark

One photo-feed app, **Lens**, built three times (SwiftUI, React Native with Expo, Flutter) from one spec and measured the same way on a real iPhone. The goal is a public, reproducible scorecard of which stack fits which kind of app.

**Status (4 Dec 2026):** release 1 (Feed, Photo detail, Lab) is being built. No measurements yet.

| Folder | What |
| --- | --- |
| `PLAN.md` | The project plan, exported from its Claude doc. Source of truth for rules |
| `spec/` | App, API and design spec, plus the stack-neutral build prompt |
| `server/` | Local mock API, image fixtures, WebSocket ticker |
| `apps/swiftui`, `apps/react-native`, `apps/flutter` | The three apps |
| `harness/` | XCUITest project that drives all three apps by bundle ID |
| `scripts/` | Build, run and parse scripts |
| `assets/lab/` | The shared 12 MP Lab test image |
| `journal/` | Build logs per stack (the AI build-effort data) |

## Quick start (Simulator, development)

```bash
cp local.env.example local.env
cd server && npm install && npm run fixtures:synthetic && npm start
```

Then see each app's `README.md`. Performance numbers only ever come from the real iPhone; see `PLAN.md`, "Test protocol".
