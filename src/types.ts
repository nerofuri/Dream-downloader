export interface City {
  city: string;
  country: string;
  code: string; // 3-letter hub/airport-style code
  lat: number;
  lng: number;
}

export type Status =
  | "pre_transit"
  | "in_transit"
  | "out_for_delivery"
  | "delivered"
  | "exception";

export interface TrackingEvent {
  time: number; // epoch ms
  status: Status;
  location: City;
  description: string;
}

export interface Shipment {
  trackingNumber: string;
  service: string;
  status: Status;
  origin: City;
  destination: City;
  route: City[]; // origin ... hubs ... destination
  currentIndex: number; // index in route of the latest scan
  weightKg: number;
  pieces: number;
  shippedAt: number;
  estimatedDelivery: number;
  events: TrackingEvent[]; // newest first
}

export const STATUS_LABEL: Record<Status, string> = {
  pre_transit: "Pre-transit",
  in_transit: "In transit",
  out_for_delivery: "Out for delivery",
  delivered: "Delivered",
  exception: "Exception",
};
