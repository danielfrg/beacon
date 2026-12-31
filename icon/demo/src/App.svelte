<script lang="ts">
  import { onMount } from "svelte";
  import { mountLighthouseViewer, type ViewerHandle, type ViewerStats } from "./lib/viewer";

  let stageEl: HTMLDivElement;
  let viewer: ViewerHandle | null = null;

  let playing = $state(true);
  let speed = $state(1.0);
  let autoOrbit = $state(false);
  let bloom = $state(true);
  let showBeam = $state(true);
  let stats = $state<ViewerStats>({
    meshes: 0,
    triangles: 0,
    animations: 0,
    loaded: false,
    error: null,
  });

  onMount(() => {
    viewer = mountLighthouseViewer(stageEl, "./beacon-lighthouse.glb", (next) => {
      stats = next;
    });
    return () => {
      viewer?.dispose();
      viewer = null;
    };
  });

  $effect(() => {
    viewer?.setPlaying(playing);
  });

  $effect(() => {
    viewer?.setSpeed(speed);
  });

  $effect(() => {
    viewer?.setAutoOrbit(autoOrbit);
  });

  $effect(() => {
    viewer?.setBloom(bloom);
  });

  $effect(() => {
    viewer?.setBeamVisible(showBeam);
  });
</script>

<div class="shell">
  <div class="stage" bind:this={stageEl} ondblclick={() => viewer?.resetCamera()} role="application" aria-label="Interactive 3D Beacon lighthouse"></div>

  <header class="badge">
    <span class="dot"></span>
    <strong>Beacon</strong>
    <span class="sep">/</span>
    <span class="meta">beacon-lighthouse.glb</span>
    {#if stats.loaded}
      <span class="sep">·</span>
      <span class="meta">{stats.meshes} meshes · {stats.triangles.toLocaleString()} tris</span>
    {/if}
  </header>

  {#if stats.error}
    <div class="error">
      <strong>Failed to load GLB:</strong> {stats.error}
      <p>Run <code>./icon/render-loop.sh</code> from the repo root to generate <code>icon/out/beacon-lighthouse.glb</code>.</p>
    </div>
  {/if}

  <aside class="controls">
    <button class="btn primary" onclick={() => (playing = !playing)}>
      {playing ? "Pause" : "Play"}
    </button>

    <label class="slider">
      <span>Speed {speed.toFixed(2)}×</span>
      <input type="range" min="0.25" max="3" step="0.05" bind:value={speed} />
    </label>

    <button class={{ btn: true, active: autoOrbit }} onclick={() => (autoOrbit = !autoOrbit)}>
      Orbit
    </button>

    <button class={{ btn: true, active: bloom }} onclick={() => (bloom = !bloom)}>
      Bloom
    </button>

    <button class={{ btn: true, active: showBeam }} onclick={() => (showBeam = !showBeam)}>
      Beam
    </button>

    <button class="btn" onclick={() => viewer?.resetCamera()}>
      Reset
    </button>
  </aside>

  <footer class="hint">Drag to orbit · Scroll to zoom · Double-click to reset</footer>
</div>

<style>
  .shell {
    position: relative;
    width: 100%;
    height: 100%;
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
    position: fixed;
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

  .sep {
    color: var(--muted);
  }

  .meta {
    color: var(--muted);
    font-variant-numeric: tabular-nums;
  }

  .controls {
    position: fixed;
    bottom: 1.25rem;
    left: 50%;
    transform: translateX(-50%);
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 0.5rem;
    padding: 0.5rem 0.65rem;
    background: var(--panel);
    border: 1px solid var(--line);
    border-radius: 10px;
    backdrop-filter: blur(10px);
  }

  .btn {
    border: 1px solid var(--line);
    background: var(--raised);
    color: var(--text);
    border-radius: 6px;
    padding: 0.35rem 0.7rem;
    font: inherit;
    font-size: 0.8125rem;
    font-weight: 560;
    cursor: pointer;
    transition: background 120ms ease, border-color 120ms ease;
  }

  .btn:hover {
    background: #303030;
  }

  .btn.primary {
    background: var(--gold);
    border-color: var(--gold);
    color: #141414;
  }

  .btn.primary:hover {
    background: #f0c969;
  }

  .btn.active {
    border-color: var(--gold);
    color: var(--gold);
  }

  .slider {
    display: flex;
    align-items: center;
    gap: 0.45rem;
    padding: 0 0.35rem;
    font-size: 0.78rem;
    color: var(--muted);
    font-variant-numeric: tabular-nums;
  }

  .slider input {
    width: 5.5rem;
    accent-color: var(--gold);
  }

  .hint {
    position: fixed;
    top: 1.1rem;
    right: 1.1rem;
    font-size: 0.75rem;
    color: var(--muted);
    pointer-events: none;
  }

  .error {
    position: fixed;
    top: 4rem;
    left: 50%;
    transform: translateX(-50%);
    max-width: 30rem;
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

  .error code {
    color: var(--text);
  }
</style>
