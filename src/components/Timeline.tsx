import type { TrackingEvent } from "../types";
import { STATUS_LABEL } from "../types";
import { formatDay, formatTime } from "../lib/format";

export function Timeline({ events }: { events: TrackingEvent[] }) {
  return (
    <div className="timeline">
      <h3 className="timeline__title">Shipment history</h3>
      <ol className="timeline__list">
        {events.map((e, i) => (
          <li key={i} className={`tl ${i === 0 ? "tl--latest" : ""}`}>
            <div className="tl__when">
              <span className="tl__day">{formatDay(e.time)}</span>
              <span className="tl__time">{formatTime(e.time)}</span>
            </div>
            <div className="tl__marker">
              <span className={`tl__dot tl__dot--${e.status}`} />
            </div>
            <div className="tl__body">
              <p className="tl__desc">{e.description}</p>
              <p className="tl__meta">
                <span className={`tag tag--${e.status}`}>{STATUS_LABEL[e.status]}</span>
                <span className="tl__loc">
                  {e.location.city}, {e.location.country} · {e.location.code}
                </span>
              </p>
            </div>
          </li>
        ))}
      </ol>
    </div>
  );
}
