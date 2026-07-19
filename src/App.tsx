import { useCallback, useEffect, useState } from "react";
import { Home } from "./components/Home";
import { SearchBar } from "./components/SearchBar";
import { TrackingResult } from "./components/TrackingResult";
import { buildShipment, isValidTracking, normalize } from "./lib/tracking";
import type { Shipment } from "./types";
import "./App.css";

function readHash(): string {
  return decodeURIComponent(window.location.hash.replace(/^#\/?/, "")).trim();
}

export default function App() {
  const [shipment, setShipment] = useState<Shipment | null>(null);
  const [error, setError] = useState<string | null>(null);

  const track = useCallback((raw: string, updateHash = true) => {
    if (!isValidTracking(raw)) {
      setError("Please enter a valid tracking number (at least 6 characters).");
      setShipment(null);
      return;
    }
    setError(null);
    setShipment(buildShipment(raw));
    if (updateHash) window.location.hash = normalize(raw);
    window.scrollTo({ top: 0, behavior: "smooth" });
  }, []);

  // Load from URL hash on first paint and on back/forward navigation.
  useEffect(() => {
    const sync = () => {
      const h = readHash();
      if (h && isValidTracking(h)) {
        setShipment(buildShipment(h));
        setError(null);
      } else {
        setShipment(null);
      }
    };
    sync();
    window.addEventListener("hashchange", sync);
    return () => window.removeEventListener("hashchange", sync);
  }, []);

  function goHome() {
    window.location.hash = "";
    setShipment(null);
    setError(null);
  }

  return (
    <div className="app">
      <header className="nav">
        <button className="nav__brand" onClick={goHome} aria-label="GlobeTrack home">
          <span className="nav__mark" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="20" height="20">
              <circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" strokeWidth="2" />
              <path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18" fill="none"
                stroke="currentColor" strokeWidth="1.5" />
            </svg>
          </span>
          <span className="nav__name">Globe<strong>Track</strong></span>
        </button>
        {shipment && (
          <div className="nav__search">
            <SearchBar initial={shipment.trackingNumber} onTrack={track} size="compact" />
          </div>
        )}
      </header>

      <main className="main">
        {shipment ? (
          <TrackingResult shipment={shipment} />
        ) : (
          <Home onTrack={track} error={error} />
        )}
      </main>

      <footer className="site-footer">
        <p>
          <strong>GlobeTrack</strong> — a demo parcel-tracking website. Shipment
          data is simulated for demonstration; not affiliated with any real carrier.
        </p>
      </footer>
    </div>
  );
}
