<script lang="ts" generics="Option extends string">
  // One of a few options, all in view.
  import type { Snippet } from "svelte";
  import {
    SegmentedControl,
    SegmentedControlIndicator,
    SegmentedControlItem,
  } from "@ui-sdk/svelte/segmented-control";

  let {
    label,
    options,
    value = $bindable(),
    icon,
  }: {
    label: string;
    options: readonly Option[];
    value: Option;
    /** Drawn instead of the option's name. */
    icon?: Snippet<[Option]>;
  } = $props();
</script>

<div class="picker">
  <SegmentedControl
    aria-label={label}
    {value}
    onValueChange={(next: string | null) => {
      const option = options.find((option) => option === next);
      if (option) value = option;
    }}
  >
    <SegmentedControlIndicator />
    {#each options as option (option)}
      <SegmentedControlItem
        value={option}
        aria-label={icon && option}
        title={icon && option}
      >
        {#if icon}{@render icon(option)}{:else}{option}{/if}
      </SegmentedControlItem>
    {/each}
  </SegmentedControl>
</div>

<style>
  .picker :global([data-slot="segmented-control"]) {
    position: relative;
    isolation: isolate;
    display: inline-flex;
    border-radius: var(--radius);
    background: var(--raised);
  }

  .picker :global([data-slot="segmented-control-item"]) {
    display: grid;
    place-items: center;
    min-width: 2rem;
    height: 1.8rem;
    padding: 0 0.6rem;
    border: 0;
    border-radius: var(--radius);
    background: none;
    color: var(--muted);
    font: inherit;
    font-size: 0.8125rem;
    font-weight: 560;
    cursor: pointer;
    transition: color 150ms;
  }

  .picker :global([data-slot="segmented-control-item"]:hover),
  .picker :global([data-slot="segmented-control-item"][data-checked]) {
    color: var(--text);
  }

  .picker :global([data-slot="segmented-control-indicator"]) {
    position: absolute;
    z-index: -1;
    top: var(--segmented-control-indicator-top);
    left: var(--segmented-control-indicator-left);
    width: var(--segmented-control-indicator-width);
    height: var(--segmented-control-indicator-height);
    border: 1px solid var(--accent-line);
    border-radius: var(--radius);
    background: var(--accent-tint);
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
