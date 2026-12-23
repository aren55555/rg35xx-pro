import { Show, type JSX } from "@solidjs/web";

export interface ConsoleShellProps {
  badge: string;
  batteryPct?: number;
  charging?: boolean;
  rightSlot?: JSX.Element;
  toast?: string;
  toastError?: boolean;
  children: JSX.Element;
}

/** Exact 12x12 pixel 'G' emblem matching drawMiniEmblemG in cmd/runtime/library.go. */
export function PixelEmblemG() {
  return (
    <svg class="gb-emblem" viewBox="0 0 12 12" shape-rendering="crispEdges" aria-hidden="true">
      <rect x="0" y="0" width="12" height="12" fill="var(--pill-bg)" />
      <path d="M0 0h12v1H0zM0 11h12v1H0zM0 0h1v12H0zM11 0h1v12h-1z" fill="var(--mono-top)" />
      <rect x="2" y="2" width="8" height="2" fill="var(--word-rim)" />
      <rect x="2" y="2" width="2" height="8" fill="var(--mono-top)" />
      <rect x="2" y="8" width="8" height="2" fill="var(--mono-deep)" />
      <rect x="8" y="5" width="2" height="5" fill="var(--chrome)" />
      <rect x="6" y="5" width="4" height="2" fill="var(--chrome)" />
    </svg>
  );
}

export function ConsoleShell(props: ConsoleShellProps) {
  const clampedBatt = () => Math.max(4, Math.min(100, props.batteryPct ?? 0));
  const lowBatt = () => (props.batteryPct ?? 100) <= 20;

  return (
    <>
      <header class="gb-topbar">
        <div class="gb-topbar-inner">
          <div class="gb-brand">
            <PixelEmblemG />
            <span class="gb-brand-name gb-pixel">GAYMBOIII</span>
            <span class="gb-pill gb-pixel">{props.badge}</span>
          </div>
          <div class="gb-top-right">
            <Show when={props.batteryPct !== undefined && props.batteryPct >= 0}>
              <div class="gb-batt gb-mono">
                <span>
                  {props.charging ? "+" : ""}
                  {props.batteryPct}%
                </span>
                <span class="gb-batt-icon">
                  <span
                    class="gb-batt-fill"
                    style={{
                      width: `${clampedBatt()}%`,
                      background: lowBatt() ? "var(--danger)" : "var(--ok)",
                    }}
                  />
                </span>
              </div>
            </Show>
            {props.rightSlot}
          </div>
        </div>
      </header>
      <main class="gb-wrap">
        <Show when={props.toast !== undefined}>
          <div class={`gb-toast${props.toastError ? " err" : ""}`}>{props.toast}</div>
        </Show>
        {props.children}
      </main>
    </>
  );
}
