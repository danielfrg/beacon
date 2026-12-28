<script lang="ts">
  // How much of something is used. A click on it shows the details.
  import { Popover, PopoverContent, PopoverTrigger } from "@ui-sdk/svelte/popover";
  import type { Snippet } from "svelte";

  /** `share` is from 0 to 1. */
  let { label, share, text, children }: { label: string; share: number; text: string; children: Snippet } = $props();

  const width = $derived(Math.max(0, Math.min(1, share || 0)) * 100);
</script>

<div class="meter">
  <Popover>
    <PopoverTrigger title="Show details">
      <strong>{label}</strong>
      <span class="value">{text}</span>
      <span class="track"><i style:width={`${width}%`}></i></span>
    </PopoverTrigger>
    <PopoverContent aria-label={label} align="start" sideOffset={6} class="details">
      <dl>{@render children()}</dl>
    </PopoverContent>
  </Popover>
</div>

<style>
  .meter :global([data-slot="popover-trigger"]) {
    display: grid;
    grid-template-columns: auto 1fr;
    gap: 0.35rem 1rem;
    width: 100%;
    padding: 0.5rem 0.6rem;
    border: 0;
    border-radius: var(--radius);
    background: none;
    color: inherit;
    font: inherit;
    font-size: 0.875rem;
    font-variant-numeric: tabular-nums;
    cursor: pointer;
  }

  .meter :global([data-slot="popover-trigger"]:is(:hover, [aria-expanded="true"])) {
    background: var(--panel);
  }

  strong {
    font-weight: 640;
  }

  .value {
    color: var(--muted);
    text-align: right;
  }

  .track {
    grid-column: 1 / -1;
    overflow: hidden;
    height: 6px;
    border-radius: 3px;
    background: var(--raised);
  }

  i {
    display: block;
    height: 100%;
    border-radius: 3px;
    background: var(--text);
  }

  /* It can be drawn at the end of the page. */
  :global(.details) {
    min-width: 14rem;
    max-width: calc(100vw - 1.5rem);
    padding: 0.6rem 0.8rem;
    border: 1px solid var(--line);
    border-radius: var(--radius);
    background: var(--panel);
    color: var(--text);
    box-shadow: 0 8px 24px rgb(0 0 0 / 25%);
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  :global(.details:focus-visible) {
    outline: none;
  }

  dl {
    display: grid;
    grid-template-columns: 1fr auto;
    gap: 0.3rem 1.5rem;
    margin: 0;
  }

  dl :global(dt) {
    color: var(--muted);
  }

  dl :global(dd) {
    margin: 0;
    text-align: right;
  }

  dl :global(.sum) {
    color: var(--text);
    font-weight: 640;
  }
</style>
