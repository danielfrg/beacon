<script lang="ts">
  // How much time fits on the timeline.
  import {
    Slider,
    SliderControl,
    SliderIndicator,
    SliderThumb,
    SliderTrack,
  } from "@ui-sdk/svelte/slider";

  let { value = $bindable() }: { value: number } = $props();
</script>

<div class="zoom">
  <button type="button" aria-label="Zoom out" onclick={() => (value = Math.max(0, value - 10))}>−</button>
  <Slider bind:value min={0} max={100}>
    <SliderControl>
      <SliderTrack>
        <SliderIndicator />
        <SliderThumb aria-label="Zoom" />
      </SliderTrack>
    </SliderControl>
  </Slider>
  <button type="button" aria-label="Zoom in" onclick={() => (value = Math.min(100, value + 10))}>+</button>
</div>

<style>
  .zoom {
    display: grid;
    grid-template-columns: auto 1fr auto;
    align-items: center;
    gap: 0.35rem;
  }

  button {
    width: 1.75rem;
    height: 1.75rem;
    border: 0;
    border-radius: var(--radius);
    background: none;
    color: var(--muted);
    font: inherit;
    font-size: 1.125rem;
    line-height: 1;
    cursor: pointer;
  }

  button:hover {
    background: var(--raised);
    color: var(--text);
  }

  .zoom :global([data-slot="slider-control"]) {
    display: flex;
    align-items: center;
    height: 1.75rem;
    cursor: pointer;
    touch-action: none;
  }

  .zoom :global([data-slot="slider-track"]) {
    position: relative;
    width: 100%;
    height: 4px;
    border-radius: 4px;
    background: var(--raised);
  }

  .zoom :global([data-slot="slider-indicator"]) {
    height: 100%;
  }

  .zoom :global([data-slot="slider-thumb"]) {
    width: 1.25rem;
    height: 0.5rem;
    border-radius: 0.5rem;
    background: var(--text);
  }

  .zoom :global([data-slot="slider-thumb"]:has(:focus-visible)) {
    outline: 2px solid var(--accent-line);
    outline-offset: 3px;
  }
</style>
