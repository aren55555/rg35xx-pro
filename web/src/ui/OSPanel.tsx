import { Show, type JSX } from "@solidjs/web";

export interface OSPanelProps {
  title: string;
  badge?: string;
  headerRight?: JSX.Element;
  children: JSX.Element;
}

/** Crisp bordered console panel modeled directly on GAYMBOIII OS sysMenu modal. */
export function OSPanel(props: OSPanelProps) {
  return (
    <section class="gb-panel">
      <div class="gb-panel-head">
        <h2 class="gb-panel-title gb-pixel">{props.title}</h2>
        <Show when={props.badge}>
          <span class="gb-pill gb-pixel">{props.badge}</span>
        </Show>
        {props.headerRight}
      </div>
      <div class="gb-panel-body">{props.children}</div>
    </section>
  );
}
