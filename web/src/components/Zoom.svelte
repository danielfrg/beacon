<script lang="ts">
  // How much time fits on the timeline: some that are often useful, and in steps.
  let { value = $bindable(), min, max }: { value: number; min: number; max: number } = $props();

  const HOUR = 60 * 60 * 1000;
  const STEP = 1.5;
  const choices = [24, 6, 1];

  const zoom = (factor: number) => (value = Math.min(max, Math.max(min, value * factor)));
</script>

<div class="zoom" role="group" aria-label="How much time">
  <div>
    {#each choices as hours (hours)}
      <button
        type="button"
        aria-pressed={Math.abs(value - hours * HOUR) < 1000}
        onclick={() => (value = hours * HOUR)}
      >
        {hours} h
      </button>
    {/each}
  </div>
  <div>
    <button type="button" aria-label="Zoom out" title="More time" disabled={value >= max} onclick={() => zoom(STEP)}>−</button>
    <button type="button" aria-label="Zoom in" title="Less time" disabled={value <= min} onclick={() => zoom(1 / STEP)}>+</button>
  </div>
</div>

<style>
  .zoom {
    display: grid;
    gap: 0.25rem;
  }

  .zoom > div {
    display: flex;
    gap: 2px;
  }

  button {
    flex: 1;
    min-width: 2rem;
    height: 1.75rem;
    padding: 0 0.55rem;
    border: 0;
    border-radius: var(--radius);
    background: none;
    color: var(--muted);
    font: inherit;
    font-size: 0.75rem;
    font-weight: 560;
    white-space: nowrap;
    cursor: pointer;
  }

  .zoom > div:last-child button {
    background: var(--raised);
    color: var(--text);
    font-size: 1rem;
    line-height: 1;
  }

  button:hover:not(:disabled),
  button[aria-pressed="true"] {
    background: var(--raised);
    color: var(--text);
  }

  button:disabled {
    opacity: 0.4;
    cursor: default;
  }

  @media (max-width: 52rem) {
    .zoom {
      display: flex;
    }

    button {
      height: 2.25rem;
    }
  }
</style>
