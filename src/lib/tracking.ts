import { CITIES } from "../data/cities";
import type { City, Shipment, Status, TrackingEvent } from "../types";

const SERVICES = [
  "GlobeTrack Express Worldwide",
  "GlobeTrack Economy Select",
  "GlobeTrack Priority Air",
  "GlobeTrack Ground",
];

const DAY = 24 * 60 * 60 * 1000;
const HOUR = 60 * 60 * 1000;

// Deterministic 32-bit string hash → seed.
function hashString(input: string): number {
  let h = 2166136261;
  for (let i = 0; i < input.length; i++) {
    h ^= input.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

// Small deterministic PRNG (mulberry32) seeded from the tracking number.
function makeRng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const pick = <T>(rng: () => number, arr: T[]): T => arr[Math.floor(rng() * arr.length)];

// Great-circle distance in km (used to order plausible hub stops).
function distanceKm(a: City, b: City): number {
  const R = 6371;
  const toRad = (d: number) => (d * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const s =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(s));
}

function buildRoute(rng: () => number, origin: City, destination: City): City[] {
  // 1–2 intermediate hubs, ordered so the path roughly progresses toward the destination.
  const hubCount = 1 + Math.floor(rng() * 2);
  const candidates = CITIES.filter(
    (c) => c.code !== origin.code && c.code !== destination.code,
  );
  const hubs: City[] = [];
  for (let i = 0; i < hubCount; i++) {
    const c = pick(rng, candidates);
    if (!hubs.some((h) => h.code === c.code)) hubs.push(c);
  }
  hubs.sort((a, b) => distanceKm(destination, a) - distanceKm(destination, b));
  hubs.reverse(); // farthest-from-destination first
  return [origin, ...hubs, destination];
}

function eventDescription(status: Status, city: City, isFirst: boolean, isLast: boolean): string {
  if (status === "delivered") return `Delivered — signed for in ${city.city}`;
  if (status === "out_for_delivery") return `Out for delivery in ${city.city}`;
  if (status === "exception") return `Delivery exception — clearance delay in ${city.city}`;
  if (isFirst) return `Shipment picked up in ${city.city}`;
  if (isLast) return `Arrived at delivery facility in ${city.city}`;
  return `Processed at GlobeTrack hub in ${city.city}`;
}

export function normalize(tn: string): string {
  return tn.trim().toUpperCase().replace(/\s+/g, "");
}

export function isValidTracking(tn: string): boolean {
  return normalize(tn).length >= 6;
}

export function buildShipment(rawTracking: string): Shipment {
  const trackingNumber = normalize(rawTracking);
  const seed = hashString(trackingNumber);
  const rng = makeRng(seed);

  let origin = pick(rng, CITIES);
  let destination = pick(rng, CITIES);
  while (destination.code === origin.code) destination = pick(rng, CITIES);

  const route = buildRoute(rng, origin, destination);

  // Decide overall status from the seed.
  const roll = rng();
  let status: Status;
  if (roll < 0.12) status = "exception";
  else if (roll < 0.32) status = "delivered";
  else if (roll < 0.45) status = "out_for_delivery";
  else status = "in_transit";

  // How far along the route the latest scan is.
  const lastIndex = route.length - 1;
  let currentIndex: number;
  if (status === "delivered") currentIndex = lastIndex;
  else if (status === "out_for_delivery") currentIndex = lastIndex;
  else if (status === "exception") currentIndex = Math.max(1, lastIndex - 1);
  else currentIndex = 1 + Math.floor(rng() * Math.max(1, lastIndex - 1));

  const now = Date.now();
  const totalTransit = (2 + Math.floor(rng() * 6)) * DAY;
  const shippedAt = now - Math.floor(rng() * 4 * DAY) - DAY;
  const estimatedDelivery =
    status === "delivered" ? now - Math.floor(rng() * 2 * DAY) : shippedAt + totalTransit;

  // Build scan events from origin up to currentIndex, oldest → newest.
  const events: TrackingEvent[] = [];
  const stepGap = totalTransit / Math.max(1, lastIndex);
  for (let i = 0; i <= currentIndex; i++) {
    const city = route[i];
    let evStatus: Status = "in_transit";
    const isFirst = i === 0;
    const isLast = i === currentIndex;
    if (isFirst) evStatus = "pre_transit";
    if (isLast) {
      if (status === "delivered") evStatus = "delivered";
      else if (status === "out_for_delivery") evStatus = "out_for_delivery";
      else if (status === "exception") evStatus = "exception";
      else evStatus = "in_transit";
    }
    const jitter = Math.floor(rng() * 8 * HOUR);
    const time = shippedAt + i * stepGap + jitter;
    events.push({
      time,
      status: evStatus,
      location: city,
      description: eventDescription(evStatus, city, isFirst, isLast && status === "in_transit"),
    });
  }
  events.reverse(); // newest first

  return {
    trackingNumber,
    service: pick(rng, SERVICES),
    status,
    origin,
    destination,
    route,
    currentIndex,
    weightKg: Math.round((0.5 + rng() * 24) * 10) / 10,
    pieces: 1 + Math.floor(rng() * 4),
    shippedAt,
    estimatedDelivery,
    events,
  };
}

// A few dummy tracking numbers to try on the landing page. Any string of at
// least 6 characters produces a shipment, so these are just handy examples.
export const SAMPLE_TRACKING = ["GT4821990734", "GT7310558621", "1234567890"];
