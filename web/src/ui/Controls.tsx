import { For, type JSX } from "@solidjs/web";
import { THEMES } from "./theme";

export interface ConsoleSliderProps {
  id: string;
  label: string;
  value: number;
  min: number;
  max: number;
  step?: number;
  unit?: string;
  onInput: (val: number) => void;
  onCommit?: (val: number) => void;
}

export function ConsoleSlider(props: ConsoleSliderProps) {
  const pct = () => {
    const span = Math.max(1, props.max - props.min);
    return Math.max(0, Math.min(100, ((props.value - props.min) / span) * 100));
  };
  const bg = () =>
    `linear-gradient(90deg, var(--slider-lo) 0%, var(--slider-hi) ${pct()}%, var(--slider-empty) ${pct()}%, var(--slider-empty) 100%)`;

  return (
    <div class="gb-slider-block">
      <div class="gb-slider-head">
        <label class="gb-slider-label" for={props.id}>
          {props.label}
        </label>
        <span class="gb-slider-val gb-pixel">
          {props.value}
          {props.unit ?? "%"}
        </span>
      </div>
      <input
        id={props.id}
        type="range"
        class="gb-range"
        min={props.min}
        max={props.max}
        step={props.step ?? 5}
        value={props.value}
        style={{ background: bg() }}
        onInput={(e) => props.onInput(Number(e.currentTarget.value))}
        onChange={(e) => props.onCommit?.(Number(e.currentTarget.value))}
      />
    </div>
  );
}

export interface ConsoleSwitchProps {
  checked: boolean;
  onChange: (checked: boolean) => void;
  ariaLabel?: string;
}

export function ConsoleSwitch(props: ConsoleSwitchProps) {
  return (
    <label class="gb-switch" aria-label={props.ariaLabel}>
      <input
        type="checkbox"
        checked={props.checked}
        onChange={(e) => props.onChange(e.currentTarget.checked)}
      />
      <span class="gb-switch-track" />
    </label>
  );
}

export interface ToggleRowProps {
  title: string;
  description?: string;
  checked: boolean;
  onChange: (checked: boolean) => void;
}

export function ToggleRow(props: ToggleRowProps) {
  return (
    <label class="gb-toggle-row">
      <div>
        <div class="gb-toggle-title">{props.title}</div>
        {props.description ? <div class="gb-toggle-desc">{props.description}</div> : null}
      </div>
      <ConsoleSwitch checked={props.checked} onChange={props.onChange} ariaLabel={props.title} />
    </label>
  );
}

export interface RadioOption<T extends string> {
  value: T;
  title: string;
  description: string;
}

export interface ConsoleRadioGroupProps<T extends string> {
  label: string;
  value: T;
  options: readonly RadioOption<T>[];
  onChange: (val: T) => void;
}

export function ConsoleRadioGroup<T extends string>(props: ConsoleRadioGroupProps<T>) {
  return (
    <div class="gb-field">
      <label>{props.label}</label>
      <div role="radiogroup" aria-label={props.label}>
        <For each={props.options}>
          {(opt) => {
            const active = () => props.value === opt.value;
            return (
              <div
                class={`gb-radio-card${active() ? " active" : ""}`}
                role="radio"
                aria-checked={active() ? "true" : "false"}
                tabindex={0}
                onClick={() => props.onChange(opt.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter" || e.key === " ") {
                    e.preventDefault();
                    props.onChange(opt.value);
                  }
                }}
              >
                <span class="gb-radio-dot" aria-hidden="true" />
                <div class="gb-radio-content">
                  <div class="gb-radio-head">
                    <div class="gb-radio-title">{opt.title}</div>
                    <span class="gb-radio-tag gb-pixel">SELECTED</span>
                  </div>
                  <div class="gb-radio-desc">{opt.description}</div>
                </div>
              </div>
            );
          }}
        </For>
      </div>
    </div>
  );
}

export interface ColorSwatchPickerProps {
  value: string;
  compact?: boolean;
  onChange: (protoKey: string, label: string) => void;
}

export function ColorSwatchPicker(props: ColorSwatchPickerProps) {
  if (props.compact) {
    return (
      <div class="gb-swatch-strip" role="radiogroup" aria-label="Console color theme">
        <For each={THEMES}>
          {(t) => {
            const active = () => props.value === t.protoKey;
            return (
              <button
                type="button"
                class={`gb-swatch-mini${active() ? " active" : ""}`}
                title={t.label}
                aria-label={t.label}
                aria-checked={active() ? "true" : "false"}
                onClick={() => props.onChange(t.protoKey, t.label)}
              >
                <span class="gb-swatch-mini-dot" style={{ background: t.swatch }} />
              </button>
            );
          }}
        </For>
      </div>
    );
  }
  return (
    <div class="gb-swatches" role="radiogroup" aria-label="Console color">
      <For each={THEMES}>
        {(t) => {
          const active = () => props.value === t.protoKey;
          return (
            <button
              type="button"
              class={`gb-swatch-btn gb-pixel${active() ? " active" : ""}`}
              aria-checked={active() ? "true" : "false"}
              onClick={() => props.onChange(t.protoKey, t.label)}
            >
              <span class="gb-swatch-dot" style={{ background: t.swatch }} />
              <span>{t.shortLabel}</span>
            </button>
          );
        }}
      </For>
    </div>
  );
}

export interface DockTab<T extends string> {
  id: T;
  icon: () => JSX.Element;
  label: string;
}

export interface ConsoleDockTabsProps<T extends string> {
  tabs: readonly DockTab<T>[];
  active: T;
  onChange: (id: T) => void;
}

export function ConsoleDockTabs<T extends string>(props: ConsoleDockTabsProps<T>) {
  return (
    <nav class="gb-dock-tabs" role="tablist">
      <For each={props.tabs}>
        {(tab) => (
          <button
            type="button"
            role="tab"
            aria-selected={props.active === tab.id ? "true" : "false"}
            class={`gb-tab gb-pixel${props.active === tab.id ? " active" : ""}`}
            onClick={() => props.onChange(tab.id)}
          >
            <span class="gb-tab-ico" aria-hidden="true">
              {tab.icon()}
            </span>
            <span>{tab.label}</span>
          </button>
        )}
      </For>
    </nav>
  );
}

export interface HeroStatProps {
  label: string;
  value: string;
  rightSlot?: JSX.Element;
}

export function HeroStat(props: HeroStatProps) {
  return (
    <div class="gb-hero-stat">
      <div>
        <div class="gb-hero-k gb-pixel">{props.label}</div>
        <div class="gb-hero-v gb-pixel">{props.value}</div>
      </div>
      {props.rightSlot}
    </div>
  );
}
