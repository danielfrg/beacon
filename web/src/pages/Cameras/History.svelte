<script lang="ts">
  import { Link } from "@inertiajs/svelte";
  import Choice from "../../components/Choice.svelte";
  import Layout from "../../components/Layout.svelte";
  import Player from "../../components/Player.svelte";
  import SoundButton from "../../components/SoundButton.svelte";
  import Timeline from "../../components/Timeline.svelte";
  import View from "../../components/View.svelte";
  import Zoom from "../../components/Zoom.svelte";
  import {
    daysBetween,
    download,
    loadActivity,
    loadClips,
    loadEvents,
    loadMotion,
    nearest,
    spansOf,
    type Span,
  } from "../../lib/recordings";
  import { dayOf, formatDay, formatLength, formatTime, onDay } from "../../lib/time";
  import type { Activity, Camera, CameraEvent, Clip, Motion } from "../../lib/types";

  let { camera, cameras }: { camera: Camera; cameras: Camera[] } = $props();

  const speeds = ["1×", "2×", "4×", "8×"] as const;
  /** Milliseconds in a pixel of the timeline, zoomed in and out as far as possible. */
  const [CLOSEST, FARTHEST] = [100, 120_000];

  let clips = $state.raw<Clip[]>([]);
  let motion = $state.raw<Motion[]>([]);
  let activity = $state.raw<Activity[]>([]);
  let events = $state.raw<CameraEvent[]>([]);
  let status = $state<"loading" | "failed" | "ready">("loading");
  let now = $state(Date.now());
  // Changing cameras stays at the same moment.
  let at = $state(Number(new URLSearchParams(location.search).get("at")) || Date.now());
  let playing = $state(false);
  let speed = $state<(typeof speeds)[number]>("1×");
  let zoom = $state(55);

  /** What is chosen to be downloaded. */
  let selection = $state<Span>();

  let player: Player | undefined = $state();
  let screen: HTMLElement | undefined = $state();

  const spans = $derived(spansOf(clips));
  const scale = $derived(FARTHEST * (CLOSEST / FARTHEST) ** (zoom / 100));
  const path = $derived(`/cameras/${encodeURIComponent(camera.id)}`);

  $effect(() => {
    const { id } = camera;
    const stop = new AbortController();
    let timer: ReturnType<typeof setTimeout>;
    clips = [];
    motion = [];
    status = "loading";

    // A new clip is ready every minute.
    async function refresh() {
      try {
        [clips, motion] = await Promise.all([
          loadClips(id, stop.signal),
          loadMotion(id, stop.signal),
        ]);
        status = "ready";
      } catch {
        if (stop.signal.aborted) return;
        if (status === "loading") status = "failed";
      }
      timer = setTimeout(refresh, 15_000);
    }

    refresh();
    return () => {
      stop.abort();
      clearTimeout(timer);
    };
  });

  /** The days on the timeline, however tall the window is. As text, so it only changes with them. */
  const days = $derived(
    daysBetween(at - 2000 * scale, Math.min(now, at + 1000 * scale)).join(" "),
  );
  /** Days that are over, and don't have to be loaded again while they are on the timeline. */
  let complete = new Map<string, [Activity[], CameraEvent[]]>();

  $effect(() => {
    camera.id;
    complete = new Map();
    activity = [];
    events = [];
    selection = undefined;
  });

  $effect(() => {
    const { id } = camera;
    const wanted = days.split(" ");
    const stop = new AbortController();

    async function refresh() {
      // The last ten seconds of a day are saved just after it.
      const [today] = daysBetween(Date.now() - 60_000, Date.now());
      try {
        const loaded = await Promise.all(
          wanted.map(async (day) => ({
            day,
            found:
              complete.get(day) ??
              (await Promise.all([
                loadActivity(id, day, stop.signal),
                loadEvents(day, stop.signal),
              ])),
          })),
        );
        if (stop.signal.aborted) return;
        complete = new Map(loaded.filter(({ day }) => day < today!).map((d) => [d.day, d.found]));
        activity = loaded.flatMap((d) => d.found[0]);
        events = loaded.flatMap((d) => d.found[1]).filter((event) => event.camera === id);
      } catch {
        if (stop.signal.aborted) return;
      }
      timer = setTimeout(refresh, 15_000);
    }

    // Moving fast through the days doesn't load each of them.
    let timer = setTimeout(refresh, 150);
    return () => {
      stop.abort();
      clearTimeout(timer);
    };
  });

  $effect(() => {
    const timer = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(timer);
  });

  // Starts playing as soon as there is something to play.
  let started = "";
  $effect(() => {
    if (!player || clips.length === 0 || started === camera.id) return;
    started = camera.id;
    playing = true;
    goTo(at);
  });

  /** Goes to a moment, or to the closest one that was recorded. */
  function goTo(time: number) {
    const found = nearest(clips, time);
    if (found !== undefined) player?.seek(found);
  }

  let wasPlaying = false;
  let scrubbing = $state(false);

  function scrub(time: number) {
    if (!scrubbing) {
      wasPlaying = playing;
      scrubbing = true;
      playing = false;
    }
    player?.seek(time);
  }

  function scrubEnd(time: number) {
    if (scrubbing) playing = wasPlaying;
    scrubbing = false;
    goTo(time);
  }

  const isAnyRecorded = $derived(
    selection && spans.some((s) => s.start < selection!.end && s.end > selection!.start),
  );

  /** Starts with a minute, or more when that would be too small to grab. */
  function choose() {
    if (selection) return (selection = undefined);
    const half = Math.min(Math.max(30_000, 40 * scale), 60 * 60_000);
    const start = Math.max(spans[0]!.start, Math.min(at, spans.at(-1)!.end - half) - half);
    selection = { start, end: Math.min(spans.at(-1)!.end, start + 2 * half) };
  }

  function zoomBy(factor: number) {
    const step = (Math.log(factor) / Math.log(FARTHEST / CLOSEST)) * 100;
    zoom = Math.min(100, Math.max(0, zoom - step));
  }

  function toggleFullscreen() {
    if (document.fullscreenElement) document.exitFullscreen();
    else screen?.requestFullscreen();
  }
