# ParcelTrace

A demo **multi-carrier package tracking** web app. Look up shipments, generate
test tracking numbers, and update package statuses — all in a clean, courier-style UI.

> ⚠️ **Demo / educational project.** ParcelTrace is an original, independent
> brand. It is **not affiliated with, and does not impersonate, any real
> courier** (FedEx, Amazon, AliExpress, eBay, DHL, UPS, USPS, etc.). No real
> carrier APIs are contacted and no real shipment data is used. Carrier names
> appear only as selectable labels for test packages.

## Features

- **Track view** — enter a tracking number to see a status pill, a From → To
  summary, an estimated-delivery date, a stage progress bar, and a full
  tracking-history timeline.
- **Manage view** — an admin panel to:
  - **Create** a test package for a chosen carrier (auto-generates a realistic
    dummy tracking number, or use your own).
  - **Update** a package's status by adding tracking events (location + note).
  - **View / delete** every stored package.
- **Multi-carrier** support: FedEx, Amazon, AliExpress, eBay, UPS, USPS, Royal Mail.
- **Carrier auto-detection** from tracking-number prefixes.
- **Sample data** loader to populate a few realistic shipments instantly.
- **Deep links** — share `index.html?track=NUMBER` to open straight to a result.

## How it works

- 100% static: plain HTML + CSS + vanilla JavaScript. No build step, no backend.
- All packages are stored in your browser via `localStorage`, so status updates
  persist between visits on the same device.

## Run it

Just open `index.html` in a browser, or serve the folder:

```bash
python3 -m http.server 8000
# then visit http://localhost:8000
```

## Test it end-to-end

1. Open the app and go to the **Manage** tab.
2. Click **Load sample data** (or create your own package — a dummy tracking
   number is generated for the carrier you pick).
3. Copy a tracking number, switch to the **Track** tab, paste it, and hit **Track**.
4. Back in **Manage**, add a status update (e.g. *Out for Delivery* → *Delivered*)
   and re-track the number to watch the timeline and progress bar change.

## Files

| File | Purpose |
|------|---------|
| `index.html` | Markup for the Track and Manage views |
| `styles.css` | Styling / courier-style theme |
| `app.js` | Tracking logic, storage, rendering |

## License

MIT
