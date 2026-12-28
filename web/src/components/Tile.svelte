<script lang="ts">
  // A camera on the wall: a picture a second, or how it was at a moment. Live video only on the full screen.
  import { Link } from "@inertiajs/svelte";
  import { capitalize, isNow, pageOf, timelineOf } from "../lib/events";
  import { formatDayNear, formatShortTime } from "../lib/time";
  import type { Camera, CameraEvent, Clip } from "../lib/types";
  import Icon from "./Icon.svelte";
  import Live from "./Live.svelte";
  import { sound } from "../lib/sound.svelte";
  import Still from "./Still.svelte";
  import View from "./View.svelte";

  let {
    camera,
    at,
    now,
    clips,
    playing,
    event,
  }: {
    camera: Camera;
    /** Without it, it is live. */
    at?: number;
    now: number;
    clips: Clip[];
    playing: boolean;
    /** Who was there last. */
    event?: CameraEvent;
  } = $props();

  let tile: HTMLElement;
  let isPointed = $state(false);
  let isFull = $state(false);

  const isThere = $derived(event !== undefined && at === undefined && isNow(event, now));
  const when = $derived.by(() => {
    if (!event) return "";
    const day = formatDayNear(event.start, now);
    return `${day === "Today" ? "" : `${day} `}${formatShortTime(event.start)}`;
  });
</script>

<svelte:document onfullscreenchange={() => (isFull = document.fullscreenElement === tile)} />

<article
  bind:this={tile}
  class={{ there: isThere }}
  onpointerenter={(event) => (isPointed = event.pointerType === "mouse")}
  onpointerleave={() => (isPointed = false)}
>
  <Link href={pageOf(camera, at)} aria-label={camera.name}>
    {#if at !== undefined}
      <Still camera={camera.id} {clips} {at} {playing} />
    {:else if isFull}
      <Live {camera} />
    {:else}
      <View {camera} />
    {/if}
  </Link>
  <h2>{camera.name}</h2>
  <div class="corner">
    {#if isFull && at === undefined}
      <button
        type="button"
        aria-label={sound.on ? "Turn sound off" : "Turn sound on"}
        onclick={() => (sound.on = !sound.on)}
      >
        <Icon name={sound.on ? "sound" : "silent"} />
      </button>
    {/if}
    {#if isFull || (isPointed && document.fullscreenEnabled)}
      <button
        type="button"
        aria-label={isFull ? "Leave full screen" : "Full screen"}
        onclick={() => (isFull ? document.exitFullscreen() : tile.requestFullscreen())}
      >
        <Icon name={isFull ? "small" : "full"} />
      </button>
    {/if}
    {#if event}
      <Link class="chip" href={timelineOf(event)} title="Go to when it was">
        {capitalize(event.label)}{isThere ? ", now" : ` ${when}`}
      </Link>
    {/if}
  </div>
</article>

<style>
  article {
    position: relative;
    overflow: hidden;
    border-radius: var(--radius);
    background: var(--screen);
  }

  article:hover {
    outline: 1px solid var(--muted);
  }

  .there,
  .there:hover {
    outline: 2px solid var(--seen);
  }

  article:fullscreen {
    display: grid;
    align-items: center;
  }

  article > :global(a) {
    display: block;
  }

  article > :global(a:focus-visible) {
    outline-offset: -2px;
  }

  /* On the picture, so these are the same in light and dark. */
  h2,
  .corner :global(.chip),
  .corner button {
    border-radius: 4px;
    background: rgb(20 20 20 / 78%);
    color: #f5f5f5;
    font-size: 0.8125rem;
    font-weight: 560;
  }

  h2 {
    position: absolute;
    top: 0.5rem;
    left: 0.5rem;
    padding: 0.2rem 0.55rem;
    pointer-events: none;
  }

  .corner {
    position: absolute;
    right: 0.5rem;
    bottom: 0.5rem;
    display: flex;
    align-items: center;
    gap: 0.35rem;
  }

  .corner button {
    display: grid;
    place-items: center;
    width: 2rem;
    height: 1.75rem;
    padding: 0;
    border: 0;
    cursor: pointer;
  }

  .corner :global(.chip) {
    padding: 0.2rem 0.55rem;
    color: #a9ccff;
    font-size: 0.75rem;
    font-variant-numeric: tabular-nums;
  }

  .corner :global(.chip:hover),
  .corner button:hover {
    background: #141414;
  }

  .there .corner :global(.chip) {
    background: #7db4ff;
    color: #0b1a30;
    font-weight: 640;
  }
</style>
