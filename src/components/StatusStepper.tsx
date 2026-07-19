import type { Status } from "../types";

const STEPS: { id: Status; label: string }[] = [
  { id: "pre_transit", label: "Shipped" },
  { id: "in_transit", label: "In transit" },
  { id: "out_for_delivery", label: "Out for delivery" },
  { id: "delivered", label: "Delivered" },
];

const ORDER: Status[] = ["pre_transit", "in_transit", "out_for_delivery", "delivered"];

export function StatusStepper({ status }: { status: Status }) {
  if (status === "exception") {
    return (
      <div className="stepper stepper--exception">
        <span className="stepper__exclaim">!</span>
        <div>
          <strong>Delivery exception</strong>
          <p>There's a delay with this shipment. We're working to get it moving again.</p>
        </div>
      </div>
    );
  }

  const currentPos = ORDER.indexOf(status);
  return (
    <ol className="stepper" aria-label="Delivery progress">
      {STEPS.map((step, i) => {
        const reached = i <= currentPos;
        const active = i === currentPos;
        return (
          <li key={step.id} className={`step ${reached ? "step--done" : ""} ${active ? "step--active" : ""}`}>
            <span className="step__dot">{reached ? "✓" : i + 1}</span>
            <span className="step__label">{step.label}</span>
          </li>
        );
      })}
    </ol>
  );
}
