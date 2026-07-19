# GlobeTrack

A demo **worldwide package-tracking website** — enter a tracking number to see
live status, an interactive world map of the shipment's journey, and a full
scan-by-scan history. Styled after global couriers like DHL, with its own
brand. Built with **React + TypeScript + Vite**.

**Live site:** https://nerofuri.github.io/Dream-downloader/

> Shipment data is **simulated** for demonstration. GlobeTrack is not affiliated
> with any real carrier. A deterministic engine turns any tracking number into a
> consistent, believable shipment, so every input "works" — try the dummy number
> `1234567890`.

## Features

- **Track any number** — live status, ETA, origin → destination.
- **Interactive world map** — the route is projected from real city
  coordinates, with completed legs highlighted, upcoming legs dashed, and a
  pulsing marker at the last scan.
- **Status stepper** — Shipped → In transit → Out for delivery → Delivered
  (plus an exception state).
- **Full scan history** — a timeline of every hub event with location and time.
- **Shareable links** — the tracking number lives in the URL hash
  (`/#GT4821990734`).
- **Light & dark themes**, responsive layout.

## Getting started

Requires Node 18+.

```bash
npm install
npm run dev        # http://localhost:5173/Dream-downloader/
```

## Scripts

| Command           | What it does                                         |
| ----------------- | ---------------------------------------------------- |
| `npm run dev`     | Start the Vite dev server with hot reload.           |
| `npm run build`   | Type-check and build a production bundle to `dist/`. |
| `npm run preview` | Serve the production build locally.                  |
| `npm run lint`    | Lint the source with oxlint.                         |

## Deployment

Pushing to `claude/new-project-setup-3ei8np` runs
[`.github/workflows/deploy-pages.yml`](.github/workflows/deploy-pages.yml),
which builds the site and publishes it to GitHub Pages.

The Vite `base` is set to `/Dream-downloader/` so assets resolve under the
project-pages sub-path. If you rename the repo or host it elsewhere, set the
`BASE_PATH` environment variable at build time.

## Project structure

```
src/
├─ App.tsx                 # Layout + hash-based routing
├─ types.ts                # Shipment / Status / City types
├─ data/cities.ts          # Global hub coordinates
├─ lib/
│  ├─ tracking.ts          # Deterministic shipment generator
│  └─ format.ts            # Date/time helpers
└─ components/
   ├─ Home.tsx             # Hero + search + features
   ├─ SearchBar.tsx        # Tracking-number input
   ├─ TrackingResult.tsx   # Result page composition
   ├─ WorldMap.tsx         # SVG route map
   ├─ StatusStepper.tsx    # Delivery progress
   └─ Timeline.tsx         # Scan history
```

## License

MIT
