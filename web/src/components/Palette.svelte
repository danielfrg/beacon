<script lang="ts">
  // "Go to…": pages, cameras, moments and who was there, by typing. ⌘K opens it on every page.
  import { router } from "@inertiajs/svelte";
  import { Command, CommandEmpty, CommandInput, CommandItem, CommandList } from "@ui-sdk/svelte/command";
  import { Dialog, DialogBackdrop, DialogContent, DialogTitle, DialogTrigger } from "@ui-sdk/svelte/dialog";
  import { cameras } from "../lib/cameras.svelte";
  import { placesFor } from "../lib/goto";
  import { GO_TO } from "../lib/keys";
  import { daysBetween, loadEvents } from "../lib/recordings";
  import type { CameraEvent } from "../lib/types";
  import { tick } from "svelte";
  import Icon from "./Icon.svelte";

  /** The id of the camera that is shown. */
  let { current }: { current?: string } = $props();

  const DAY = 24 * 60 * 60 * 1000;

  let open = $state(false);
  let query = $state("");
  let events = $state.raw<CameraEvent[]>([]);
  let now = $state(Date.now());
  let chosen = $state<string | null>(null);

  const places = $derived(open ? placesFor(query, cameras.all, events, now, current) : []);

  $effect(() => {
    if (!open) return;
    query = "";
    now = Date.now();
    const stop = new AbortController();
    Promise.all(daysBetween(now - 2 * DAY, now).map((day) => loadEvents(day, stop.signal)))
      .then((days) => (events = days.flat()))
      .catch(() => {}); // Then only pages and cameras are found.
    return () => stop.abort();
  });

  // The first one is the best, so that is what Enter goes to after typing.
  $effect(() => {
    query;
    tick().then(() => (chosen = places[0]?.href ?? null));
  });

  function go(href: string) {
    open = false;
    router.visit(href);
  }
</script>

<div class="palette">
  <Dialog bind:open>
    <DialogTrigger shortcut="mod+k" aria-label="Go to…">
      <Icon name="search" /> <span>Go to… <kbd>{GO_TO}</kbd></span>
    </DialogTrigger>
    <DialogBackdrop class="palette-backdrop" />
    <DialogContent class="palette-dialog">
      <DialogTitle class="palette-title">Go to</DialogTitle>
      <Command bind:query bind:value={chosen} filter={false} onAction={go}>
        <div class="field">
          <Icon name="search" />
          <CommandInput aria-label="Go to" placeholder="A page, a camera, or when: driveway 8:12" />
        </div>
        <CommandList>
          {#each places as place (place.href + place.name)}
            <CommandItem value={place.href}>
              <strong>{place.name}</strong><span>{place.about}</span>
            </CommandItem>
          {/each}
        </CommandList>
        {#if places.length === 0}<CommandEmpty>Nothing like that. Try a camera’s name and a time.</CommandEmpty>{/if}
      </Command>
    </DialogContent>
  </Dialog>
</div>

<style>
  .palette :global([data-slot="dialog-trigger"]) {
    display: flex;
    align-items: center;
    gap: 0.4rem;
    height: 2rem;
    padding: 0 0.7rem;
    border: 1px solid var(--line);
    border-radius: var(--radius);
    background: none;
    color: var(--muted);
    font: inherit;
    font-size: 0.8125rem;
    white-space: nowrap;
    cursor: pointer;
  }

  .palette :global([data-slot="dialog-trigger"]:hover) {
    border-color: var(--muted);
    color: var(--text);
  }

  .palette :global(svg) {
    width: 1rem;
    height: 1rem;
  }

  kbd {
    margin-left: 0.25rem;
    font: inherit;
    font-size: 0.75rem;
  }

  @media (max-width: 40rem) {
    .palette :global([data-slot="dialog-trigger"]) {
      width: 2.25rem;
      padding: 0;
      border: 0;
      justify-content: center;
    }

    .palette :global([data-slot="dialog-trigger"] svg) {
      width: 1.25rem;
      height: 1.25rem;
    }

    .palette :global([data-slot="dialog-trigger"] span) {
      display: none;
    }
  }

  /* They are drawn above everything else. */
  :global(.palette-backdrop) {
    position: fixed;
    inset: 0;
    z-index: 20;
    background: rgb(0 0 0 / 45%);
  }

  :global(.palette-dialog) {
    position: fixed;
    /* In the middle, and it stays where it is while the list gets shorter. */
    top: max(1rem, 50dvh - 15rem);
    right: 0;
    left: 0;
    z-index: 21;
    overflow: hidden;
    width: min(36rem, 100vw - 2rem);
    margin: 0 auto;
    padding: 0;
    border: 1px solid var(--line);
    border-radius: calc(var(--radius) + 4px);
    background: var(--panel);
    box-shadow: 0 24px 64px rgb(0 0 0 / 45%);
    color: var(--text);
    outline: none;
  }

  :global(.palette-title) {
    position: absolute;
    overflow: hidden;
    width: 1px;
    height: 1px;
    clip-path: inset(50%);
  }

  .field {
    display: flex;
    align-items: center;
    gap: 0.6rem;
    padding: 0 1rem;
    border-bottom: 1px solid var(--line);
    color: var(--muted);
  }

  .field :global(input) {
    flex: 1;
    min-width: 0;
    padding: 0.9rem 0;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font: inherit;
  }

  .field :global(input::placeholder) {
    color: var(--muted);
  }

  :global(.palette-dialog [data-slot="command-list"]) {
    overflow-y: auto;
    max-height: min(25rem, 100dvh - 8rem);
    padding: 0.4rem;
  }

  :global(.palette-dialog [data-slot="command-item"]) {
    display: flex;
    justify-content: space-between;
    gap: 1rem;
    padding: 0.5rem 0.65rem;
    border-radius: var(--radius);
    font-size: 0.875rem;
    cursor: pointer;
  }

  :global(.palette-dialog [data-slot="command-item"] strong) {
    font-weight: 560;
  }

  :global(.palette-dialog [data-slot="command-item"] span) {
    flex: none;
    color: var(--muted);
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  :global(.palette-dialog [data-slot="command-item"][data-highlighted]) {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
  }

  :global(.palette-dialog [data-slot="command-empty"]) {
    padding: 0 1rem 1.25rem;
    color: var(--muted);
    font-size: 0.875rem;
  }
</style>
