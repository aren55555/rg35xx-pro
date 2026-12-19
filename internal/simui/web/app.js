(() => {
  'use strict';

  // Wire protocol constants (matching internal/simproto & internal/sim/supervisor.go)
  const WS_VIDEO = 0x01;
  const WS_AUDIO = 0x02;
  const WS_INPUT = 0x04;

  const BTN = {
    up: 1 << 0,
    down: 1 << 1,
    left: 1 << 2,
    right: 1 << 3,
    a: 1 << 4,
    b: 1 << 5,
    x: 1 << 6,
    y: 1 << 7,
    l1: 1 << 8,
    r1: 1 << 9,
    l2: 1 << 10,
    r2: 1 << 11,
    select: 1 << 12,
    start: 1 << 13,
    menu: 1 << 14,
    quit: 1 << 15,
  };

  // DOM references
  const canvas = document.getElementById('screen-canvas');
  const ctx = canvas.getContext('2d', { alpha: false });
  const sparkCanvas = document.getElementById('sparkline-canvas');
  const sparkCtx = sparkCanvas.getContext('2d');
  const screenViewport = document.getElementById('screen-viewport');
  const screenBezel = document.getElementById('screen-bezel');
  const tvMount = document.getElementById('tv-screen-mount');
  const deviceWrap = document.getElementById('device-wrap');
  const bootOverlay = document.getElementById('boot-overlay');
  const bootImg = document.getElementById('bootlogo-img');
  const audioPill = document.getElementById('audio-unlock-pill');
  const brightnessMask = document.getElementById('brightness-mask');
  const pixelGrid = document.getElementById('pixel-grid-overlay');
  const hwLed = document.getElementById('hw-led-power');
  const battMini = document.getElementById('batt-mini');
  const statusPill = document.getElementById('status-pill');
  const errorBanner = document.getElementById('error-banner');
  const consoleOut = document.getElementById('console-output');
  const sdTree = document.getElementById('sd-tree');
  const toastEl = document.getElementById('toast');
  const gamepadLegend = document.getElementById('gamepad-legend');

  // Telemetry refs
  const telArch = document.getElementById('tel-arch');
  const telFPS = document.getElementById('tel-fps');
  const telFrameTime = document.getElementById('tel-frametime');
  const telRes = document.getElementById('tel-res');
  const telAudio = document.getElementById('tel-audio');

  // Controls refs
  const ctrlBattery = document.getElementById('ctrl-battery');
  const ctrlBrightness = document.getElementById('ctrl-brightness');
  const ctrlVolume = document.getElementById('ctrl-volume');
  const ctrlCharging = document.getElementById('ctrl-charging');
  const ctrlMute = document.getElementById('ctrl-mute');
  const ctrlMonoEQ = document.getElementById('ctrl-mono-eq');
  const ctrlPixelGrid = document.getElementById('ctrl-pixel-grid');

  const valBattery = document.getElementById('val-battery');
  const valBrightness = document.getElementById('val-brightness');
  const valVolume = document.getElementById('val-volume');

  const stickCapLeft = document.getElementById('stick-cap-left');
  const stickCapRight = document.getElementById('stick-cap-right');

  // Simulator client state
  let ws = null;
  let imageData = ctx.createImageData(canvas.width, canvas.height);
  let frameTimesMs = [];
  let currentStatus = null;
  let hwState = {
    hdmi_connected: false,
    charging: false,
    muted: false,
    sleep: false,
    battery_pct: 92,
    brightness: 235,
    volume_pct: 80,
  };

  // Input state sources
  const keyButtons = new Set();
  const pointerButtons = new Set();
  const pointerStick = { lx: 0, ly: 0, rx: 0, ry: 0 };
  let lastSentKey = '';
  let lastSendTime = 0;

  // WebAudio pipeline
  let audioCtx = null;
  let workletNode = null;
  let gainNode = null;
  let hpFilter = null;
  let lpFilter = null;
  let eqEnabled = true;
  let audioReady = false;
  let audioInitializing = false;

  async function ensureAudio() {
    if (audioReady) {
      if (audioCtx && audioCtx.state === 'suspended') {
        await audioCtx.resume();
      }
      audioPill.classList.add('hidden');
      return;
    }
    if (audioInitializing) return;
    audioInitializing = true;
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      audioCtx = new AudioCtx({ sampleRate: 44100, latencyHint: 'interactive' });
      await audioCtx.audioWorklet.addModule('/audio-worklet.js');
      workletNode = new AudioWorkletNode(audioCtx, 'rg-pcm-processor', {
        numberOfInputs: 0,
        numberOfOutputs: 1,
        outputChannelCount: [2],
      });

      hpFilter = audioCtx.createBiquadFilter();
      hpFilter.type = 'highpass';
      hpFilter.frequency.value = 260;

      lpFilter = audioCtx.createBiquadFilter();
      lpFilter.type = 'lowpass';
      lpFilter.frequency.value = 8200;

      gainNode = audioCtx.createGain();
      reconnectAudioGraph();
      applyAudioGain();

      if (audioCtx.state === 'suspended') {
        await audioCtx.resume();
      }
      audioReady = true;
      audioPill.classList.add('hidden');
    } catch (_err) {
      audioPill.classList.remove('hidden');
    } finally {
      audioInitializing = false;
    }
  }

  function reconnectAudioGraph() {
    if (!workletNode || !gainNode) return;
    workletNode.disconnect();
    hpFilter.disconnect();
    lpFilter.disconnect();
    gainNode.disconnect();

    if (eqEnabled && !hwState.hdmi_connected) {
      workletNode.connect(hpFilter);
      hpFilter.connect(lpFilter);
      lpFilter.connect(gainNode);
    } else {
      workletNode.connect(gainNode);
    }
    gainNode.connect(audioCtx.destination);
  }

  function applyAudioGain() {
    if (!gainNode) return;
    const muted = hwState.muted || (currentStatus && currentStatus.power !== 'running');
    const vol = muted ? 0 : (hwState.volume_pct / 100) * 0.9;
    gainNode.gain.setTargetAtTime(vol, audioCtx.currentTime, 0.015);
  }

  // Handle bootlogo BMP availability
  bootImg.addEventListener('error', () => bootOverlay.classList.add('no-bmp'));
  bootImg.addEventListener('load', () => bootOverlay.classList.remove('no-bmp'));

  // Toast helper
  let toastTimer = null;
  function showToast(msg) {
    toastEl.textContent = msg;
    toastEl.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.remove('show'), 2400);
  }

  // API helpers
  async function postAction(action, extra = {}) {
    try {
      const res = await fetch('/api/action', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ action, ...extra }),
      });
      if (!res.ok) {
        const text = await res.text();
        showToast(text || `Action ${action} failed`);
        return null;
      }
      return await res.json();
    } catch (err) {
      showToast(`Error: ${err.message}`);
      return null;
    }
  }

  async function pushHardwareState() {
    applyHardwareVisuals();
    applyAudioGain();
    reconnectAudioGraph();
    try {
      await fetch('/api/hardware', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(hwState),
      });
    } catch (_err) {
      // Ignore transient disconnect
    }
  }

  async function refreshSDTree() {
    try {
      const res = await fetch('/api/sd');
      if (!res.ok) return;
      const data = await res.json();
      const entries = data.entries || [];
      if (entries.length === 0) {
        sdTree.textContent = '(empty virtual SD card)';
        return;
      }
      sdTree.innerHTML = '';
      for (const e of entries) {
        const row = document.createElement('div');
        row.className = e.is_dir ? 'sd-dir' : 'sd-file';
        if (e.is_dir) {
          row.textContent = `${e.path}/`;
        } else {
          const name = document.createElement('span');
          name.textContent = e.path;
          const sz = document.createElement('span');
          sz.className = 'sd-size';
          sz.textContent = formatSize(e.size);
          row.append(name, sz);
        }
        sdTree.appendChild(row);
      }
    } catch (_err) {
      // ignore
    }
  }

  function formatSize(bytes) {
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
  }

  function appendLogEntry(entry) {
    const div = document.createElement('div');
    div.className = 'log-line';

    const t = document.createElement('span');
    t.className = 'log-time';
    t.textContent = entry.time;

    const src = document.createElement('span');
    src.className = 'log-src';
    if (entry.source.includes('err')) src.classList.add('err');
    else if (entry.source === 'guest') src.classList.add('guest');
    else if (entry.source === 'build') src.classList.add('build');
    src.textContent = `[${entry.source}]`;

    const txt = document.createTextNode(entry.text);
    div.append(t, src, txt);
    consoleOut.appendChild(div);
    while (consoleOut.children.length > 350) {
      consoleOut.removeChild(consoleOut.firstChild);
    }
    consoleOut.scrollTop = consoleOut.scrollHeight;
  }

  function applyStatus(st) {
    currentStatus = st;
    document.body.dataset.power = st.power || 'off';

    // Update status pill
    if (st.power === 'running') {
      statusPill.textContent = `RUNNING · ${(st.fps || 0).toFixed(1)} FPS`;
    } else if (st.power === 'booting') {
      statusPill.textContent = 'BOOTING...';
    } else if (st.power === 'sleeping') {
      statusPill.textContent = 'SLEEPING';
    } else {
      statusPill.textContent = 'OFF';
    }

    // Telemetry
    telFPS.textContent = (st.fps || 0).toFixed(1);
    const ftMs = (st.frame_time_us || 0) / 1000;
    telFrameTime.textContent = `${ftMs.toFixed(2)} ms`;
    if (st.width && st.height) {
      telRes.textContent = `${st.width}×${st.height}`;
    }
    if (st.sample_rate) {
      telAudio.textContent = `${(st.sample_rate / 1000).toFixed(1)} kHz`;
    }
    telArch.textContent = st.guest_goos ? `${st.guest_goos}/${st.guest_goarch}` : st.backend;

    // Backends segmented buttons & readiness dots
    document.querySelectorAll('#backend-switcher .seg-btn').forEach((btn) => {
      btn.classList.toggle('active', btn.dataset.backend === st.backend);
    });
    if (Array.isArray(st.backends)) {
      for (const b of st.backends) {
        const dot = document.getElementById(`avail-${b.id}`);
        if (dot) {
          dot.className = 'avail-dot ' + (b.available ? 'ok' : 'warn');
          const parentBtn = dot.closest('button');
          if (parentBtn) parentBtn.title = b.detail;
        }
      }
    }

    // Sync hardware state from server
    if (st.hardware) {
      hwState = { ...hwState, ...st.hardware };
      ctrlBattery.value = hwState.battery_pct;
      ctrlBrightness.value = hwState.brightness;
      ctrlVolume.value = hwState.volume_pct;
      ctrlCharging.checked = hwState.charging;
      ctrlMute.checked = hwState.muted;
      applyHardwareVisuals();
      applyDisplayMode(hwState.hdmi_connected);
      applyAudioGain();
    }

    // Error banner
    if (st.error) {
      errorBanner.textContent = st.error;
      errorBanner.classList.remove('hidden');
    } else {
      errorBanner.classList.add('hidden');
    }

    // Show audio unlock hint if running and audio hasn't been unlocked yet
    if (st.power === 'running' && !audioReady && !hwState.muted) {
      audioPill.classList.remove('hidden');
    } else if (st.power !== 'running') {
      audioPill.classList.add('hidden');
    }
  }

  function applyHardwareVisuals() {
    valBattery.textContent = `${hwState.battery_pct}%`;
    valBrightness.textContent = `${hwState.brightness}`;
    valVolume.textContent = `${hwState.volume_pct}%`;
    battMini.textContent = hwState.charging ? `⚡${hwState.battery_pct}%` : `${hwState.battery_pct}%`;

    // Brightness dims the IPS panel smoothly (255 = full bright, 30 = very dim)
    const dimOpacity = Math.max(0, Math.min(0.84, 1 - hwState.brightness / 255));
    brightnessMask.style.opacity = dimOpacity.toFixed(3);

    // Power/Charge/Low-Battery LED logic
    hwLed.className = 'hw-led';
    const power = currentStatus ? currentStatus.power : 'off';
    if (power === 'sleeping') {
      hwLed.classList.add('sleeping');
    } else if (hwState.charging) {
      hwLed.classList.add('charging');
    } else if (power === 'running' || power === 'booting') {
      if (hwState.battery_pct <= 15) hwLed.classList.add('low');
      else hwLed.classList.add('on');
    }
  }

  function applyDisplayMode(isHDMI) {
    const targetMode = isHDMI ? 'hdmi' : 'handheld';
    if (document.body.dataset.display === targetMode) return;
    document.body.dataset.display = targetMode;
    document.getElementById('hdmi-label').textContent = isHDMI ? 'Mini-HDMI 720p' : 'IPS 4:3';
    document.getElementById('btn-hdmi-toggle').classList.toggle('active', isHDMI);

    if (isHDMI) {
      tvMount.appendChild(screenViewport);
    } else {
      screenBezel.insertBefore(screenViewport, screenBezel.firstChild);
    }
    reconnectAudioGraph();
  }

  function triggerRumble(ms = 220) {
    deviceWrap.classList.add('rumbling');
    setTimeout(() => deviceWrap.classList.remove('rumbling'), ms);
  }

  // WebSocket Connection
  function connectWS() {
    const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
    ws = new WebSocket(`${proto}//${location.host}/ws`);
    ws.binaryType = 'arraybuffer';

    ws.onopen = () => {
      refreshSDTree();
    };

    ws.onmessage = (ev) => {
      if (typeof ev.data === 'string') {
        try {
          const msg = JSON.parse(ev.data);
          if (msg.type === 'status') {
            applyStatus(msg.status);
          } else if (msg.type === 'log') {
            appendLogEntry(msg.entry);
          } else if (msg.type === 'logs_snapshot') {
            consoleOut.innerHTML = '';
            for (const entry of msg.entries || []) appendLogEntry(entry);
          } else if (msg.type === 'rumble') {
            triggerRumble(msg.duration_ms || 220);
          } else if (msg.type === 'screenshot_saved') {
            showToast(`Saved screenshot: ${msg.path}`);
          }
        } catch (_err) {
          // ignore malformed text
        }
        return;
      }

      const buf = ev.data;
      if (!(buf instanceof ArrayBuffer) || buf.byteLength < 2) return;
      const view = new DataView(buf);
      const kind = view.getUint8(0);

      if (kind === WS_VIDEO && buf.byteLength > 19) {
        const frameTimeUs = view.getUint32(9, true);
        const w = view.getUint16(15, true);
        const h = view.getUint16(17, true);
        if (canvas.width !== w || canvas.height !== h) {
          canvas.width = w;
          canvas.height = h;
          imageData = ctx.createImageData(w, h);
        }
        const rgba = new Uint8ClampedArray(buf, 19);
        if (rgba.length === imageData.data.length) {
          imageData.data.set(rgba);
          ctx.putImageData(imageData, 0, 0);
        }
        frameTimesMs.push(frameTimeUs / 1000);
        if (frameTimesMs.length > 120) frameTimesMs.shift();
      } else if (kind === WS_AUDIO && buf.byteLength > 3) {
        if (!audioReady || !workletNode) return;
        const samplesCount = (buf.byteLength - 3) >> 1;
        const pcmF32 = new Float32Array(samplesCount);
        for (let i = 0; i < samplesCount; i++) {
          pcmF32[i] = view.getInt16(3 + i * 2, true) / 32768;
        }
        workletNode.port.postMessage(pcmF32, [pcmF32.buffer]);
      }
    };

    ws.onclose = () => {
      setTimeout(connectWS, 800);
    };
  }

  // Keyboard mapping (matches internal/sdl/sdl.go)
  const KEY_MAP = {
    ArrowUp: 'up', KeyW: 'up',
    ArrowDown: 'down', KeyS: 'down',
    ArrowLeft: 'left', KeyA: 'left',
    ArrowRight: 'right', KeyD: 'right',
    KeyZ: 'a', KeyK: 'a',
    KeyX: 'b', KeyJ: 'b',
    KeyC: 'x', KeyI: 'x',
    KeyV: 'y', KeyU: 'y',
    KeyQ: 'l1', KeyE: 'r1',
    Digit1: 'l2', Digit3: 'r2',
    Tab: 'select', ShiftRight: 'select',
    Enter: 'start', Space: 'start',
    KeyM: 'menu',
  };

  window.addEventListener('keydown', (e) => {
    ensureAudio();

    // Simulator keyboard shortcuts (⌘R / Ctrl+R restart, ⌘S / Ctrl+S screenshot)
    if (e.metaKey || e.ctrlKey) {
      if (e.code === 'KeyR') {
        e.preventDefault();
        postAction('restart');
        showToast('Hot restarting guest...');
        return;
      }
      if (e.code === 'KeyS') {
        e.preventDefault();
        postAction('screenshot');
        return;
      }
      return;
    }

    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) return;

    const btn = KEY_MAP[e.code];
    if (btn) {
      e.preventDefault();
      keyButtons.add(btn);
    }
  });

  window.addEventListener('keyup', (e) => {
    const btn = KEY_MAP[e.code];
    if (btn) {
      e.preventDefault();
      keyButtons.delete(btn);
    }
  });

  window.addEventListener('blur', () => {
    keyButtons.clear();
    pointerButtons.clear();
  });

  // Pointer/touch support for every virtual handheld button
  document.querySelectorAll('[data-btn]').forEach((el) => {
    const name = el.dataset.btn;
    const press = (e) => {
      e.preventDefault();
      ensureAudio();
      pointerButtons.add(name);
    };
    const release = () => pointerButtons.delete(name);
    el.addEventListener('pointerdown', press);
    el.addEventListener('pointerup', release);
    el.addEventListener('pointerleave', release);
    el.addEventListener('pointercancel', release);
  });

  // Interactive draggable analog sticks (LS / RS)
  function bindStickDrag(wellId, which) {
    const well = document.getElementById(wellId);
    let dragging = false;
    const updateFromEvent = (e) => {
      const rect = well.getBoundingClientRect();
      const cx = rect.left + rect.width / 2;
      const cy = rect.top + rect.height / 2;
      const maxR = rect.width * 0.36;
      let dx = (e.clientX - cx) / maxR;
      let dy = (e.clientY - cy) / maxR;
      const mag = Math.hypot(dx, dy);
      if (mag > 1) {
        dx /= mag;
        dy /= mag;
      }
      if (which === 'left') {
        pointerStick.lx = dx;
        pointerStick.ly = dy;
      } else {
        pointerStick.rx = dx;
        pointerStick.ry = dy;
      }
    };
    well.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      ensureAudio();
      dragging = true;
      well.setPointerCapture(e.pointerId);
      updateFromEvent(e);
    });
    well.addEventListener('pointermove', (e) => {
      if (dragging) updateFromEvent(e);
    });
    const endDrag = () => {
      if (!dragging) return;
      dragging = false;
      if (which === 'left') {
        pointerStick.lx = 0;
        pointerStick.ly = 0;
      } else {
        pointerStick.rx = 0;
        pointerStick.ry = 0;
      }
    };
    well.addEventListener('pointerup', endDrag);
    well.addEventListener('pointercancel', endDrag);
  }
  bindStickDrag('stick-left', 'left');
  bindStickDrag('stick-right', 'right');

  // 60Hz Input Polling + Visual Feedback + Sparkline Render Loop
  function pollAndRenderLoop(now) {
    let mask = 0;
    let lx = pointerStick.lx;
    let ly = pointerStick.ly;
    let rx = pointerStick.rx;
    let ry = pointerStick.ry;
    let padCount = 0;

    for (const b of keyButtons) mask |= BTN[b] || 0;
    for (const b of pointerButtons) mask |= BTN[b] || 0;

    // Poll HTML5 Gamepad API (Xbox, PS5, Switch, 8BitDo)
    const pads = navigator.getGamepads ? navigator.getGamepads() : [];
    for (const pad of pads) {
      if (!pad || !pad.connected) continue;
      padCount++;
      const pressed = (idx) => Boolean(pad.buttons[idx] && pad.buttons[idx].pressed);
      // Standard Gamepad layout mapped cleanly to RG35XX Pro
      if (pressed(12)) mask |= BTN.up;
      if (pressed(13)) mask |= BTN.down;
      if (pressed(14)) mask |= BTN.left;
      if (pressed(15)) mask |= BTN.right;
      if (pressed(0)) mask |= BTN.b; // Bottom face button
      if (pressed(1)) mask |= BTN.a; // Right face button
      if (pressed(2)) mask |= BTN.y; // Left face button
      if (pressed(3)) mask |= BTN.x; // Top face button
      if (pressed(4)) mask |= BTN.l1;
      if (pressed(5)) mask |= BTN.r1;
      if (pressed(6)) mask |= BTN.l2;
      if (pressed(7)) mask |= BTN.r2;
      if (pressed(8)) mask |= BTN.select;
      if (pressed(9)) mask |= BTN.start;
      if (pressed(16)) mask |= BTN.menu;

      const ax = (i) => {
        const v = pad.axes[i] || 0;
        return Math.abs(v) > 0.12 ? v : 0;
      };
      if (Math.abs(ax(0)) > Math.abs(lx)) lx = ax(0);
      if (Math.abs(ax(1)) > Math.abs(ly)) ly = ax(1);
      if (Math.abs(ax(2)) > Math.abs(rx)) rx = ax(2);
      if (Math.abs(ax(3)) > Math.abs(ry)) ry = ax(3);
    }

    gamepadLegend.textContent = padCount > 0 ? `Gamepad (${padCount})` : 'No Gamepad';
    gamepadLegend.classList.toggle('connected', padCount > 0);

    // Highlight virtual handheld buttons live
    document.querySelectorAll('[data-btn]').forEach((el) => {
      const bit = BTN[el.dataset.btn] || 0;
      el.classList.toggle('pressed', (mask & bit) !== 0);
    });

    // Physically deflect dual thumbstick caps
    const maxShift = 10;
    stickCapLeft.style.transform = `translate(${(lx * maxShift).toFixed(1)}px, ${(ly * maxShift).toFixed(1)}px)`;
    stickCapLeft.classList.toggle('active', Math.hypot(lx, ly) > 0.18);
    stickCapRight.style.transform = `translate(${(rx * maxShift).toFixed(1)}px, ${(ry * maxShift).toFixed(1)}px)`;
    stickCapRight.classList.toggle('active', Math.hypot(rx, ry) > 0.18);

    // Transmit 29-byte binary InputPacket whenever state changes or every 100ms
    const lx16 = Math.round(Math.max(-1, Math.min(1, lx)) * 32767);
    const ly16 = Math.round(Math.max(-1, Math.min(1, ly)) * 32767);
    const rx16 = Math.round(Math.max(-1, Math.min(1, rx)) * 32767);
    const ry16 = Math.round(Math.max(-1, Math.min(1, ry)) * 32767);
    const stateKey = `${mask}:${lx16}:${ly16}:${rx16}:${ry16}:${padCount}`;

    if (ws && ws.readyState === WebSocket.OPEN && (stateKey !== lastSentKey || now - lastSendTime > 100)) {
      lastSentKey = stateKey;
      lastSendTime = now;
      const pkt = new ArrayBuffer(29);
      const dv = new DataView(pkt);
      dv.setUint8(0, WS_INPUT);
      dv.setUint16(1, mask, true);
      dv.setInt16(3, lx16, true);
      dv.setInt16(5, ly16, true);
      dv.setInt16(7, rx16, true);
      dv.setInt16(9, ry16, true);
      dv.setUint8(11, padCount);
      ws.send(pkt);
    }

    drawSparkline();
    requestAnimationFrame(pollAndRenderLoop);
  }

  function drawSparkline() {
    const w = sparkCanvas.width;
    const h = sparkCanvas.height;
    sparkCtx.clearRect(0, 0, w, h);

    // 16.67ms 60fps budget line
    const maxMs = 22;
    const budgetY = h - (16.67 / maxMs) * h;
    sparkCtx.strokeStyle = 'rgba(246, 185, 59, 0.45)';
    sparkCtx.setLineDash([4, 3]);
    sparkCtx.beginPath();
    sparkCtx.moveTo(0, budgetY);
    sparkCtx.lineTo(w, budgetY);
    sparkCtx.stroke();
    sparkCtx.setLineDash([]);

    if (frameTimesMs.length === 0) return;
    const step = w / 120;
    for (let i = 0; i < frameTimesMs.length; i++) {
      const ms = frameTimesMs[i];
      const barH = Math.min(h, Math.max(2, (ms / maxMs) * h));
      if (ms > 16.67) sparkCtx.fillStyle = '#f05a65';
      else if (ms > 5) sparkCtx.fillStyle = '#f6b93b';
      else sparkCtx.fillStyle = '#38e4a0';
      sparkCtx.fillRect(i * step, h - barH, Math.max(1.5, step - 0.5), barH);
    }
  }

  // Toolbar & Hardware Button Wiring
  document.querySelectorAll('#backend-switcher .seg-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      ensureAudio();
      const target = btn.dataset.backend;
      showToast(`Switching backend to ${btn.textContent.trim()}...`);
      postAction('switch-backend', { backend: target });
    });
  });

  document.getElementById('btn-cold-boot').addEventListener('click', () => {
    ensureAudio();
    postAction('cold-boot');
  });
  document.getElementById('btn-overlay-boot').addEventListener('click', () => {
    ensureAudio();
    postAction('cold-boot');
  });
  document.getElementById('btn-restart').addEventListener('click', () => {
    ensureAudio();
    postAction('restart');
  });
  document.getElementById('btn-sleep').addEventListener('click', () => postAction('sleep'));
  document.getElementById('hw-power-btn').addEventListener('click', () => {
    ensureAudio();
    if (currentStatus && currentStatus.power === 'off') postAction('cold-boot');
    else postAction('sleep');
  });
  document.getElementById('hw-reset-btn').addEventListener('click', () => {
    ensureAudio();
    postAction('restart');
  });

  document.getElementById('btn-shell-toggle').addEventListener('click', () => {
    const next = document.body.dataset.shell === 'teal' ? 'black' : 'teal';
    document.body.dataset.shell = next;
    document.getElementById('shell-label').textContent = next === 'teal' ? 'Teal' : 'Black';
  });

  document.getElementById('btn-hdmi-toggle').addEventListener('click', () => {
    hwState.hdmi_connected = !hwState.hdmi_connected;
    applyDisplayMode(hwState.hdmi_connected);
    pushHardwareState();
    showToast(hwState.hdmi_connected ? 'Mini-HDMI 1280×720 connected' : 'Switched to 3.5" IPS 640×480');
  });

  document.getElementById('btn-screenshot').addEventListener('click', () => postAction('screenshot'));

  document.getElementById('btn-inspector-toggle').addEventListener('click', (e) => {
    const insp = document.getElementById('inspector');
    insp.classList.toggle('collapsed');
    e.currentTarget.classList.toggle('active', !insp.classList.contains('collapsed'));
  });

  audioPill.addEventListener('click', ensureAudio);

  // Side volume rocker
  document.getElementById('hw-vol-up').addEventListener('click', () => {
    ensureAudio();
    hwState.volume_pct = Math.min(100, hwState.volume_pct + 10);
    hwState.muted = false;
    ctrlVolume.value = hwState.volume_pct;
    ctrlMute.checked = false;
    pushHardwareState();
  });
  document.getElementById('hw-vol-down').addEventListener('click', () => {
    ensureAudio();
    hwState.volume_pct = Math.max(0, hwState.volume_pct - 10);
    ctrlVolume.value = hwState.volume_pct;
    pushHardwareState();
  });

  // Inspector sliders & toggles
  ctrlBattery.addEventListener('input', () => {
    hwState.battery_pct = Number(ctrlBattery.value);
    pushHardwareState();
  });
  ctrlBrightness.addEventListener('input', () => {
    hwState.brightness = Number(ctrlBrightness.value);
    pushHardwareState();
  });
  ctrlVolume.addEventListener('input', () => {
    ensureAudio();
    hwState.volume_pct = Number(ctrlVolume.value);
    pushHardwareState();
  });
  ctrlCharging.addEventListener('change', () => {
    hwState.charging = ctrlCharging.checked;
    pushHardwareState();
  });
  ctrlMute.addEventListener('change', () => {
    hwState.muted = ctrlMute.checked;
    pushHardwareState();
  });
  ctrlMonoEQ.addEventListener('change', () => {
    eqEnabled = ctrlMonoEQ.checked;
    reconnectAudioGraph();
  });
  ctrlPixelGrid.addEventListener('change', () => {
    pixelGrid.classList.toggle('enabled', ctrlPixelGrid.checked);
  });

  document.getElementById('btn-rumble').addEventListener('click', () => postAction('rumble'));
  document.getElementById('btn-power-off').addEventListener('click', () => postAction('power-off'));
  document.getElementById('btn-deploy-sd').addEventListener('click', async () => {
    showToast('Deploying linux/arm64 build to virtual /mnt/mmc...');
    const res = await postAction('deploy-sd');
    if (res) {
      await refreshSDTree();
      showToast('Virtual SD updated!');
    }
  });
  document.getElementById('btn-refresh-sd').addEventListener('click', refreshSDTree);
  document.getElementById('btn-clear-logs').addEventListener('click', () => postAction('clear-logs'));

  // Boot!
  connectWS();
  requestAnimationFrame(pollAndRenderLoop);
})();
