import { Show, type JSX } from "@solidjs/web";

export interface MiniCartridgeProps {
  title: string;
  coverUrl: string;
}

/**
 * Compact physical GAYMBOIII plastic cartridge thumbnail (notched top-right corner,
 * molded grip ribs, recessed GB pill, recessed sticker well, and bottom ▼ arrow).
 */
export function MiniCartridge(props: MiniCartridgeProps) {
  return (
    <div class="gb-phys-wrap gb-phys-mini" aria-hidden="true">
      <div class="gb-phys-border">
        <div class="gb-phys-body">
          <div class="gb-phys-top">
            <span class="gb-phys-ribs" />
            <span class="gb-phys-pill gb-pixel">GB</span>
            <span class="gb-phys-ribs" />
          </div>
          <div class="gb-phys-well">
            <img class="gb-phys-cover" src={props.coverUrl} alt={props.title} loading="lazy" />
          </div>
          <div class="gb-phys-arrow" />
        </div>
      </div>
    </div>
  );
}

export interface PhysicalCartridgeProps {
  title: string;
  esrb: string;
  category: string;
  version?: string;
  sizeKB?: number;
  summary?: string;
  descriptors?: string[];
  coverUrl: string;
  dimmed?: boolean;
  actionSlot?: JSX.Element;
}

/**
 * Full standing physical GAYMBOIII plastic game cartridge matching drawCartridgeCard
 * on the RG35XX Pro display 1:1 (notched top-right corner, grip ribs, embossed
 * GAYMBOIII oval nameplate, recessed 4:3 sticker pocket, side indents, and ▼ arrow).
 */
export function PhysicalCartridge(props: PhysicalCartridgeProps) {
  const descLine = () => {
    const parts: string[] = [];
    if (props.summary) parts.push(props.summary);
    if (props.descriptors && props.descriptors.length > 0) {
      parts.push(props.descriptors.join(", "));
    }
    return parts.join(" · ");
  };

  return (
    <article class={`gb-phys-wrap interactive${props.dimmed ? " dimmed" : ""}`}>
      <div class="gb-phys-border">
        <div class="gb-phys-body">
          <div class="gb-phys-top">
            <span class="gb-phys-ribs" />
            <span class="gb-phys-pill gb-pixel">GAYMBOIII</span>
            <span class="gb-phys-ribs" />
          </div>

          <div class="gb-phys-well">
            <img class="gb-phys-cover" src={props.coverUrl} alt={props.title} loading="lazy" />
          </div>

          <div class="gb-phys-title">{props.title}</div>

          <div class="gb-phys-badges">
            <span class="gb-esrb gb-pixel">ESRB {props.esrb}</span>
            <span class="gb-pill gb-pixel">{props.category}</span>
          </div>

          <Show when={descLine()}>
            <div class="gb-phys-summary">{descLine()}</div>
          </Show>

          <Show when={props.actionSlot}>
            <div class="gb-phys-actions">{props.actionSlot}</div>
          </Show>

          <Show when={props.version || props.sizeKB}>
            <div class="gb-sub gb-mono" style={{ "text-align": "center", "margin-top": "6px", "font-size": "0.66rem" }}>
              {props.version ? `v${props.version}` : ""}
              {props.version && props.sizeKB ? " · " : ""}
              {props.sizeKB ? `${props.sizeKB} KB` : ""}
            </div>
          </Show>

          <div class="gb-phys-arrow" aria-hidden="true" />
        </div>
      </div>
    </article>
  );
}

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

/**
 * Parent Portal cartridge row: displays an authentic MiniCartridge shell beside
 * the game's title, ESRB stamp, ON/OFF switch, and expandable Game Rules.
 */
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
        <MiniCartridge title={props.title} coverUrl={props.coverUrl} />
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
