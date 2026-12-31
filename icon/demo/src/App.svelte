<script lang="ts">
  import { onMount } from "svelte";
  import {
    BG_SWATCHES,
    CAMERA_PRESETS,
    MOON_SWATCHES,
    PRESETS,
    type CameraPreset,
    type FrameMode,
    type StudioConfig,
  } from "./lib/presets";
  import { mountLighthouseViewer, type ViewerHandle, type ViewerStats } from "./lib/viewer";

  let stageEl: HTMLDivElement;
  let viewer: ViewerHandle | null = null;

  let config = $state<StudioConfig>({ ...PRESETS.moonlit });
  let sidebarOpen = $state(true);
  let copyNotice = $state(false);
  let exportNotice = $state<string | null>(null);
  let stats = $state<ViewerStats>({
    meshes: 0,
    triangles: 0,
    animations: 0,
    loaded: false,
    error: null,
  });

  onMount(() => {
    viewer = mountLighthouseViewer(stageEl, "./beacon-lighthouse.glb", config, (next) => {
      stats = next;
    });
    return () => {
      viewer?.dispose();
      viewer = null;
    };
  });

  $effect(() => {
    // Track every reactive property on config and sync smoothly to Three.js
    const snapshot: StudioConfig = { ...config };
    viewer?.applyConfig(snapshot);
  });

  function loadPreset(key: string) {
    const p = PRESETS[key];
    if (!p) return;
    config = { ...p };
  }

  function setFrameMode(mode: FrameMode) {
    config.frameMode = mode;
  }

  function selectCamera(preset: CameraPreset) {
    viewer?.setCameraPreset(preset);
  }

  async function downloadPng(shape: "square" | "squircle") {
    if (!viewer) return;
    const dataUrl = await viewer.exportIconPng(1024, shape);
    const a = document.createElement("a");
    const slug = config.presetName.toLowerCase().replace(/[^a-z0-9]+/g, "-");
    a.download = shape === "squircle" ? `beacon-${slug}-squircle-1024.png` : `beacon-${slug}-1024.png`;
    a.href = dataUrl;
    a.click();
    exportNotice = shape === "squircle" ? "Saved 1024×1024 squircle PNG" : "Saved 1024×1024 square PNG";
    setTimeout(() => {
      exportNotice = null;
    }, 2400);
  }

  async function downloadIconPack() {
    if (!viewer) return;
    const blob = await viewer.exportIconPackZip();
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    const slug = config.presetName.toLowerCase().replace(/[^a-z0-9]+/g, "-");
    a.download = `beacon-${slug}-icons.zip`;
    a.href = url;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    exportNotice = "Saved iOS + Favicon + macOS pack (.zip)";
    setTimeout(() => {
      exportNotice = null;
    }, 2600);
  }

  async function copyPresetJson() {
    const json = JSON.stringify(config, null, 2);
    try {
      await navigator.clipboard.writeText(json);
      copyNotice = true;
      setTimeout(() => {
        copyNotice = false;
      }, 1800);
    } catch {
      console.log(json);
    }
  }
</script>

