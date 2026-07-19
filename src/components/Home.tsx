import { SearchBar } from "./SearchBar";
import { SAMPLE_TRACKING } from "../lib/tracking";

const FEATURES = [
  { icon: "🌍", title: "Worldwide coverage", body: "Track shipments across 220+ countries and territories in real time." },
  { icon: "🛰️", title: "Live map & scans", body: "Follow every hub scan on an interactive world map, from pickup to doorstep." },
  { icon: "⏱️", title: "Accurate ETAs", body: "Estimated delivery dates that update as your parcel moves." },
  { icon: "🔔", title: "Status at a glance", body: "Clear stages: shipped, in transit, out for delivery, delivered." },
];

interface Props {
  onTrack: (value: string) => void;
  error?: string | null;
}

export function Home({ onTrack, error }: Props) {
  return (
    <div className="home">
      <section className="hero">
        <p className="hero__eyebrow">GLOBAL PARCEL TRACKING</p>
        <h1 className="hero__title">
          Track your package,<br />anywhere on Earth.
        </h1>
        <p className="hero__sub">
          Enter your GlobeTrack number to see live status, a map of the journey,
          and a full scan-by-scan history.
        </p>
        <SearchBar onTrack={onTrack} />
        {error && <p className="hero__error">{error}</p>}
        <p className="hero__samples">
          Try a dummy number:{" "}
          {SAMPLE_TRACKING.map((t, i) => (
            <span key={t}>
              {i > 0 && " · "}
              <button className="linkbtn" onClick={() => onTrack(t)}>{t}</button>
            </span>
          ))}
        </p>
      </section>

      <section className="features">
        {FEATURES.map((f) => (
          <div key={f.title} className="feature card">
            <span className="feature__icon" aria-hidden="true">{f.icon}</span>
            <h3 className="feature__title">{f.title}</h3>
            <p className="feature__body">{f.body}</p>
          </div>
        ))}
      </section>
    </div>
  );
}
