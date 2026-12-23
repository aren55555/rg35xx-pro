import { createEffect, createSignal, onCleanup } from "solid-js";
import { For, Match, Show, Switch, render } from "@solidjs/web";
import {
  TbOutlineBellRinging,
  TbOutlineClock,
  TbOutlineDeviceGamepad2,
  TbOutlineDeviceNintendo,
  TbOutlineDownload,
  TbOutlinePower,
  TbOutlineShieldLock,
  TbOutlineUpload,
} from "solid-icons/tb";
import "../ui/console.css";
import { applyThemeToDocument, findTheme } from "../ui/theme";
import { ConsoleShell } from "../ui/ConsoleShell";
import { OSPanel } from "../ui/OSPanel";
import { CartridgeCard } from "../ui/CartridgeCard";
import {
  ColorSwatchPicker,
  ConsoleDockTabs,
  ConsoleRadioGroup,
  ConsoleSlider,
  ConsoleSwitch,
  HeroStat,
  ToggleRow,
  type DockTab,
  type RadioOption,
} from "../ui/Controls";
import {
  ParentRPCClient,
  encodeBytesProto,
  fmtCategory,
  fmtESRB,
  fmtTimer,
  minToTime,
  timeToMin,
  type AuthStatusResponse,
  type DeviceSettings,
  type DiscoveredCartridge,
  type InstalledCartridge,
  type StatusResponse,
  type TitlePolicy,
} from "./rpc";

type ViewMode = "loading" | "setup" | "locked" | "unlocked";
type TabID = "console" | "time" | "games" | "safety";
type NetMode = "NETWORK_MODE_OFFLINE_ONLY" | "NETWORK_MODE_LAN_COOP" | "NETWORK_MODE_PARENT_OTA";

const TABS: readonly DockTab<TabID>[] = [
  { id: "console", icon: () => <TbOutlineDeviceNintendo size={20} />, label: "Console" },
  { id: "time", icon: () => <TbOutlineClock size={20} />, label: "Time" },
  { id: "games", icon: () => <TbOutlineDeviceGamepad2 size={20} />, label: "Games" },
  { id: "safety", icon: () => <TbOutlineShieldLock size={20} />, label: "Safety" },
];

const WIFI_MODES: readonly RadioOption<NetMode>[] = [
  {
    value: "NETWORK_MODE_OFFLINE_ONLY",
    title: "Always Offline (Recommended)",
    description: "Safest everyday setting. Never connects to the internet.",
  },
  {
    value: "NETWORK_MODE_LAN_COOP",
    title: "Nearby Friends Only",
    description: "Local multiplayer on your home network, with no internet.",
  },
  {
    value: "NETWORK_MODE_PARENT_OTA",
    title: "Home Wi-Fi for New Games",
    description: "Connects to your Wi-Fi only while you're in Parent Mode to download games.",
  },
];

const WEEKDAY_OPTS = [
  [0, "No limit"],
  [15, "15 minutes"],
  [30, "30 minutes"],
  [45, "45 minutes"],
  [60, "1 hour"],
  [90, "1.5 hours"],
  [120, "2 hours"],
  [180, "3 hours"],
] as const;

const WEEKEND_OPTS = [
  [0, "No limit"],
  [30, "30 minutes"],
  [45, "45 minutes"],
  [60, "1 hour"],
  [90, "1.5 hours"],
  [120, "2 hours"],
  [180, "3 hours"],
  [240, "4 hours"],
] as const;

const GAME_LIMIT_OPTS = [
  [0, "Use daily limit"],
  [15, "15 min / day"],
  [30, "30 min / day"],
  [45, "45 min / day"],
  [60, "1 hour / day"],
] as const;

function readMeta(name: string, fallback = ""): string {
  return document.querySelector(`meta[name="${name}"]`)?.getAttribute("content") ?? fallback;
}

function isEditingInput(): boolean {
  const el = document.activeElement;
  if (!el) return false;
  const tag = el.tagName;
  if (tag === "SELECT" || tag === "TEXTAREA") return true;
  if (tag === "INPUT") {
    const t = ((el as HTMLInputElement).type || "").toLowerCase();
    return t === "text" || t === "password" || t === "number" || t === "time" || t === "range";
  }
  return false;
}

