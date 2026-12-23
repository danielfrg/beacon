<script lang="ts">
  import {
    SegmentedControl,
    SegmentedControlIndicator,
    SegmentedControlItem,
  } from "@ui-sdk/svelte/segmented-control";
  import { sizes, type Size } from "../lib/size.svelte";

  let { value = $bindable() }: { value: Size } = $props();
</script>

<div class="picker">
  <SegmentedControl
    aria-label="Picture size"
    {value}
    onValueChange={(next: string | null) => {
      const size = sizes.find((size) => size === next);
      if (size) value = size;
    }}
  >
    <SegmentedControlIndicator />
    {#each sizes as size (size)}
      <SegmentedControlItem value={size}>{size}</SegmentedControlItem>
    {/each}
  </SegmentedControl>
</div>

<style>
  .picker :global([data-slot="segmented-control"]) {
    position: relative;
    isolation: isolate;
    display: inline-flex;
    padding: 3px;
    border-radius: 999px;
    background: var(--deep);
  }

  .picker :global([data-slot="segmented-control-item"]) {
    padding: 0.4rem 0.9rem;
    border: 0;
    border-radius: 999px;
    background: none;
    color: var(--mist);
    font: inherit;
    font-size: 0.875rem;
    cursor: pointer;
    transition: color 150ms;
  }

  .picker :global([data-slot="segmented-control-item"]:hover) {
    color: var(--foam);
  }

  .picker :global([data-slot="segmented-control-item"][data-checked]) {
    color: var(--night);
    font-weight: 600;
  }

  .picker :global([data-slot="segmented-control-indicator"]) {
    position: absolute;
    z-index: -1;
    top: var(--segmented-control-indicator-top);
    left: var(--segmented-control-indicator-left);
    width: var(--segmented-control-indicator-width);
    height: var(--segmented-control-indicator-height);
    border-radius: 999px;
    background: var(--lamp);
    transition:
      left 180ms ease-out,
      width 180ms ease-out;
  }

  .picker :global([data-slot="segmented-control-indicator"]:not([data-visible])) {
    visibility: hidden;
  }

  .picker :global([data-slot="segmented-control-indicator"][data-activation-direction="none"]) {
    transition: none;
  }
</style>
