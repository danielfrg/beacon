<script lang="ts">
  // One of the buttons around a video: an icon, or a word.
  import type { Snippet } from "svelte";
  import Icon, { type IconName } from "./Icon.svelte";

  let {
    icon,
    label,
    pressed,
    disabled = false,
    wide = false,
    onclick,
    children,
  }: {
    icon?: IconName;
    /** What it does. */
    label: string;
    /** For those that stay on. */
    pressed?: boolean;
    disabled?: boolean;
    wide?: boolean;
    onclick: () => void;
    /** Shown instead of the icon, where there is room. */
    children?: Snippet;
  } = $props();
</script>

<button
  type="button"
  class={{ icon: !children, both: icon && children, wide }}
  aria-label={label}
  title={label}
  aria-pressed={pressed}
  {disabled}
  {onclick}
>
  {#if icon}<Icon name={icon} />{/if}
  {#if children}<span>{@render children()}</span>{/if}
</button>

<style>
  button {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.35rem;
    min-width: 2.25rem;
    height: 2rem;
    padding: 0 0.7rem;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: var(--text);
    font: inherit;
    font-size: 0.8125rem;
    font-weight: 560;
    white-space: nowrap;
    cursor: pointer;
  }

  .icon {
    padding: 0;
  }

  .wide {
    min-width: 3rem;
  }

  button:hover:not(:disabled) {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  button[aria-pressed="true"] {
    background: var(--accent);
    color: var(--on-accent);
  }

  button[aria-pressed="true"]:hover:not(:disabled) {
    background: color-mix(in oklab, var(--accent), var(--text) 10%);
  }

  button:disabled {
    opacity: 0.4;
    cursor: default;
  }

  .both :global(svg) {
    display: none;
  }

  /* Fingers need more room, and there is less of it for words. */
  @media (max-width: 52rem) {
    button {
      min-width: 2.6rem;
      height: 2.75rem;
    }

    .both {
      padding: 0;
    }

    .both span {
      display: none;
    }

    .both :global(svg) {
      display: block;
    }
  }
</style>