function PortalApp() {
  const token = readMeta("gb-token");
  const initialTheme = readMeta("gb-theme", "COLOR_THEME_PURPLE");

  // Paint the handheld's exact active colorway before first RPC resolves.
  applyThemeToDocument(initialTheme);

  const [view, setView] = createSignal<ViewMode>("loading");
  const [tab, setTab] = createSignal<TabID>("console");
  const [connState, setConnState] = createSignal<"ok" | "saving" | "danger" | "">("ok");
  const [connLabel, setConnLabel] = createSignal("LIVE");
  const [toast, setToast] = createSignal("");
  const [toastErr, setToastErr] = createSignal(false);

  // Live handheld status
  const [batteryPct, setBatteryPct] = createSignal(-1);
  const [charging, setCharging] = createSignal(false);
  const [consoleTime, setConsoleTime] = createSignal("--:--");
  const [sessionRemSec, setSessionRemSec] = createSignal(0);
  const [buildSha, setBuildSha] = createSignal("DEV");

  // Settings reactive state
  const [settings, setSettings] = createSignal<DeviceSettings | null>(null);
  const [theme, setTheme] = createSignal(initialTheme);
  const [brightness, setBrightness] = createSignal(80);
  const [volume, setVolume] = createSignal(50);
  const [muted, setMuted] = createSignal(false);
  const [weekdayMin, setWeekdayMin] = createSignal(0);
  const [weekendMin, setWeekendMin] = createSignal(0);
  const [bedEnabled, setBedEnabled] = createSignal(false);
  const [bedStart, setBedStart] = createSignal("20:00");
  const [bedEnd, setBedEnd] = createSignal("07:00");
  const [netMode, setNetMode] = createSignal<NetMode>("NETWORK_MODE_OFFLINE_ONLY");
  const [btEnabled, setBtEnabled] = createSignal(false);
  const [wifiSsid, setWifiSsid] = createSignal("");
  const [wifiPsk, setWifiPsk] = createSignal("");
  const [hasWifiPsk, setHasWifiPsk] = createSignal(false);
  const [catalogUrl, setCatalogUrl] = createSignal("");

  // Cartridges & discovery
  const [installed, setInstalled] = createSignal<InstalledCartridge[]>([]);
  const [discovered, setDiscovered] = createSignal<DiscoveredCartridge[]>([]);
  const [discoverMsg, setDiscoverMsg] = createSignal("");
  const [discoverErr, setDiscoverErr] = createSignal(false);

  // Passcode state
  const [passConfigured, setPassConfigured] = createSignal(false);
  const [unlockPass, setUnlockPass] = createSignal("");
  const [lockMsg, setLockMsg] = createSignal("");
  const [setupPass, setSetupPass] = createSignal("");
  const [setupConf, setSetupConf] = createSignal("");
  const [setupMsg, setSetupMsg] = createSignal("");
  const [curPass, setCurPass] = createSignal("");
  const [newPass, setNewPass] = createSignal("");
  const [confPass, setConfPass] = createSignal("");
  const [dlUrl, setDlUrl] = createSignal("");

  // Advanced add publisher inputs
  const [newPubId, setNewPubId] = createSignal("");
  const [newPubName, setNewPubName] = createSignal("");
  const [newPubKey, setNewPubKey] = createSignal("");
  const [newPubCat, setNewPubCat] = createSignal("");

  let toastTimer: number | undefined;
  let saveTimer: number | undefined;
  let pollTimer: number | undefined;
  let saveInFlight = false;
  let saveQueued = false;
  let queuedReason = "Saved";
  let lastKnownRev = 0;

  const client = new ParentRPCClient(token, () => {
    enterLocked("Please enter your parent passcode.");
  });
  setDlUrl(client.downloadSettingsUrl());

  createEffect(
    () => theme(),
    (t) => {
      applyThemeToDocument(t);
    }
  );

  onCleanup(() => {
    if (toastTimer !== undefined) window.clearTimeout(toastTimer);
    if (saveTimer !== undefined) window.clearTimeout(saveTimer);
    if (pollTimer !== undefined) window.clearInterval(pollTimer);
  });

  function notify(msg: string, isErr = false) {
    setToast(msg);
    setToastErr(isErr);
    if (toastTimer !== undefined) window.clearTimeout(toastTimer);
    if (msg && !isErr) {
      toastTimer = window.setTimeout(() => {
        if (toast() === msg) setToast("");
      }, 3200);
    }
  }

  function stopPolling() {
    if (pollTimer !== undefined) {
      window.clearInterval(pollTimer);
      pollTimer = undefined;
    }
  }

  function enterLocked(msg = "") {
    stopPolling();
    setLockMsg(msg);
    setConnState("");
    setConnLabel("LOCKED");
    setView("locked");
  }

  function enterSetup() {
    stopPolling();
    setSetupMsg("");
    setConnState("");
    setConnLabel("SETUP");
    setView("setup");
  }

  function enterUnlocked() {
    setConnState("ok");
    setConnLabel("LIVE");
    setDlUrl(client.downloadSettingsUrl());
    setView("unlocked");
    void loadSettings().then(() => {
      void refreshStatus();
      void loadCartridges();
    });
    if (pollTimer === undefined) {
      pollTimer = window.setInterval(() => void refreshStatus(), 2500);
    }
  }

  function hydrateFromSettings(ds: DeviceSettings) {
    setSettings(ds);
    lastKnownRev = Number(ds.revision ?? 0);
    setTheme(ds.display?.theme || "COLOR_THEME_PURPLE");
    setBrightness(ds.display?.brightnessPct ?? 80);
    setVolume(ds.audio?.volumePct ?? 50);
    setMuted(Boolean(ds.audio?.muted));
    setWeekdayMin(ds.playTime?.dailyLimitWeekdayMinutes ?? 0);
    setWeekendMin(ds.playTime?.dailyLimitWeekendMinutes ?? 0);
    setBedEnabled(Boolean(ds.playTime?.bedtime?.enabled));
    setBedStart(minToTime(ds.playTime?.bedtime?.startMinuteOfDay ?? 1200));
    setBedEnd(minToTime(ds.playTime?.bedtime?.endMinuteOfDay ?? 420));
    const m = (ds.network?.mode as NetMode | undefined) || "NETWORK_MODE_OFFLINE_ONLY";
    setNetMode(m);
    setBtEnabled(Boolean(ds.network?.bluetoothControllersEnabled));
    setWifiSsid(ds.network?.homeWifi?.ssid ?? "");
    setWifiPsk("");
    setHasWifiPsk(Boolean(ds.network?.homeWifi?.hasPsk));
    setCatalogUrl(ds.network?.updatePolicy?.catalogUrl ?? "");
  }

  function buildSettingsPayload(override?: (ds: DeviceSettings) => void): DeviceSettings {
    const base = structuredClone(settings() ?? {}) as DeviceSettings;
    base.display = { theme: theme(), brightnessPct: brightness() };
    base.audio = { volumePct: volume(), muted: muted() };
    base.playTime = {
      ...(base.playTime ?? {}),
      dailyLimitWeekdayMinutes: weekdayMin(),
      dailyLimitWeekendMinutes: weekendMin(),
      bedtime: {
        enabled: bedEnabled(),
        startMinuteOfDay: timeToMin(bedStart()),
        endMinuteOfDay: timeToMin(bedEnd()),
      },
    };
    const psk = wifiPsk();
    base.network = {
      ...(base.network ?? {}),
      mode: netMode(),
      bluetoothControllersEnabled: btEnabled(),
      homeWifi: {
        ssid: wifiSsid().trim(),
        psk,
        hasPsk: Boolean(psk || hasWifiPsk()),
      },
      updatePolicy: {
        ...(base.network?.updatePolicy ?? {}),
        catalogUrl: catalogUrl().trim(),
      },
    };
    override?.(base);
    return base;
  }

  function scheduleSave(delayMs: number, reason: string) {
    if (view() !== "unlocked" || !settings()) return;
    queuedReason = reason;
    if (saveTimer !== undefined) {
      window.clearTimeout(saveTimer);
      saveTimer = undefined;
    }
    setConnState("saving");
    setConnLabel("SAVING");
    if (delayMs <= 0) {
      void flushSave();
    } else {
      saveTimer = window.setTimeout(() => {
        saveTimer = undefined;
        void flushSave();
      }, delayMs);
    }
  }

  async function flushSave() {
    if (view() !== "unlocked" || !settings()) return;
    if (saveInFlight) {
      saveQueued = true;
      return;
    }
    saveInFlight = true;
    const reason = queuedReason || "Saved";
    const hadNewPsk = wifiPsk().length > 0;
    try {
      const res = await client.call<{ settings: DeviceSettings }>("UpdateSettings", {
        settings: buildSettingsPayload(),
      });
      const saved = res.settings ?? {};
      setSettings(saved);
      lastKnownRev = Number(saved.revision ?? 0);
      setHasWifiPsk(Boolean(saved.network?.homeWifi?.hasPsk));
      if (hadNewPsk && !saveQueued) {
        setWifiPsk("");
      }
      setConnState("ok");
      setConnLabel("LIVE");
      notify(reason);
    } catch (e) {
      setConnState("danger");
      setConnLabel("ERROR");
      notify(`Couldn't save: ${e instanceof Error ? e.message : String(e)}`, true);
    } finally {
      saveInFlight = false;
      if (saveQueued) {
        saveQueued = false;
        void flushSave();
      }
    }
  }

  async function loadSettings() {
    const res = await client.call<{ settings: DeviceSettings }>("GetSettings");
    hydrateFromSettings(res.settings ?? {});
  }

  async function loadCartridges() {
    try {
      const res = await client.call<{ cartridges?: InstalledCartridge[] }>("ListCartridges");
      setInstalled(res.cartridges ?? []);
    } catch {
      setInstalled([]);
    }
  }

  async function refreshStatus() {
    if (view() !== "unlocked") return;
    try {
      const s = await client.call<StatusResponse>("GetStatus");
      setBatteryPct(s.batteryPct ?? -1);
      setCharging(Boolean(s.charging));
      setConsoleTime(s.consoleTime || "--:--");
      setSessionRemSec(s.sessionRemainingSec ?? 0);
      setBuildSha(s.buildSha || "DEV");
      if (!saveInFlight && saveTimer === undefined) {
        setConnState("ok");
        setConnLabel("LIVE");
      }
      const remoteRev = Number(s.revision ?? 0);
      if (remoteRev > lastKnownRev && !saveInFlight && saveTimer === undefined && !isEditingInput()) {
        await loadSettings();
      } else if (s.theme && !saveInFlight && saveTimer === undefined) {
        const pal = findTheme(s.theme);
        if (pal.protoKey !== theme()) {
          setTheme(pal.protoKey);
        }
      }
    } catch {
      setConnState("danger");
      setConnLabel("OFFLINE");
    }
  }

  function mutateTitlePolicy(id: string, title: string, mut: (tp: TitlePolicy) => void, msg: string) {
    const cur = structuredClone(settings() ?? {}) as DeviceSettings;
    cur.titles = cur.titles ?? [];
    let tp = cur.titles.find((x) => x.id === id);
    if (!tp) {
      tp = { id, title, enabled: true, dailyLimitMinutes: 0, exemptFromDailyLimit: false };
      cur.titles.push(tp);
    }
    mut(tp);
    setSettings(cur);
    scheduleSave(0, msg);
  }

  function titlePolicyFor(id: string, fallbackEnabled: boolean): TitlePolicy {
    const found = settings()?.titles?.find((x) => x.id === id);
    return found ?? { id, enabled: fallbackEnabled, dailyLimitMinutes: 0, exemptFromDailyLimit: false };
  }

  async function handleUnlock(ev: SubmitEvent) {
    ev.preventDefault();
    const pass = unlockPass();
    if (!pass) return;
    setLockMsg("Checking passcode...");
    try {
      const res = await client.call<{ unlockToken?: string }>("UnlockParent", { passcode: pass });
      client.setUnlockToken(res.unlockToken ?? "");
      setUnlockPass("");
      setLockMsg("");
      enterUnlocked();
      notify("Welcome back!");
    } catch (e) {
      setLockMsg(e instanceof Error ? e.message : String(e));
    }
  }

  async function handleFirstSetup(ev: SubmitEvent) {
    ev.preventDefault();
    const nw = setupPass();
    const cf = setupConf();
    if (nw.trim().length < 4) {
      setSetupMsg("Passcode must be at least 4 characters.");
      return;
    }
    if (nw !== cf) {
      setSetupMsg("Passcodes do not match.");
      return;
    }
    setSetupMsg("Saving passcode...");
    try {
      const res = await client.call<{ passcodeConfigured?: boolean; unlockToken?: string }>(
        "SetParentPasscode",
        { currentPasscode: "", newPasscode: nw, disable: false }
      );
      setPassConfigured(Boolean(res.passcodeConfigured));
      client.setUnlockToken(res.unlockToken ?? "");
      setSetupPass("");
      setSetupConf("");
      setSetupMsg("");
      enterUnlocked();
      notify("Parent passcode set! Welcome to GAYMBOIII.");
    } catch (e) {
      setSetupMsg(e instanceof Error ? e.message : String(e));
    }
  }

  async function handleSavePasscode(ev: SubmitEvent) {
    ev.preventDefault();
    const nw = newPass();
    const cf = confPass();
    if (nw.trim().length < 4) {
      notify("Passcode must be at least 4 characters.", true);
      return;
    }
    if (nw !== cf) {
      notify("Passcodes do not match.", true);
      return;
    }
    if (passConfigured() && !curPass()) {
      notify("Enter your current passcode first.", true);
      return;
    }
    try {
      const res = await client.call<{ passcodeConfigured?: boolean; unlockToken?: string }>(
        "SetParentPasscode",
        { currentPasscode: curPass(), newPasscode: nw, disable: false }
      );
      setPassConfigured(Boolean(res.passcodeConfigured));
      client.setUnlockToken(res.unlockToken ?? "");
      setCurPass("");
      setNewPass("");
      setConfPass("");
      setDlUrl(client.downloadSettingsUrl());
      await Promise.all([loadSettings(), loadCartridges()]);
      notify("Parent passcode saved!");
    } catch (e) {
      notify(e instanceof Error ? e.message : String(e), true);
    }
  }

  async function handleRemovePasscode() {
    if (!curPass()) {
      notify("Enter your current passcode first.", true);
      return;
    }
    if (!window.confirm("Remove the Parent Passcode lock?")) return;
    try {
      const res = await client.call<{ passcodeConfigured?: boolean }>("SetParentPasscode", {
        currentPasscode: curPass(),
        disable: true,
      });
      setPassConfigured(Boolean(res.passcodeConfigured));
      client.setUnlockToken("");
      setCurPass("");
      setNewPass("");
      setConfPass("");
      setDlUrl(client.downloadSettingsUrl());
      await Promise.all([loadSettings(), loadCartridges()]);
      notify("Parent passcode removed");
    } catch (e) {
      notify(e instanceof Error ? e.message : String(e), true);
    }
  }

  async function syncClock() {
    const d = new Date();
    const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || "";
    try {
      const r = await client.call<{ consoleTime?: string }>("SyncClock", {
        unixSec: String(Math.floor(d.getTime() / 1000)),
        tzOffsetMinutes: d.getTimezoneOffset(),
        timezone: tz,
      });
      notify(`Console clock matched to your phone (${r.consoleTime || "OK"})`);
      await loadSettings();
      await refreshStatus();
    } catch {
      notify("Couldn't sync clock", true);
    }
  }

  async function pingConsole() {
    try {
      await client.call("Ping");
      notify("Chime played on GAYMBOIII!");
    } catch {
      notify("Couldn't reach console", true);
    }
  }

  async function adjustSession(addMinutes: number, clear: boolean) {
    try {
      const r = await client.call<{ sessionRemainingSec?: number }>("AdjustSession", {
        addMinutes,
        clear,
      });
      notify(clear ? "Play timer cleared" : `Added +${addMinutes} min (${fmtTimer(r.sessionRemainingSec)})`);
      await loadSettings();
      await refreshStatus();
    } catch {
      notify("Couldn't update timer", true);
    }
  }

  async function discoverGames() {
    setDiscoverErr(false);
    setDiscoverMsg("Checking for games...");
    notify("Checking for new games...");
    try {
      const res = await client.call<{
        cartridges?: DiscoveredCartridge[];
        errors?: Array<{ error?: string }>;
      }>("DiscoverCartridges", { catalogUrl: "" });
      const items = res.cartridges ?? [];
      setDiscovered(items);
      if (items.length === 0) {
        if ((res.errors ?? []).length > 0) {
          setDiscoverErr(true);
          setDiscoverMsg(
            "Couldn't reach the game feed. Enable Home Wi-Fi for New Games on the Safety tab first."
          );
          notify("Connect Home Wi-Fi to browse new games", true);
        } else {
          setDiscoverMsg("All available games are already up to date.");
          notify("No new games found");
        }
      } else {
        setDiscoverMsg("");
        notify(`Found ${items.length} ${items.length === 1 ? "game" : "games"}`);
      }
    } catch {
      setDiscoverErr(true);
      setDiscoverMsg("Couldn't check for games right now.");
      notify("Couldn't check for games", true);
    }
  }

  async function installRemote(catUrl: string, id: string, title: string) {
    notify(`Downloading ${title}...`);
    try {
      const res = await client.call<{ cartridge?: InstalledCartridge }>("InstallRemoteCartridge", {
        catalogUrl: catUrl,
        cartridgeId: id,
      });
      notify(`Added ${res.cartridge?.manifest?.title || title}!`);
      await Promise.all([loadCartridges(), loadSettings(), discoverGames()]);
    } catch (e) {
      notify(`Couldn't add game: ${e instanceof Error ? e.message : String(e)}`, true);
    }
  }

  async function uploadCartridgeFile(file?: File) {
    if (!file) return;
    notify(`Adding ${file.name}...`);
    try {
      const buf = await file.arrayBuffer();
      await client.callBinary("InstallCartridge", encodeBytesProto(buf, file.name));
      notify(`Added ${file.name} to console!`);
      await Promise.all([loadCartridges(), loadSettings()]);
    } catch (e) {
      notify(`Couldn't add game: ${e instanceof Error ? e.message : String(e)}`, true);
    }
  }

  async function removeCartridge(id: string, title: string) {
    if (!window.confirm(`Remove ${title} from GAYMBOIII? Saved progress will be kept.`)) return;
    try {
      await client.call("UninstallCartridge", { id, deleteSaves: false });
      notify(`Removed ${title}`);
      await Promise.all([loadCartridges(), loadSettings()]);
    } catch (e) {
      notify(`Couldn't remove game: ${e instanceof Error ? e.message : String(e)}`, true);
    }
  }

  async function addPublisher() {
    const id = newPubId().trim().toLowerCase();
    const name = newPubName().trim() || id;
    const key = newPubKey().trim().toLowerCase();
    const cat = newPubCat().trim();
    if (!id || !/^[0-9a-f]{64}$/.test(key)) {
      notify("Enter a publisher ID and valid 64-character key.", true);
      return;
    }
    try {
      const payload = buildSettingsPayload((ds) => {
        ds.network = ds.network ?? {};
        ds.network.updatePolicy = ds.network.updatePolicy ?? {};
        const pubs = ds.network.updatePolicy.publishers ?? [];
        pubs.push({ id, name, ed25519PubkeyHex: key, catalogUrl: cat, enabled: true, builtin: false });
        ds.network.updatePolicy.publishers = pubs;
      });
      const res = await client.call<{ settings: DeviceSettings }>("UpdateSettings", { settings: payload });
      hydrateFromSettings(res.settings);
      setNewPubId("");
      setNewPubName("");
      setNewPubKey("");
      setNewPubCat("");
      notify(`Added publisher ${name}`);
    } catch (e) {
      notify(`Couldn't add publisher: ${e instanceof Error ? e.message : String(e)}`, true);
    }
  }

  async function removePublisher(idx: number) {
    try {
      const payload = buildSettingsPayload((ds) => {
        const pubs = ds.network?.updatePolicy?.publishers;
        if (!pubs || pubs[idx]?.builtin) return;
        pubs.splice(idx, 1);
      });
      const res = await client.call<{ settings: DeviceSettings }>("UpdateSettings", { settings: payload });
      hydrateFromSettings(res.settings);
      notify("Removed publisher");
    } catch (e) {
      notify(`Couldn't remove publisher: ${e instanceof Error ? e.message : String(e)}`, true);
    }
  }

  function togglePublisher(idx: number, enabled: boolean) {
    const cur = structuredClone(settings() ?? {}) as DeviceSettings;
    const pubs = cur.network?.updatePolicy?.publishers;
    if (!pubs || !pubs[idx]) return;
    pubs[idx].enabled = enabled;
    setSettings(cur);
    scheduleSave(0, "Publisher list updated");
  }

  async function uploadBackup(file?: File) {
    if (!file) return;
    try {
      const buf = await file.arrayBuffer();
      await client.callBinary("ImportSettingsBinary", encodeBytesProto(buf));
      await loadSettings();
      notify("Settings backup restored!");
    } catch (e) {
      notify(`Restore failed: ${e instanceof Error ? e.message : String(e)}`, true);
    }
  }

  async function disconnect() {
    try {
      await client.call("Disconnect");
      stopPolling();
      setConnState("danger");
      setConnLabel("OFFLINE");
      notify("Wi-Fi turned off. You can close this page.");
    } catch {
      notify("Wi-Fi turned off.");
    }
  }

  // Boot auth check
  void (async () => {
    try {
      const st = await client.call<AuthStatusResponse>("GetAuthStatus");
      setPassConfigured(Boolean(st.passcodeConfigured));
      if (st.passcodeConfigured && !st.unlocked) {
        const msg =
          st.lockoutRemainingSec && st.lockoutRemainingSec > 0
            ? `Too many tries. Please wait ${st.lockoutRemainingSec}s.`
            : "";
        enterLocked(msg);
      } else if (!st.passcodeConfigured) {
        enterSetup();
      } else {
        enterUnlocked();
      }
    } catch {
      setConnState("danger");
      setConnLabel("OFFLINE");
      notify("Couldn't reach GAYMBOIII. Check your Wi-Fi connection.", true);
    }
  })();

  let cartFileInput: HTMLInputElement | undefined;
  let pbFileInput: HTMLInputElement | undefined;
  let scrollEl: HTMLElement | undefined;

  function switchTab(next: TabID) {
    setTab(next);
    if (scrollEl) scrollEl.scrollTop = 0;
  }

  const activeThemeLabel = () => findTheme(theme()).label;
  const showWifiBox = () => netMode() !== "NETWORK_MODE_OFFLINE_ONLY" || wifiSsid().trim() !== "";
  const publishers = () => settings()?.network?.updatePolicy?.publishers ?? [];

  return (
    <ConsoleShell
      badge="PARENT"
      fixedViewport
      scrollRef={(el) => {
        scrollEl = el;
      }}
      batteryPct={view() === "unlocked" ? batteryPct() : -1}
      charging={charging()}
      toast={toast()}
      toastError={toastErr()}
      rightSlot={
        <span class={`gb-pill gb-pixel ${connState()}`}>
          <span class="gb-dot" />
          <span>{connLabel()}</span>
        </span>
      }
      footerSlot={
        <Show when={view() === "unlocked"}>
          <ConsoleDockTabs tabs={TABS} active={tab()} onChange={switchTab} />
        </Show>
      }
    >
      <Switch>
        <Match when={view() === "loading"}>
          <OSPanel title="Connecting" badge="WAIT">
            <p class="gb-help">Checking your GAYMBOIII connection...</p>
          </OSPanel>
        </Match>

        <Match when={view() === "locked"}>
          <OSPanel title="Parent Passcode" badge="LOCKED">
            <p class="gb-help">
              Enter your parent passcode to manage games, play time, and console settings.
            </p>
            <form onSubmit={handleUnlock} autocomplete="on">
              <input
                type="text"
                name="username"
                value="gaymboiii-parent"
                autocomplete="username"
                style={{ position: "absolute", left: "-9999px", width: "1px", height: "1px", opacity: 0 }}
                tabindex={-1}
                aria-hidden="true"
              />
              <div class="gb-field">
                <label for="inUnlockPass">Passcode</label>
                <input
                  id="inUnlockPass"
                  class="gb-input"
                  type="password"
                  name="password"
                  autocomplete="current-password"
                  placeholder="Enter your passcode"
                  value={unlockPass()}
                  onInput={(e) => setUnlockPass(e.currentTarget.value)}
                  required
                />
              </div>
              <div class="gb-row">
                <button type="submit" class="gb-btn primary gb-pixel">
                  UNLOCK
                </button>
              </div>
              <Show when={lockMsg()}>
                <div class="gb-sub" style={{ color: "#ffb8c6", "margin-top": "8px" }}>
                  {lockMsg()}
                </div>
              </Show>
            </form>
          </OSPanel>
        </Match>

        <Match when={view() === "setup"}>
          <OSPanel title="Create Parent Passcode" badge="FIRST SETUP">
            <p class="gb-help">
              Welcome! Create a parent passcode so kids can't change play limits, Wi-Fi settings, or
              games on this GAYMBOIII. Your phone can save it for 1-tap Face ID or Touch ID next time.
            </p>
            <form onSubmit={handleFirstSetup} autocomplete="on">
              <input
                type="text"
                name="username"
                value="gaymboiii-parent"
                autocomplete="username"
                style={{ position: "absolute", left: "-9999px", width: "1px", height: "1px", opacity: 0 }}
                tabindex={-1}
                aria-hidden="true"
              />
              <div class="gb-field">
                <label for="inSetupPass">Choose a Passcode (4+ characters)</label>
                <input
                  id="inSetupPass"
                  class="gb-input"
                  type="password"
                  name="new-password"
                  autocomplete="new-password"
                  placeholder="e.g. a PIN or short phrase"
                  value={setupPass()}
                  onInput={(e) => setSetupPass(e.currentTarget.value)}
                  required
                />
              </div>
              <div class="gb-field">
                <label for="inSetupConf">Confirm Passcode</label>
                <input
                  id="inSetupConf"
                  class="gb-input"
                  type="password"
                  name="confirm-password"
                  autocomplete="new-password"
                  placeholder="Enter passcode again"
                  value={setupConf()}
                  onInput={(e) => setSetupConf(e.currentTarget.value)}
                  required
                />
              </div>
              <div class="gb-row" style={{ "margin-top": "12px" }}>
                <button type="submit" class="gb-btn primary gb-pixel">
                  SAVE PASSCODE &amp; CONTINUE
                </button>
              </div>
              <Show when={setupMsg()}>
                <div class="gb-sub" style={{ color: "#ffb8c6", "margin-top": "8px" }}>
                  {setupMsg()}
                </div>
              </Show>
              <div style={{ "text-align": "center", "margin-top": "10px" }}>
                <button
                  type="button"
                  class="gb-btn sm ghost"
                  onClick={() => {
                    enterUnlocked();
                    notify("You can set a parent passcode anytime on the Safety tab.");
                  }}
                >
                  Skip for now
                </button>
              </div>
            </form>
          </OSPanel>
        </Match>

        <Match when={view() === "unlocked"}>
          <Switch>
            <Match when={tab() === "console"}>
              <OSPanel title="Look & Sound" badge={activeThemeLabel()}>
                <div class="gb-slider-head" style={{ "margin-bottom": "8px" }}>
                  <span class="gb-slider-label">Console Color</span>
                </div>
                <div style={{ "margin-bottom": "14px" }}>
                  <ColorSwatchPicker
                    value={theme()}
                    onChange={(protoKey, label) => {
                      setTheme(protoKey);
                      scheduleSave(0, `Switched color to ${label}`);
                    }}
                  />
                </div>
                <ConsoleSlider
                  id="inBri"
                  label="Screen Brightness"
                  min={10}
                  max={100}
                  step={5}
                  value={brightness()}
                  onInput={(v) => {
                    setBrightness(v);
                    scheduleSave(150, `Brightness set to ${v}%`);
                  }}
                  onCommit={(v) => {
                    setBrightness(v);
                    scheduleSave(0, `Brightness set to ${v}%`);
                  }}
                />
                <ConsoleSlider
                  id="inVol"
                  label="Speaker Volume"
                  min={0}
                  max={100}
                  step={5}
                  value={volume()}
                  onInput={(v) => {
                    setVolume(v);
                    scheduleSave(150, `Volume set to ${v}%`);
                  }}
                  onCommit={(v) => {
                    setVolume(v);
                    scheduleSave(0, `Volume set to ${v}%`);
                  }}
                />
                <ToggleRow
                  title="Mute Speaker"
                  description="Silence all game and menu sounds"
                  checked={muted()}
                  onChange={(c) => {
                    setMuted(c);
                    scheduleSave(0, c ? "Speaker muted" : "Speaker unmuted");
                  }}
                />
              </OSPanel>

              <OSPanel title="Quick Tools" badge={consoleTime()}>
                <p class="gb-help">
                  Keep the console clock accurate for bedtime and daily limits, or play a chime to
                  test the connection.
                </p>
                <div class="gb-row">
                  <button type="button" class="gb-btn primary" onClick={syncClock}>
                    <TbOutlineClock size={17} />
                    <span>Match Phone Clock</span>
                  </button>
                  <button type="button" class="gb-btn" onClick={pingConsole}>
                    <TbOutlineBellRinging size={17} />
                    <span>Play Chime</span>
                  </button>
                </div>
              </OSPanel>
            </Match>

            <Match when={tab() === "time"}>
              <OSPanel title="Play Timer" badge={sessionRemSec() > 0 ? "ACTIVE" : "OFF"}>
                <HeroStat
                  label="Time Remaining"
                  value={fmtTimer(sessionRemSec())}
                  rightSlot={
                    <Show when={sessionRemSec() > 0}>
                      <button
                        type="button"
                        class="gb-btn sm"
                        onClick={() => adjustSession(0, true)}
                      >
                        Clear
                      </button>
                    </Show>
                  }
                />
                <div class="gb-row">
                  <button
                    type="button"
                    class="gb-btn primary"
                    onClick={() => adjustSession(15, false)}
                  >
                    +15 min
                  </button>
                  <button
                    type="button"
                    class="gb-btn primary"
                    onClick={() => adjustSession(30, false)}
                  >
                    +30 min
                  </button>
                  <button
                    type="button"
                    class="gb-btn primary"
                    onClick={() => adjustSession(60, false)}
                  >
                    +1 hour
                  </button>
                </div>
              </OSPanel>

              <OSPanel title="Daily Limits">
                <p class="gb-help">
                  Choose how long kids can play each day. Learning games can be exempted on the Games
                  tab.
                </p>
                <div class="gb-grid2">
                  <div class="gb-field">
                    <label for="inWeekday">School Days (Mon–Fri)</label>
                    <select
                      id="inWeekday"
                      class="gb-select"
                      value={String(weekdayMin())}
                      onChange={(e) => {
                        setWeekdayMin(Number(e.currentTarget.value));
                        scheduleSave(0, "School-day limit updated");
                      }}
                    >
                      <For each={WEEKDAY_OPTS}>
                        {([val, lbl]) => <option value={String(val)}>{lbl}</option>}
                      </For>
                      <Show
                        when={
                          weekdayMin() > 0 && !WEEKDAY_OPTS.some(([val]) => val === weekdayMin())
                        }
                      >
                        <option value={String(weekdayMin())}>{weekdayMin()} minutes</option>
                      </Show>
                    </select>
                  </div>
                  <div class="gb-field">
                    <label for="inWeekend">Weekends (Sat–Sun)</label>
                    <select
                      id="inWeekend"
                      class="gb-select"
                      value={String(weekendMin())}
                      onChange={(e) => {
                        setWeekendMin(Number(e.currentTarget.value));
                        scheduleSave(0, "Weekend limit updated");
                      }}
                    >
                      <For each={WEEKEND_OPTS}>
                        {([val, lbl]) => <option value={String(val)}>{lbl}</option>}
                      </For>
                      <Show
                        when={
                          weekendMin() > 0 && !WEEKEND_OPTS.some(([val]) => val === weekendMin())
                        }
                      >
                        <option value={String(weekendMin())}>{weekendMin()} minutes</option>
                      </Show>
                    </select>
                  </div>
                </div>
              </OSPanel>

              <OSPanel title="Bedtime">
                <ToggleRow
                  title="Quiet Hours at Bedtime"
                  description="Pause gameplay overnight"
                  checked={bedEnabled()}
                  onChange={(c) => {
                    setBedEnabled(c);
                    scheduleSave(0, c ? "Bedtime enabled" : "Bedtime turned off");
                  }}
                />
                <div
                  class={`gb-grid2${bedEnabled() ? "" : " gb-muted-block"}`}
                  style={{ "margin-top": "12px" }}
                >
                  <div class="gb-field">
                    <label for="inBedStart">Bedtime Starts</label>
                    <input
                      id="inBedStart"
                      class="gb-input"
                      type="time"
                      value={bedStart()}
                      onChange={(e) => {
                        setBedStart(e.currentTarget.value);
                        scheduleSave(0, "Bedtime schedule updated");
                      }}
                    />
                  </div>
                  <div class="gb-field">
                    <label for="inBedEnd">Morning Wake-Up</label>
                    <input
                      id="inBedEnd"
                      class="gb-input"
                      type="time"
                      value={bedEnd()}
                      onChange={(e) => {
                        setBedEnd(e.currentTarget.value);
                        scheduleSave(0, "Bedtime schedule updated");
                      }}
                    />
                  </div>
                </div>
              </OSPanel>
            </Match>

            <Match when={tab() === "games"}>
              <OSPanel
                title="On This Console"
                badge={`${installed().length} ${installed().length === 1 ? "GAME" : "GAMES"}`}
              >
                <Show
                  when={installed().length > 0}
                  fallback={
                    <div class="gb-sub">
                      No games installed yet. Tap Check for New Games below to add some.
                    </div>
                  }
                >
                  <For each={installed()}>
                    {(c) => {
                      const m = c.manifest ?? { id: "" };
                      const title = m.title || m.id;
                      const policy = () => titlePolicyFor(m.id, c.enabled !== false);
                      const curLim = () => policy().dailyLimitMinutes ?? 0;
                      return (
                        <CartridgeCard
                          title={title}
                          esrb={fmtESRB(m.esrbRating)}
                          category={fmtCategory(m.category)}
                          descriptors={m.contentDescriptors}
                          coverUrl={c.coverUrl ?? ""}
                          dimmed={!policy().enabled}
                          rightSlot={
                            <ConsoleSwitch
                              ariaLabel={`Show ${title} on console`}
                              checked={Boolean(policy().enabled)}
                              onChange={(en) =>
                                mutateTitlePolicy(
                                  m.id,
                                  title,
                                  (tp) => {
                                    tp.enabled = en;
                                  },
                                  `${en ? "Showing" : "Hidden"} ${title}`
                                )
                              }
                            />
                          }
                          footerSlot={
                            <details class="gb-details">
                              <summary>
                                <span>Game Rules &amp; Options</span>
                                <span>▾</span>
                              </summary>
                              <div style={{ "margin-top": "10px" }}>
                                <ToggleRow
                                  title="Learning Game"
                                  description="Does not count against daily play limit"
                                  checked={Boolean(policy().exemptFromDailyLimit)}
                                  onChange={(ex) =>
                                    mutateTitlePolicy(
                                      m.id,
                                      title,
                                      (tp) => {
                                        tp.exemptFromDailyLimit = ex;
                                      },
                                      `${title} ${ex ? "set as unlimited learning game" : "counts toward daily limit"}`
                                    )
                                  }
                                />
                                <div
                                  class="gb-row"
                                  style={{ "justify-content": "space-between", "margin-top": "10px" }}
                                >
                                  <div style={{ flex: "1 1 160px" }}>
                                    <select
                                      class="gb-select"
                                      value={String(curLim())}
                                      onChange={(e) => {
                                        const v = Number(e.currentTarget.value);
                                        mutateTitlePolicy(
                                          m.id,
                                          title,
                                          (tp) => {
                                            tp.dailyLimitMinutes = v;
                                          },
                                          `Updated daily limit for ${title}`
                                        );
                                      }}
                                    >
                                      <For each={GAME_LIMIT_OPTS}>
                                        {([v, lbl]) => <option value={String(v)}>{lbl}</option>}
                                      </For>
                                      <Show
                                        when={
                                          curLim() > 0 &&
                                          !GAME_LIMIT_OPTS.some(([v]) => v === curLim())
                                        }
                                      >
                                        <option value={String(curLim())}>{curLim()} min / day</option>
                                      </Show>
                                    </select>
                                  </div>
                                  <button
                                    type="button"
                                    class="gb-btn danger sm"
                                    onClick={() => removeCartridge(m.id, title)}
                                  >
                                    Remove
                                  </button>
                                </div>
                              </div>
                            </details>
                          }
                        />
                      );
                    }}
                  </For>
                </Show>
              </OSPanel>

              <OSPanel title="Get More Games">
                <p class="gb-help">
                  Browse verified games from your RSS game feeds, or install a game file saved on your
                  phone.
                </p>
                <div class="gb-row" style={{ "margin-bottom": "12px" }}>
                  <button type="button" class="gb-btn primary" onClick={discoverGames}>
                    <TbOutlineDownload size={17} />
                    <span>Check for New Games</span>
                  </button>
                  <button
                    type="button"
                    class="gb-btn"
                    onClick={() => cartFileInput?.click()}
                  >
                    <TbOutlineUpload size={17} />
                    <span>Add Game File</span>
                  </button>
                  <input
                    ref={cartFileInput}
                    type="file"
                    accept=".gz,.tgz,.gbcart.tar.gz,application/gzip,application/octet-stream"
                    style={{ display: "none" }}
                    onChange={(e) => {
                      void uploadCartridgeFile(e.currentTarget.files?.[0]);
                      e.currentTarget.value = "";
                    }}
                  />
                </div>
                <Show when={discoverMsg()}>
                  <div
                    class="gb-sub"
                    style={{
                      color: discoverErr() ? "#ffb8c6" : "var(--muted)",
                      "margin-bottom": "8px",
                    }}
                  >
                    {discoverMsg()}
                  </div>
                </Show>
                <For each={discovered()}>
                  {(item) => {
                    const m = item.entry?.manifest ?? { id: "" };
                    const title = m.title || m.id;
                    const st = item.status ?? "";
                    return (
                      <CartridgeCard
                        title={title}
                        esrb={fmtESRB(m.esrbRating)}
                        category={fmtCategory(m.category)}
                        descriptors={m.contentDescriptors}
                        coverUrl={item.entry?.coverUrl ?? ""}
                        rightSlot={
                          <Switch
                            fallback={<span class="gb-pill gb-pixel">INSTALLED</span>}
                          >
                            <Match when={st === "REMOTE_CARTRIDGE_STATUS_AVAILABLE"}>
                              <button
                                type="button"
                                class="gb-btn primary sm"
                                onClick={() => installRemote(item.catalogUrl ?? "", m.id, title)}
                              >
                                Add
                              </button>
                            </Match>
                            <Match when={st === "REMOTE_CARTRIDGE_STATUS_UPDATE_AVAILABLE"}>
                              <button
                                type="button"
                                class="gb-btn primary sm"
                                onClick={() => installRemote(item.catalogUrl ?? "", m.id, title)}
                              >
                                Update
                              </button>
                            </Match>
                          </Switch>
                        }
                      />
                    );
                  }}
                </For>
              </OSPanel>
            </Match>

            <Match when={tab() === "safety"}>
              <OSPanel
                title="Parent Passcode"
                badge={passConfigured() ? "PROTECTED" : "NOT SET"}
              >
                <p class="gb-help">
                  Lock Parent Mode with a passcode so kids can't change limits or add games. Your
                  phone can save it for Face ID / Touch ID.
                </p>
                <form onSubmit={handleSavePasscode} autocomplete="on">
                  <input
                    type="text"
                    name="username"
                    value="gaymboiii-parent"
                    autocomplete="username"
                    style={{
                      position: "absolute",
                      left: "-9999px",
                      width: "1px",
                      height: "1px",
                      opacity: 0,
                    }}
                    tabindex={-1}
                    aria-hidden="true"
                  />
                  <Show when={passConfigured()}>
                    <div class="gb-field">
                      <label for="inCurPass">Current Passcode</label>
                      <input
                        id="inCurPass"
                        class="gb-input"
                        type="password"
                        name="current-password"
                        autocomplete="current-password"
                        placeholder="Required to change or remove"
                        value={curPass()}
                        onInput={(e) => setCurPass(e.currentTarget.value)}
                      />
                    </div>
                  </Show>
                  <div class="gb-grid2 gb-field">
                    <div>
                      <label for="inNewPass">New Passcode</label>
                      <input
                        id="inNewPass"
                        class="gb-input"
                        type="password"
                        name="new-password"
                        autocomplete="new-password"
                        placeholder="4+ characters"
                        value={newPass()}
                        onInput={(e) => setNewPass(e.currentTarget.value)}
                      />
                    </div>
                    <div>
                      <label for="inConfPass">Confirm Passcode</label>
                      <input
                        id="inConfPass"
                        class="gb-input"
                        type="password"
                        name="confirm-password"
                        autocomplete="new-password"
                        placeholder="Repeat passcode"
                        value={confPass()}
                        onInput={(e) => setConfPass(e.currentTarget.value)}
                      />
                    </div>
                  </div>
                  <div class="gb-row">
                    <button type="submit" class="gb-btn primary">
                      {passConfigured() ? "Change Passcode" : "Set Parent Passcode"}
                    </button>
                    <Show when={passConfigured()}>
                      <button
                        type="button"
                        class="gb-btn danger"
                        onClick={handleRemovePasscode}
                      >
                        Remove Lock
                      </button>
                    </Show>
                  </div>
                </form>
              </OSPanel>

              <OSPanel title="Wi-Fi & Controllers">
                <ToggleRow
                  title="Wireless Controllers"
                  description="Allow Bluetooth gamepads to pair"
                  checked={btEnabled()}
                  onChange={(c) => {
                    setBtEnabled(c);
                    scheduleSave(
                      0,
                      c ? "Wireless controllers enabled" : "Wireless controllers disabled"
                    );
                  }}
                />
                <div style={{ "margin-top": "14px" }}>
                  <ConsoleRadioGroup
                    label="When can GAYMBOIII use Wi-Fi?"
                    value={netMode()}
                    options={WIFI_MODES}
                    onChange={(m) => {
                      setNetMode(m);
                      scheduleSave(0, "Wi-Fi preference updated");
                    }}
                  />
                </div>
                <Show when={showWifiBox()}>
                  <div class="gb-grid2" style={{ "margin-top": "12px" }}>
                    <div class="gb-field">
                      <label for="inWifiSsid">Home Wi-Fi Name</label>
                      <input
                        id="inWifiSsid"
                        class="gb-input"
                        type="text"
                        placeholder="Wi-Fi network"
                        value={wifiSsid()}
                        onInput={(e) => {
                          setWifiSsid(e.currentTarget.value);
                          scheduleSave(650, "Home Wi-Fi updated");
                        }}
                        onChange={() => scheduleSave(0, "Home Wi-Fi updated")}
                      />
                    </div>
                    <div class="gb-field">
                      <label for="inWifiPsk">
                        <span>Wi-Fi Password</span>
                        <span>{hasWifiPsk() ? "Saved" : ""}</span>
                      </label>
                      <input
                        id="inWifiPsk"
                        class="gb-input"
                        type="password"
                        placeholder="Leave blank to keep"
                        value={wifiPsk()}
                        onInput={(e) => setWifiPsk(e.currentTarget.value)}
                        onChange={() => scheduleSave(0, "Wi-Fi password saved")}
                      />
                    </div>
                  </div>
                </Show>
              </OSPanel>

              <OSPanel title="Finish Session">
                <p class="gb-help">
                  When you're finished, close Parent Mode to turn Wi-Fi completely off and return
                  GAYMBOIII to offline play.
                </p>
                <div class="gb-row">
                  <button type="button" class="gb-btn danger" onClick={disconnect}>
                    <TbOutlinePower size={17} />
                    <span>Done — Turn Off Wi-Fi</span>
                  </button>
                </div>
              </OSPanel>

              <details class="gb-advanced">
                <summary class="gb-pixel">Advanced &amp; Backup</summary>
                <div class="gb-adv-body">
                  <div class="gb-adv-section">
                    <div class="gb-field">
                      <label for="inCatalogUrl">Custom Game RSS Feed URL</label>
                      <input
                        id="inCatalogUrl"
                        class="gb-input"
                        type="text"
                        placeholder="https://.../feed.xml (blank = official feed)"
                        value={catalogUrl()}
                        onInput={(e) => {
                          setCatalogUrl(e.currentTarget.value);
                          scheduleSave(650, "Game feed URL updated");
                        }}
                        onChange={() => scheduleSave(0, "Game feed URL updated")}
                      />
                    </div>
                  </div>

                  <div class="gb-adv-section">
                    <div class="gb-field">
                      <label>Trusted Game Publishers</label>
                    </div>
                    <For
                      each={publishers()}
                      fallback={<div class="gb-sub">Official GAYMBOIII publisher key active.</div>}
                    >
                      {(p, idx) => (
                        <div class="gb-cart" style={{ "border-top-width": "2px", padding: "9px" }}>
                          <div class="gb-row" style={{ "justify-content": "space-between" }}>
                            <strong>
                              {p.name || p.id}{" "}
                              <Show when={p.builtin}>
                                <span class="gb-sub">(Built-in)</span>
                              </Show>
                            </strong>
                            <div class="gb-row" style={{ flex: "0 0 auto" }}>
                              <ConsoleSwitch
                                ariaLabel={`Trust ${p.name || p.id}`}
                                checked={Boolean(p.enabled)}
                                onChange={(en) => togglePublisher(idx(), en)}
                              />
                              <Show when={!p.builtin}>
                                <button
                                  type="button"
                                  class="gb-btn danger sm"
                                  onClick={() => removePublisher(idx())}
                                >
                                  Remove
                                </button>
                              </Show>
                            </div>
                          </div>
                          <div class="gb-code-box gb-mono" style={{ "margin-top": "6px" }}>
                            {p.ed25519PubkeyHex}
                          </div>
                        </div>
                      )}
                    </For>
                    <details class="gb-details" style={{ "margin-top": "8px" }}>
                      <summary>+ Add trusted publisher &amp; RSS feed</summary>
                      <div style={{ "margin-top": "8px" }}>
                        <div class="gb-grid2 gb-field">
                          <div>
                            <label>Publisher ID</label>
                            <input
                              class="gb-input"
                              type="text"
                              placeholder="friend-studio"
                              value={newPubId()}
                              onInput={(e) => setNewPubId(e.currentTarget.value)}
                            />
                          </div>
                          <div>
                            <label>Name</label>
                            <input
                              class="gb-input"
                              type="text"
                              placeholder="Friend Studio"
                              value={newPubName()}
                              onInput={(e) => setNewPubName(e.currentTarget.value)}
                            />
                          </div>
                        </div>
                        <div class="gb-field">
                          <label>Ed25519 Public Key (64 hex chars)</label>
                          <input
                            class="gb-input"
                            type="text"
                            placeholder="64 lowercase hex chars"
                            value={newPubKey()}
                            onInput={(e) => setNewPubKey(e.currentTarget.value)}
                          />
                        </div>
                        <div class="gb-field">
                          <label>RSS 2.0 Feed URL (optional)</label>
                          <input
                            class="gb-input"
                            type="text"
                            placeholder="https://.../feed.xml"
                            value={newPubCat()}
                            onInput={(e) => setNewPubCat(e.currentTarget.value)}
                          />
                        </div>
                        <button type="button" class="gb-btn sm" onClick={addPublisher}>
                          Add Publisher
                        </button>
                      </div>
                    </details>
                  </div>

                  <div class="gb-adv-section">
                    <div class="gb-field">
                      <label>Settings Backup</label>
                    </div>
                    <div class="gb-row">
                      <a class="gb-btn sm" href={dlUrl()}>
                        Download Backup
                      </a>
                      <button
                        type="button"
                        class="gb-btn sm"
                        onClick={() => pbFileInput?.click()}
                      >
                        Restore Backup
                      </button>
                      <input
                        ref={pbFileInput}
                        type="file"
                        accept=".pb,application/x-protobuf"
                        style={{ display: "none" }}
                        onChange={(e) => {
                          void uploadBackup(e.currentTarget.files?.[0]);
                          e.currentTarget.value = "";
                        }}
                      />
                    </div>
                  </div>

                  <div class="gb-adv-section">
                    <div class="gb-sub gb-mono">
                      GAYMBOIII OS {buildSha()} · REV {settings()?.revision ?? 0}
                    </div>
                    <details class="gb-details" style={{ "margin-top": "6px" }}>
                      <summary>Inspect raw settings data</summary>
                      <pre class="gb-pre">{JSON.stringify(settings() ?? {}, null, 2)}</pre>
                    </details>
                  </div>
                </div>
              </details>
            </Match>
          </Switch>
        </Match>
      </Switch>
    </ConsoleShell>
  );
}

render(() => <PortalApp />, document.getElementById("root")!);
