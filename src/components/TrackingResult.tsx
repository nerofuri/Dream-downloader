import type { Shipment } from "../types";
import { STATUS_LABEL } from "../types";
import { formatDate, formatDateTime } from "../lib/format";
import { WorldMap } from "./WorldMap";
import { StatusStepper } from "./StatusStepper";
import { Timeline } from "./Timeline";

export function TrackingResult({ shipment }: { shipment: Shipment }) {
  const s = shipment;
  const delivered = s.status === "delivered";
  const latest = s.events[0];

  return (
    <div className="result">
      <div className="result__head">
        <div>
          <p className="result__eyebrow">Tracking number</p>
          <h2 className="result__number">{s.trackingNumber}</h2>
          <p className="result__service">{s.service}</p>
        </div>
        <div className={`result__status result__status--${s.status}`}>
          <span className="result__status-dot" />
          {STATUS_LABEL[s.status]}
        </div>
      </div>

      <div className="result__eta card">
        <div>
          <p className="eta__label">{delivered ? "Delivered" : "Estimated delivery"}</p>
          <p className="eta__value">{formatDate(s.estimatedDelivery)}</p>
        </div>
        <div className="eta__route">
          <div>
            <p className="eta__city">{s.origin.city}</p>
            <p className="eta__country">{s.origin.country}</p>
          </div>
          <span className="eta__line" aria-hidden="true" />
          <div className="eta__right">
            <p className="eta__city">{s.destination.city}</p>
            <p className="eta__country">{s.destination.country}</p>
          </div>
        </div>
      </div>

      <StatusStepper status={s.status} />

      <div className="result__grid">
        <div className="card card--map">
          <WorldMap shipment={s} />
          <p className="map__caption">
            Last scan: <strong>{latest.location.city}, {latest.location.country}</strong> ·{" "}
            {formatDateTime(latest.time)}
          </p>
        </div>

        <div className="card facts">
          <h3 className="facts__title">Shipment details</h3>
          <dl className="facts__list">
            <div><dt>Weight</dt><dd>{s.weightKg} kg</dd></div>
            <div><dt>Pieces</dt><dd>{s.pieces}</dd></div>
            <div><dt>Origin</dt><dd>{s.origin.city}, {s.origin.country}</dd></div>
            <div><dt>Destination</dt><dd>{s.destination.city}, {s.destination.country}</dd></div>
            <div><dt>Shipped</dt><dd>{formatDate(s.shippedAt)}</dd></div>
            <div><dt>Distance</dt><dd>{s.route.length - 1} legs</dd></div>
          </dl>
        </div>
      </div>

      <Timeline events={s.events} />
    </div>
  );
}