<div class="studio">
  <main class={{ canvasArea: true, framed: config.frameMode !== "free" }}>
    <div
      class={{
        viewport: true,
        square: config.frameMode === "square",
        squircle: config.frameMode === "squircle",
      }}
    >
      <div
        class="stage"
        bind:this={stageEl}
        ondblclick={() => selectCamera("hero")}
        role="application"
        aria-label="Interactive 3D Beacon lighthouse icon studio"
      ></div>
    </div>

    <header class="badge">
      <span class="dot"></span>
      <strong>Beacon Icon Studio</strong>
      {#if stats.loaded}
        <span class="sep">·</span>
        <span class="meta">{stats.meshes} meshes · {stats.triangles.toLocaleString()} tris</span>
      {/if}
    </header>

    <button class="panelToggle" onclick={() => (sidebarOpen = !sidebarOpen)}>
      {sidebarOpen ? "Hide Studio" : "Open Studio"}
    </button>

    {#if stats.error}
      <div class="error">
        <strong>Failed to load GLB:</strong> {stats.error}
        <p>Run <code>./icon/render-loop.sh</code> to generate <code>beacon-lighthouse.glb</code>.</p>
      </div>
    {/if}

    {#if exportNotice}
      <div class="toast">{exportNotice}</div>
    {/if}

    <footer class="hint">Drag to orbit · Scroll to zoom · Double-click to reset</footer>
  </main>

  {#if sidebarOpen}
    <aside class="sidebar">
      <div class="sidebarScroll">
        <section class="group">
          <h2>Presets</h2>
          <div class="pillRow">
            {#each Object.entries(PRESETS) as [key, p] (key)}
              <button
                class={{ pill: true, active: config.presetName === p.presetName }}
                onclick={() => loadPreset(key)}
              >
                {p.presetName}
              </button>
            {/each}
          </div>
        </section>

        <section class="group">
          <h2>Frame & Backdrop</h2>
          <div class="pillRow">
            <button class={{ pill: true, active: config.frameMode === "squircle" }} onclick={() => setFrameMode("squircle")}>
              Squircle
            </button>
            <button class={{ pill: true, active: config.frameMode === "square" }} onclick={() => setFrameMode("square")}>
              1:1 Icon
            </button>
            <button class={{ pill: true, active: config.frameMode === "free" }} onclick={() => setFrameMode("free")}>
              Full Canvas
            </button>
          </div>

          <div class="swatches">
            {#each BG_SWATCHES as sw (sw.hex)}
              <button
                class={{ swatch: true, active: config.background.toLowerCase() === sw.hex }}
                style:background={sw.hex}
                title={sw.label}
                aria-label={sw.label}
                onclick={() => (config.background = sw.hex)}
              ></button>
            {/each}
            <label class="colorPick" title="Custom background">
              <input type="color" bind:value={config.background} />
              <span>{config.background}</span>
            </label>
          </div>
        </section>

        <section class="group">
          <h2>Camera</h2>
          <div class="pillRow">
            {#each Object.entries(CAMERA_PRESETS) as [key, cam] (key)}
              <button class="pill" onclick={() => selectCamera(key as CameraPreset)}>
                {cam.label}
              </button>
            {/each}
          </div>
          <label class="check">
            <input type="checkbox" bind:checked={config.autoOrbit} />
            <span>Auto-orbit camera</span>
          </label>
        </section>

        <section class="group">
          <h2>Top Moon Light</h2>
          <div class="swatches">
            {#each MOON_SWATCHES as sw (sw.hex)}
              <button
                class={{ swatch: true, active: config.moonColor.toLowerCase() === sw.hex }}
                style:background={sw.hex}
                title={sw.label}
                aria-label={sw.label}
                onclick={() => (config.moonColor = sw.hex)}
              ></button>
            {/each}
            <label class="colorPick" title="Custom moon color">
              <input type="color" bind:value={config.moonColor} />
              <span>{config.moonColor}</span>
            </label>
          </div>

          <label class="slider">
            <div class="sliderHead"><span>Intensity</span><span>{config.moonIntensity.toFixed(2)}</span></div>
            <input type="range" min="0" max="6" step="0.05" bind:value={config.moonIntensity} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Azimuth</span><span>{Math.round(config.moonAzimuth)}°</span></div>
            <input type="range" min="-180" max="180" step="1" bind:value={config.moonAzimuth} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Elevation (overhead)</span><span>{Math.round(config.moonElevation)}°</span></div>
            <input type="range" min="10" max="90" step="1" bind:value={config.moonElevation} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Rim Light</span><span>{config.rimIntensity.toFixed(2)}</span></div>
            <input type="range" min="0" max="4" step="0.05" bind:value={config.rimIntensity} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Ambient Fill</span><span>{config.ambientIntensity.toFixed(2)}</span></div>
            <input type="range" min="0" max="1.6" step="0.05" bind:value={config.ambientIntensity} />
          </label>
        </section>

        <section class="group">
          <h2>Lantern & Beam</h2>
          <div class="pillRow">
            <button class={{ pill: true, primary: config.playing }} onclick={() => (config.playing = !config.playing)}>
              {config.playing ? "Pause Spin" : "Play Spin"}
            </button>
            <button class={{ pill: true, active: config.showBeam }} onclick={() => (config.showBeam = !config.showBeam)}>
              Beam
            </button>
            <button class={{ pill: true, active: config.showSpot }} onclick={() => (config.showSpot = !config.showSpot)}>
              Spot Pool
            </button>
          </div>

          {#if config.playing}
            <label class="slider">
              <div class="sliderHead"><span>Spin Speed</span><span>{config.speed.toFixed(2)}×</span></div>
              <input type="range" min="0.2" max="3" step="0.05" bind:value={config.speed} />
            </label>
          {:else}
            <label class="slider">
              <div class="sliderHead"><span>Hero Beam Angle</span><span>{Math.round(config.beamAngleDeg)}°</span></div>
              <input type="range" min="0" max="360" step="1" bind:value={config.beamAngleDeg} />
            </label>
          {/if}

          <label class="slider">
            <div class="sliderHead"><span>Lantern Glow</span><span>{config.lanternIntensity.toFixed(2)}</span></div>
            <input type="range" min="0" max="6" step="0.1" bind:value={config.lanternIntensity} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Beam Glow</span><span>{config.beamIntensity.toFixed(2)}</span></div>
            <input type="range" min="0" max="2.5" step="0.05" bind:value={config.beamIntensity} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Doorway Glow</span><span>{config.doorIntensity.toFixed(2)}</span></div>
            <input type="range" min="0" max="4" step="0.1" bind:value={config.doorIntensity} />
          </label>
        </section>

        <section class="group">
          <h2>Bloom & Exposure</h2>
          <label class="check">
            <input type="checkbox" bind:checked={config.bloomEnabled} />
            <span>Enable Bloom</span>
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Bloom Strength</span><span>{config.bloomStrength.toFixed(2)}</span></div>
            <input type="range" min="0" max="1.6" step="0.02" bind:value={config.bloomStrength} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Bloom Radius</span><span>{config.bloomRadius.toFixed(2)}</span></div>
            <input type="range" min="0" max="1.2" step="0.02" bind:value={config.bloomRadius} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Bloom Threshold</span><span>{config.bloomThreshold.toFixed(2)}</span></div>
            <input type="range" min="0" max="1.5" step="0.02" bind:value={config.bloomThreshold} />
          </label>

          <label class="slider">
            <div class="sliderHead"><span>Exposure</span><span>{config.exposure.toFixed(2)}</span></div>
            <input type="range" min="0.5" max="1.8" step="0.02" bind:value={config.exposure} />
          </label>
        </section>
      </div>

      <div class="exportBar">
        <button class="exportBtn primary" onclick={downloadIconPack}>
          Export Icon Pack (.zip)
        </button>
        <div class="exportSub">
          <button class="exportBtn" onclick={() => downloadPng("squircle")}>
            Squircle PNG
          </button>
          <button class="exportBtn" onclick={() => downloadPng("square")}>
            iOS 1024 PNG
          </button>
        </div>
        <button class="exportBtn" onclick={copyPresetJson}>
          {copyNotice ? "Copied Preset JSON!" : "Copy Preset JSON"}
        </button>
      </div>
    </aside>
  {/if}
</div>

<style>
  .studio {
    display: flex;
    width: 100%;
    height: 100%;
    background: #060606;
  }

  .canvasArea {
    position: relative;
    flex: 1;
    min-width: 0;
    height: 100%;
    display: grid;
    place-items: center;
    background: radial-gradient(circle at 50% 42%, #131317 0%, #050505 75%);
  }

  .viewport {
    width: 100%;
    height: 100%;
    overflow: hidden;
    transition: width 180ms ease, height 180ms ease, border-radius 180ms ease, box-shadow 180ms ease;
  }

  .viewport.square,
  .viewport.squircle {
    width: min(76vh, 72vw, 680px);
    height: min(76vh, 72vw, 680px);
    box-shadow:
      0 32px 90px rgba(0, 0, 0, 0.72),
      0 0 0 1px rgba(255, 255, 255, 0.12);
  }

  .viewport.square {
    border-radius: 12px;
  }

  .viewport.squircle {
    border-radius: 22.5%;
  }

  .stage {
    width: 100%;
    height: 100%;
    cursor: grab;
  }

  .stage:active {
    cursor: grabbing;
  }

  .badge {
    position: absolute;
    top: 1rem;
    left: 1rem;
    display: flex;
    align-items: center;
    gap: 0.45rem;
    padding: 0.45rem 0.75rem;
    background: var(--panel);
    border: 1px solid var(--line);
    border-radius: 8px;
    backdrop-filter: blur(10px);
    font-size: 0.8125rem;
    pointer-events: none;
  }

  .dot {
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: var(--crimson);
    box-shadow: 0 0 8px var(--crimson);
  }

  .sep,
  .meta {
    color: var(--muted);
    font-variant-numeric: tabular-nums;
  }

  .panelToggle {
    position: absolute;
    top: 1rem;
    right: 1rem;
    border: 1px solid var(--line);
    background: var(--panel);
    color: var(--text);
    border-radius: 8px;
    padding: 0.45rem 0.75rem;
    font: inherit;
    font-size: 0.78rem;
    font-weight: 560;
    cursor: pointer;
    backdrop-filter: blur(10px);
  }

  .panelToggle:hover {
    background: #242424;
  }

  .hint {
    position: absolute;
    bottom: 1rem;
    left: 50%;
    transform: translateX(-50%);
    font-size: 0.75rem;
    color: var(--muted);
    pointer-events: none;
  }

  .toast {
    position: absolute;
    bottom: 3rem;
    left: 50%;
    transform: translateX(-50%);
    padding: 0.45rem 0.85rem;
    border-radius: 8px;
    background: rgba(229, 187, 86, 0.16);
    border: 1px solid var(--gold);
    color: var(--gold);
    font-size: 0.8rem;
    font-weight: 560;
  }

  .sidebar {
    width: 300px;
    flex-shrink: 0;
    height: 100%;
    display: flex;
    flex-direction: column;
    background: #111113;
    border-left: 1px solid var(--line);
  }

  .sidebarScroll {
    flex: 1;
    overflow-y: auto;
    padding: 1rem 1rem 0.75rem;
    display: flex;
    flex-direction: column;
    gap: 1.05rem;
  }

  .group {
    display: flex;
    flex-direction: column;
    gap: 0.55rem;
    padding-bottom: 0.9rem;
    border-bottom: 1px solid var(--line);
  }

  .group:last-child {
    border-bottom: none;
  }

  h2 {
    margin: 0;
    font-size: 0.72rem;
    text-transform: uppercase;
    letter-spacing: 0.08em;
    color: var(--muted);
    font-weight: 640;
  }

  .pillRow {
    display: flex;
    flex-wrap: wrap;
    gap: 0.35rem;
  }

  .pill {
    border: 1px solid var(--line);
    background: #1b1b1f;
    color: var(--text);
    border-radius: 6px;
    padding: 0.3rem 0.55rem;
    font: inherit;
    font-size: 0.75rem;
    font-weight: 540;
    cursor: pointer;
  }

  .pill:hover {
    background: #27272d;
  }

  .pill.active {
    border-color: var(--gold);
    color: var(--gold);
    background: rgba(229, 187, 86, 0.1);
  }

  .pill.primary {
    background: var(--gold);
    border-color: var(--gold);
    color: #141414;
  }

  .swatches {
    display: flex;
    align-items: center;
    gap: 0.4rem;
    flex-wrap: wrap;
  }

  .swatch {
    width: 22px;
    height: 22px;
    border-radius: 50%;
    border: 2px solid rgba(255, 255, 255, 0.18);
    cursor: pointer;
    padding: 0;
  }

  .swatch.active {
    border-color: var(--gold);
    box-shadow: 0 0 0 2px rgba(229, 187, 86, 0.35);
  }

  .colorPick {
    display: flex;
    align-items: center;
    gap: 0.35rem;
    font-size: 0.72rem;
    color: var(--muted);
    font-family: ui-monospace, SFMono-Regular, monospace;
    cursor: pointer;
  }

  .colorPick input {
    width: 22px;
    height: 22px;
    border: none;
    background: none;
    padding: 0;
    cursor: pointer;
  }

  .slider {
    display: flex;
    flex-direction: column;
    gap: 0.2rem;
    font-size: 0.76rem;
    color: var(--text);
  }

  .sliderHead {
    display: flex;
    justify-content: space-between;
    color: var(--muted);
    font-variant-numeric: tabular-nums;
  }

  .slider input {
    width: 100%;
    accent-color: var(--gold);
  }

  .check {
    display: flex;
    align-items: center;
    gap: 0.45rem;
    font-size: 0.78rem;
    color: var(--text);
    cursor: pointer;
  }

  .check input {
    accent-color: var(--gold);
  }

  .exportBar {
    padding: 0.85rem 1rem 1rem;
    border-top: 1px solid var(--line);
    background: #0d0d0f;
    display: flex;
    flex-direction: column;
    gap: 0.45rem;
  }

  .exportSub {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 0.45rem;
  }

  .exportBtn {
    border: 1px solid var(--line);
    background: #1d1d22;
    color: var(--text);
    border-radius: 7px;
    padding: 0.5rem 0.65rem;
    font: inherit;
    font-size: 0.78rem;
    font-weight: 600;
    cursor: pointer;
  }

  .exportBtn:hover {
    background: #282830;
  }

  .exportBtn.primary {
    background: var(--gold);
    border-color: var(--gold);
    color: #141414;
  }

  .exportBtn.primary:hover {
    background: #f0c969;
  }

  .error {
    position: absolute;
    top: 4rem;
    left: 50%;
    transform: translateX(-50%);
    max-width: 28rem;
    padding: 0.9rem 1.1rem;
    background: rgba(134, 3, 34, 0.25);
    border: 1px solid var(--crimson);
    border-radius: 8px;
    font-size: 0.85rem;
  }

  .error p {
    margin: 0.4rem 0 0;
    color: var(--muted);
  }
</style>