</script>

<svelte:head><title>{camera.name}, history · Beacon</title></svelte:head>

<Layout fill>
  {#snippet heading()}
    <h1>{camera.name}</h1>
    <span class="subtitle">History</span>
  {/snippet}
  {#snippet tools()}
    <nav>
      <Link class="button" href={path}>Live</Link>
    </nav>
  {/snippet}

  <div class="history">
    {#if cameras.length > 1}
      <ul class="cameras">
        {#each cameras as other (other.id)}
          <li class={{ current: other.id === camera.id }}>
            <Link
              href={`/cameras/${encodeURIComponent(other.id)}/history?at=${Math.floor(at / 1000) * 1000}`}
              aria-current={other.id === camera.id ? "page" : undefined}
            >
              <div class="thumbnail"><View camera={other} /></div>
              {other.name}
            </Link>
          </li>
        {/each}
      </ul>
    {/if}

    {#if clips.length > 0}
      <section class="time" aria-label="Timeline">
        <label class="day">
          <span>{formatDay(at)}</span>
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 10l5 5 5-5" /></svg>
          <input
            type="date"
            aria-label="Day"
            value={dayOf(at)}
            min={dayOf(clips[0]!.start)}
            max={dayOf(now)}
            onclick={(event) => event.currentTarget.showPicker?.()}
            onchange={(event) => event.currentTarget.value && goTo(onDay(at, event.currentTarget.value))}
          />
        </label>
        <Zoom bind:value={zoom} />
        <div class="scale">
          <Timeline
            {at}
            {now}
            {spans}
            {motion}
            {activity}
            {events}
            bind:selection
            {scale}
            onscrub={scrub}
            onscrubend={scrubEnd}
            onzoom={zoomBy}
          />
          <Link class="to-live" href={path} aria-label="Go to live" title="Go to live">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19V5M6 11l6-6 6 6" /></svg>
          </Link>
        </div>
      </section>

      <section class="screen" aria-label="Recording" bind:this={screen}>
        <div class="video">
          {#key camera.id}
            <Player
              bind:this={player}
              camera={camera.id}
              {clips}
              bind:at
              bind:playing
              speed={parseInt(speed)}
            />
          {/key}
        </div>
        <div class="controls">
          <time datetime={new Date(at).toISOString()}>{formatTime(at)}</time>
          <div class="buttons">
            <button type="button" aria-label="Back 10 seconds" onclick={() => goTo(at - 10_000)}>
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M4 5v5h5M4.6 10a8 8 0 1 1-.4 4" /><text x="12.5" y="15.5">10</text>
              </svg>
            </button>
            <button
              type="button"
              class="play"
              aria-label={playing ? "Pause" : "Play"}
              onclick={() => (playing = !playing)}
            >
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path class="solid" d={playing ? "M7 5h3.5v14H7zM13.5 5H17v14h-3.5z" : "M8 5l11 7-11 7z"} />
              </svg>
            </button>
            <button type="button" aria-label="Forward 10 seconds" onclick={() => goTo(at + 10_000)}>
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M20 5v5h-5M19.4 10a8 8 0 1 0 .4 4" /><text x="11.5" y="15.5">10</text>
              </svg>
            </button>
          </div>
          <div class="right">
            <Choice label="Speed" options={speeds} bind:value={speed} />
            <SoundButton />
            <button
              type="button"
              aria-label="Download"
              title="Download a part"
              aria-pressed={selection !== undefined}
              onclick={choose}
            >
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M12 4v11M7 10.5l5 5 5-5M5 20h14" />
              </svg>
            </button>
            <button type="button" aria-label="Full screen" onclick={toggleFullscreen}>
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5" />
              </svg>
            </button>
          </div>
        </div>
        {#if selection}
          <div class="download">
            <p>
              <strong>{formatTime(selection.start)} – {formatTime(selection.end)}</strong>
              {formatLength(selection.end - selection.start)}
              <span>
                {isAnyRecorded ? "Drag its ends on the timeline." : "Nothing is recorded there."}
              </span>
            </p>
            <nav>
              {#if isAnyRecorded}
                <a class="button primary" {...download(camera, selection.start, selection.end)}>
                  Download
                </a>
              {/if}
              <button type="button" class="button" onclick={() => (selection = undefined)}>Cancel</button>
            </nav>
          </div>
        {/if}
      </section>
    {:else}
      <p class="empty">
        {#if status === "loading"}
          Looking for recordings…
        {:else if status === "failed"}
          The recordings can't be loaded. Trying again…
        {:else}
          Nothing is recorded yet. The first minute shows up here once it is complete. Recording is
          turned on in Beacon's configuration file.
        {/if}
      </p>
    {/if}
  </div>
</Layout>

<style>
  .subtitle {
    color: var(--muted);
    font-size: 0.875rem;
  }

  /* Panels next to each other, with a line between them. */
  .history {
    display: flex;
    height: 100%;
    min-height: 24rem;
  }

  .cameras,
  .time {
    border-right: 1px solid var(--line);
    background: var(--panel);
  }

  .cameras {
    flex: 0 0 9.5rem;
    display: flex;
    flex-direction: column;
    gap: 0.25rem;
    overflow-y: auto;
    padding: 0.4rem;
    font-size: 0.8125rem;
    font-weight: 560;
  }

  .cameras li {
    flex: none;
    border-radius: var(--radius);
  }

  .cameras li:hover {
    background: var(--raised);
  }

  .cameras .current {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
  }

  .cameras :global(a) {
    display: block;
    padding: 0.35rem;
    border-radius: var(--radius);
  }

  .thumbnail {
    overflow: hidden;
    margin-bottom: 0.25rem;
    border-radius: 4px;
  }

  .time {
    flex: 0 0 14.5rem;
    display: flex;
    flex-direction: column;
  }

  .time > :global(.zoom) {
    padding: 0.25rem 0.35rem;
  }

  .day {
    position: relative;
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 0.5rem 0.6rem 0.5rem 0.75rem;
    border-bottom: 1px solid var(--line);
    font-size: 0.8125rem;
    font-weight: 560;
  }

  .day:hover {
    background: var(--raised);
  }

  .day:focus-within {
    outline: 2px solid var(--accent-line);
    outline-offset: -2px;
  }

  .day svg {
    width: 1rem;
    height: 1rem;
  }

  /* The day is written our way, and a click anywhere opens the browser's calendar. */
  .day input {
    position: absolute;
    inset: 0;
    width: 100%;
    opacity: 0;
    cursor: pointer;
  }

  .scale {
    position: relative;
    flex: 1;
    min-height: 0;
  }

  .scale :global(.to-live) {
    position: absolute;
    right: 0.5rem;
    bottom: 0.5rem;
    display: grid;
    place-items: center;
    width: 2rem;
    height: 2rem;
    border-radius: var(--radius);
    background: var(--raised);
  }

  .scale :global(.to-live:hover) {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  .screen {
    flex: 1;
    min-width: 0;
    display: flex;
    flex-direction: column;
    background: var(--panel);
  }

  .video {
    flex: 1;
    min-height: 0;
  }

  .controls {
    display: grid;
    grid-template-columns: 1fr auto 1fr;
    align-items: center;
    gap: 0.5rem 1rem;
    padding: 0.5rem 0.75rem;
    border-top: 1px solid var(--line);
  }

  time {
    justify-self: start;
    padding: 0.35rem 0.6rem;
    border: 1px solid var(--line);
    border-radius: 4px;
    background: var(--bg);
    font-family: var(--mono);
    font-size: 0.8125rem;
  }

  .buttons,
  .right {
    display: flex;
    align-items: center;
    gap: 0.4rem;
  }

  .right {
    justify-content: flex-end;
  }

  .controls button {
    display: grid;
    place-items: center;
    width: 2.25rem;
    height: 2rem;
    padding: 0;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: var(--text);
    cursor: pointer;
  }

  .controls button[aria-pressed="true"][title="Download a part"] {
    background: var(--text);
    color: var(--bg);
  }

  .download {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 0.5rem 1rem;
    padding: 0.5rem 0.75rem;
    border-top: 1px solid var(--line);
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  .download strong {
    margin-right: 0.4rem;
    font-weight: 640;
  }

  .download span {
    margin-left: 0.4rem;
    color: var(--muted);
  }

  .controls button:hover {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  .history svg,
  .history :global(.to-live svg) {
    fill: none;
    stroke: currentColor;
    stroke-width: 1.75;
    stroke-linecap: round;
    stroke-linejoin: round;
  }

  .controls svg,
  .history :global(.to-live svg) {
    width: 1.3rem;
    height: 1.3rem;
  }

  .history .solid {
    fill: currentColor;
    stroke: none;
  }

  svg text {
    fill: currentColor;
    stroke: none;
    font-size: 7.5px;
    font-weight: 700;
    text-anchor: middle;
  }

  .empty {
    max-width: 34rem;
    padding: var(--edge);
    color: var(--muted);
  }

  /* On a phone: the video on top, and the timeline below it. */
  @media (max-width: 52rem) {
    .history {
      flex-direction: column;
      min-height: 39rem;
    }

    .cameras,
    .time {
      border-right: 0;
      border-bottom: 1px solid var(--line);
    }

    .cameras {
      flex: none;
      flex-direction: row;
      overflow: auto hidden;
    }

    .cameras li {
      width: 6rem;
    }

    .screen {
      order: 1;
      flex: none;
      border-bottom: 1px solid var(--line);
    }

    .video {
      flex: none;
      aspect-ratio: 16 / 9;
    }

    .controls {
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      padding: 0.5rem;
    }

    /* The timeline right below says it too. */
    time {
      display: none;
    }

    .time {
      order: 2;
      flex: 1;
      min-height: 16rem;
    }
  }
</style>
