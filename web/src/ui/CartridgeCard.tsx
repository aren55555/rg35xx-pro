import { Show, type JSX } from "@solidjs/web";

export interface CartridgeCardProps {
  title: string;
  esrb: string;
  category: string;
  summary?: string;
  descriptors?: string[];
  coverUrl: string;
  dimmed?: boolean;
  rightSlot?: JSX.Element;
  footerSlot?: JSX.Element;
}

/** Molded-ridge cartridge card mirroring drawCartridgeCard in cmd/runtime/library.go. */
export function CartridgeCard(props: CartridgeCardProps) {
  const metaLine = () => {
    const parts = [props.category];
    if (props.descriptors && props.descriptors.length > 0) {
      parts.push(props.descriptors.join(", "));
    }
    return parts.filter(Boolean).join(" · ");
  };

  return (
    <article class={`gb-cart${props.dimmed ? " dimmed" : ""}`}>
      <div class="gb-cart-main">
        <img class="gb-cart-cover" src={props.coverUrl} alt={props.title} loading="lazy" />
        <div class="gb-cart-info">
          <div class="gb-cart-title">
            <span>{props.title}</span>
            <span class="gb-esrb gb-pixel">ESRB {props.esrb}</span>
          </div>
          <div class="gb-cart-meta">{metaLine()}</div>
          <Show when={props.summary}>
            <div class="gb-cart-meta" style={{ color: "var(--muted)" }}>
              {props.summary}
            </div>
          </Show>
        </div>
        {props.rightSlot}
      </div>
      <Show when={props.footerSlot}>
        <div class="gb-cart-footer">{props.footerSlot}</div>
      </Show>
    </article>
  );
}
