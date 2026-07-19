import type { City, Shipment } from "../types";

// Equirectangular projection into a 360×180 viewBox (1 unit per degree).
const W = 360;
const H = 180;
const project = (c: City) => ({
  x: ((c.lng + 180) / 360) * W,
  y: ((90 - c.lat) / 180) * H,
});

// Quadratic arc between two points, bowed toward the top of the map.
function arcPath(a: { x: number; y: number }, b: { x: number; y: number }): string {
  const mx = (a.x + b.x) / 2;
  const my = (a.y + b.y) / 2;
  const dist = Math.hypot(b.x - a.x, b.y - a.y);
  const lift = Math.min(28, dist * 0.28);
  return `M ${a.x} ${a.y} Q ${mx} ${my - lift} ${b.x} ${b.y}`;
}

export function WorldMap({ shipment }: { shipment: Shipment }) {
  const pts = shipment.route.map(project);
  const current = pts[shipment.currentIndex];

  // Meridians / parallels for the graticule.
  const meridians = [];
  for (let lng = -150; lng <= 150; lng += 30) meridians.push(((lng + 180) / 360) * W);
  const parallels = [];
  for (let lat = -60; lat <= 60; lat += 30) parallels.push(((90 - lat) / 180) * H);

  return (
    <div className="map">
      <svg viewBox={`0 0 ${W} ${H}`} className="map__svg" role="img"
        aria-label={`Route from ${shipment.origin.city} to ${shipment.destination.city}`}>
        <defs>
          <radialGradient id="glow" cx="50%" cy="50%" r="50%">
            <stop offset="0%" stopColor="var(--accent)" stopOpacity="0.55" />
            <stop offset="100%" stopColor="var(--accent)" stopOpacity="0" />
          </radialGradient>
        </defs>

        {/* graticule */}
        <g className="map__grid">
          {meridians.map((x) => (
            <line key={`m${x}`} x1={x} y1={0} x2={x} y2={H} />
          ))}
          {parallels.map((y) => (
            <line key={`p${y}`} x1={0} y1={y} x2={W} y2={y} />
          ))}
        </g>

        {/* route segments */}
        {pts.slice(0, -1).map((p, i) => {
          const done = i < shipment.currentIndex;
          return (
            <path
              key={`seg${i}`}
              d={arcPath(p, pts[i + 1])}
              className={`map__route ${done ? "map__route--done" : "map__route--todo"}`}
            />
          );
        })}

        {/* city nodes */}
        {pts.map((p, i) => {
          const isEnd = i === 0 || i === pts.length - 1;
          return (
            <g key={`c${i}`}>
              <circle cx={p.x} cy={p.y} r={isEnd ? 2.6 : 1.9}
                className={`map__node ${i <= shipment.currentIndex ? "map__node--done" : ""}`} />
            </g>
          );
        })}

        {/* current location marker */}
        <circle cx={current.x} cy={current.y} r="12" fill="url(#glow)" />
        <circle cx={current.x} cy={current.y} r="3.4" className="map__here" />
        <circle cx={current.x} cy={current.y} r="3.4" className="map__here-pulse" />
      </svg>

      <div className="map__legend">
        <span className="map__pin map__pin--origin" /> {shipment.origin.city}
        {shipment.currentIndex < shipment.route.length - 1 && (
          <>
            <span className="map__arrow">→</span>
            <span className="map__pin map__pin--here" />{" "}
            {shipment.route[shipment.currentIndex].city}
          </>
        )}
        <span className="map__arrow">→</span>
        <span className="map__pin map__pin--dest" /> {shipment.destination.city}
      </div>
    </div>
  );
}
