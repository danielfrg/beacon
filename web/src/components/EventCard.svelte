<script lang="ts">
  import { Link } from "@inertiajs/svelte";
  import { download } from "../lib/recordings";
  import { formatLength, formatTime } from "../lib/time";
  import type { Camera, CameraEvent } from "../lib/types";

  let {
    event,
    camera,
    name,
    now,
  }: { event: CameraEvent; camera: Camera; name: string; now: number } = $props();

  /** How much video from before and after it belongs to it. */
  const AROUND = 5000;
  /** The minute it ends in has to be recorded completely. */
  const READY_AFTER = 85_000;

  /** Until then it can go on: its end is saved every minute. */
  const OVER_AFTER = 125_000;

  const path = $derived(`/cameras/${encodeURIComponent(camera.id)}`);
  const isReady = $derived(event.has_video && now - event.end > READY_AFTER);
  const isOver = $derived(now - event.end > OVER_AFTER);
  let hasPicture = $state(true);
</script>

{#snippet content()}
  <div class="picture">
    {#if hasPicture}
      <img
        src={`/api${path}/events/${event.id}/picture`}
        alt=""
        loading="lazy"
        onerror={() => (hasPicture = false)}
      />
    {/if}
  </div>
  <div class="text">
    <h3>{name} <span title="How sure the detector was">{event.score}%</span></h3>
    <p>{camera.name}</p>
    <p>
      <time datetime={new Date(event.start).toISOString()}>{formatTime(event.start)}</time>
      · {isOver ? formatLength(event.end - event.start) : "just now"}
    </p>
  </div>
{/snippet}

<article>
  {#if event.has_video}
    <Link href={`${path}/history?at=${event.start - AROUND}`}>{@render content()}</Link>
  {:else}
    {@render content()}
  {/if}
  {#if isReady}
    <a
      class="download"
      aria-label="Download the video"
      title="Download the video"
      {...download(camera, event.start - AROUND, event.end + AROUND)}
    >
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4v11M7 10.5l5 5 5-5M5 20h14" /></svg>
    </a>
  {/if}
</article>

<style>
  article {
    position: relative;
    overflow: hidden;
    height: 100%;
    border-radius: var(--radius);
    background: var(--panel);
  }

  article:has(> :global(a:first-child:hover)) {
    background: var(--raised);
  }

  .picture {
    aspect-ratio: 1;
    background: var(--screen);
  }

  img {
    display: block;
    width: 100%;
    height: 100%;
    object-fit: cover;
  }

  .text {
    padding: 0.5rem 0.6rem 0.6rem;
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  h3 {
    margin: 0;
    font-size: 0.875rem;
    font-weight: 640;
  }

  h3 span {
    color: var(--muted);
    font-weight: 400;
  }

  p {
    color: var(--muted);
  }

  .download {
    position: absolute;
    right: 0.4rem;
    bottom: 0.4rem;
    display: grid;
    place-items: center;
    width: 2rem;
    height: 2rem;
    border-radius: var(--radius);
  }

  .download:hover {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  svg {
    width: 1.2rem;
    height: 1.2rem;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.75;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
</style>
