<script lang="ts">
  // One camera, live or at a moment of its recordings, with its timeline.
  import { Link, page, router } from "@inertiajs/svelte";
  import { untrack } from "svelte";
  import Across from "../../components/Across.svelte";
  import Button from "../../components/Button.svelte";
  import DayChoice from "../../components/DayChoice.svelte";
  import Drag from "../../components/Drag.svelte";
  import Layout from "../../components/Layout.svelte";
  import Live from "../../components/Live.svelte";
  import Moment from "../../components/Moment.svelte";
  import Player from "../../components/Player.svelte";
  import SoundButton from "../../components/SoundButton.svelte";
  import Timeline from "../../components/Timeline.svelte";
  import View from "../../components/View.svelte";
  import Zoom from "../../components/Zoom.svelte";
  import { AROUND, isNow, keyOf, nameOf, pageOf, pictureOf } from "../../lib/events";
  import { every } from "../../lib/every";
  import { narrow } from "../../lib/narrow.svelte";
  import {
    daysBetween,
    daysOf,
    download,
    loadActivity,
    loadClips,
    loadEvents,
    nearestOnDay,
    renew,
    spansOf,
    type Span,
  } from "../../lib/recordings";
  import { formatDayNear, formatLength, formatShortTime, formatTime, onDay } from "../../lib/time";
  import type { Activity, Camera, CameraEvent, Clip } from "../../lib/types";

  let { camera, cameras }: { camera: Camera; cameras: Camera[] } = $props();

  const MINUTE = 60 * 1000;
  const HOUR = 60 * MINUTE;
  const DAY = 24 * HOUR;
  const speeds = [1, 2, 4, 8];
  /** The least and the most time on the timeline. */
  const [SHORTEST, LONGEST] = [2 * MINUTE, 7 * DAY];
  /** How long it takes for a minute to be ready to watch: what comes after it is live. */
  const RECORDING = 150_000;

  let clips = $state.raw<Clip[]>([]);
  let activity = $state.raw<Activity[]>([]);
  let events = $state.raw<CameraEvent[]>([]);
  /** Those of the last day, whatever the timeline shows. */
  let latest = $state.raw<CameraEvent[]>([]);
  let status = $state<"loading" | "failed" | "ready">("loading");
  let now = $state(Date.now());
  let isLive = $state(true);
  /** The moment that is shown, or now. */
  let at = $state(Date.now());
  let playing = $state(false);
  let speed = $state(1);
  let span = $state(narrow.current ? 6 * HOUR : DAY);
  /** Where the timeline starts, when it goes from left to right. */
  let from = $state(0);
  let isMoving = $state(false);

  /** The id of the visit that was chosen, until going somewhere else. */
  let chosen = $state<string>();
  const visit = $derived(chosen ? events.find((event) => event.id === chosen) : undefined);
  /** What is chosen to be downloaded. */
  let selection = $state<Span>();

  let player: Player | undefined = $state();
  let isReady = $state(false);
  let screen: HTMLElement | undefined = $state();
  let isFull = $state(false);

  const spans = $derived(spansOf(clips));
  const recordedDays = $derived(daysOf(spans));
  const newest = $derived(clips.at(-1)?.end ?? 0);

  $effect(() => {
    const { id } = camera;
    clips = [];
    status = "loading";
    let count = 0;
    // A new clip is ready every minute. Now and then all of them are loaded again, as old ones are deleted.
    return every(15_000, async (signal) => {
      const since = count % 40 === 0 ? 0 : (clips.at(-1)?.start ?? 0);
      try {
        const fresh = await loadClips(id, signal, since);
        clips = since ? renew(clips, fresh, since) : fresh;
        status = "ready";
        count += 1;
      } catch (error) {
        if (status === "loading" && !signal.aborted) status = "failed";
        throw error;
      }
    });
  });

  /** The days on the timeline. As text, so it only changes with them. */
  const days = $derived(
    (narrow.current
      ? daysBetween(at - span, Math.min(now, at + span))
      : daysBetween(Math.min(from, now), Math.min(now, from + span))
    ).join(" "),
  );
  /** Days that are over, and don't have to be loaded again while they are on the timeline. */
  let complete = new Map<string, [Activity[], CameraEvent[]]>();

  $effect(() => {
    camera.id;
    complete = new Map();
    activity = [];
    events = [];
    latest = [];
    selection = undefined;
    isMoving = false;
  });

  $effect(() => {
    const { id } = camera;
    const wanted = days.split(" ");
    let stop: (() => void) | undefined;
    // Moving fast through the days doesn't load each of them.
    const timer = setTimeout(() => {
      stop = every(15_000, async (signal) => {
        // The last ten seconds of a day are saved just after it.
        const [today] = daysBetween(Date.now() - MINUTE, Date.now());
        const loaded = await Promise.all(
          wanted.map(async (day) => ({
            day,
            found:
              complete.get(day) ??
              (await Promise.all([loadActivity(id, day, signal), loadEvents(day, signal)])),
          })),
        );
        if (signal.aborted) return;
        complete = new Map(loaded.filter(({ day }) => day < today!).map((d) => [d.day, d.found]));
        activity = loaded.flatMap((d) => d.found[0]);
        events = loaded.flatMap((d) => d.found[1]).filter((event) => event.camera === id);
      });
    }, 150);
    return () => {
      clearTimeout(timer);
      stop?.();
    };
  });

  $effect(() => {
    const { id } = camera;
    return every(15_000, async (signal) => {
      const found = await Promise.all(
        daysBetween(Date.now() - DAY, Date.now()).map((day) => loadEvents(day, signal)),
      );
      latest = found.flat().filter((event) => event.camera === id).reverse();
    });
  });

  $effect(() => {
    const timer = setInterval(() => {
      now = Date.now();
      if (isLive) at = now;
    }, 1000);
    return () => clearInterval(timer);
  });

  /** Where to go as soon as the recordings are known. */
  let pending = $state<number>();

  // The address says where to start. Another camera, or a moment that was typed, is another address.
  $effect(() => {
    const query = new URLSearchParams(page.url.split("?")[1]);
    camera.id;
    untrack(() => {
      const time = Number(query.get("at"));
      chosen = query.get("event") ?? undefined;
      isReady = false;
      if (!time) return goLive();
      pending = at = Math.min(time, Date.now());
      isLive = false;
      playing = true;
    });
  });

  $effect(() => {
    if (pending === undefined || !player || status !== "ready") return;
    const time = pending;
    pending = undefined;
    untrack(() => goTo(time));
  });

  function goLive() {
    chosen = undefined;
    pending = undefined;
    isLive = true;
    playing = false;
    isPaused = false;
    isReady = false;
    at = now = Date.now();
    // Loading the page again stays live.
    if (page.url.includes("?")) {
      router.replace({ url: page.url.split("?")[0]!, preserveState: true, preserveScroll: true });
    }
  }

  /** Goes to a moment. What wasn't recorded yet is live. */
  function goTo(time: number) {
    if (clips.length === 0 || (time > newest && Date.now() - newest < RECORDING) || time >= Date.now() - 1000) {
      return goLive();
    }
    if (isLive || !player) {
      isLive = false;
      isMoving = false;
      at = time;
      pending = time;
      return;
    }
    player.seek(time);
  }

  function skip(by: number) {
    chosen = undefined;
    if (isLive && by > 0) return;
    if (isLive) playing = true;
    // The last minute isn't there yet, so back from live is to the end of what is.
    goTo((isLive ? Math.min(at, newest) : at) + by);
  }

  /** Whether the live video stands still. */
  let isPaused = $state(false);

  function toggle() {
    if (isLive) isPaused = !isPaused;
    else playing = !playing;
  }

  /** Goes to the same time on another day, or as close to it as there are recordings that day. */
  function goToDay(day: string) {
    const time = onDay(at, day);
    chosen = undefined;
    playing = true;
    goTo(nearestOnDay(spans, time) ?? time);
  }

  let wasPlaying = false;
  let isScrubbing = false;

  function scrub(time: number) {
    chosen = undefined;
    if (!isScrubbing) {
      wasPlaying = isLive || playing;
      isScrubbing = true;
      playing = false;
    }
    // Live video goes on until there is something else to see.
    if (isLive && time > newest) return;
    goTo(time);
  }

  function scrubEnd(time: number) {
    chosen = undefined;
    playing = isScrubbing ? wasPlaying : isLive || playing;
    isScrubbing = false;
    goTo(time);
  }

  function goToVisit(event: CameraEvent) {
    playing = true;
    goTo(event.start - AROUND);
    chosen = event.id;
  }

  /** Those on the timeline and the latest ones, oldest first. */
  const known = $derived(
    [...new Map([...events, ...latest].map((event) => [event.id, event])).values()].sort((a, b) => a.start - b.start),
  );
  /** Where going to a visit ends up is still before it. */
  const place = $derived(visit?.start ?? at + AROUND);
  const older = $derived(known.findLast((event) => event.start < place - 1000));
  const newer = $derived(isLive ? undefined : known.find((event) => event.start > place + 1000));

  const isAnyRecorded = $derived(
    selection && spans.some((s) => s.start < selection!.end && s.end > selection!.start),
  );

  /** Starts with a minute, or more when that would be too small to grab. */
  function choose() {
    if (selection) return (selection = undefined);
    if (spans.length === 0) return;
    const half = Math.min(Math.max(30_000, span / 25), HOUR);
    const start = Math.max(spans[0]!.start, Math.min(at, newest - half) - half);
    selection = { start, end: Math.min(newest, start + 2 * half) };
  }

  function zoomBy(factor: number) {
    span = Math.min(LONGEST, Math.max(SHORTEST, span * factor));
  }

  function toggleFull() {
    if (document.fullscreenElement) document.exitFullscreen();
    // iPhones can't make a page as large as the screen.
    else if (screen?.requestFullscreen) screen.requestFullscreen();
    else screen?.querySelector<HTMLVideoElement & { webkitEnterFullscreen?: () => void }>("video")?.webkitEnterFullscreen?.();
  }

  /** The same moment, seen by another camera. */
  const there = (other: Camera) => pageOf(other, isLive ? undefined : at);

  let height = $state(0);
</script>

<svelte:head><title>{camera.name} · Beacon</title></svelte:head>
<svelte:document onfullscreenchange={() => (isFull = document.fullscreenElement !== null)} />

{#snippet controls()}
  <div class="left">
    <time datetime={new Date(at).toISOString()}>{formatTime(at)}</time>
    {#if recordedDays.length > 0}
      <div class="day"><DayChoice {at} {now} days={recordedDays} onchoose={goToDay} /></div>
    {/if}
    <Button label={isLive ? "Live" : "Back to live"} pressed={isLive} onclick={goLive}>
      {#snippet children()}Live{/snippet}
    </Button>
  </div>
  <div class="middle">
    <Button icon="older" label="Previous event" disabled={!older} onclick={() => older && goToVisit(older)}>
      Previous event
    </Button>
    <Button icon="back10" label="Back 10 seconds" disabled={clips.length === 0} onclick={() => skip(-10_000)} />
    <Button
      icon={isLive ? (isPaused ? "play" : "pause") : playing ? "pause" : "play"}
      label={(isLive ? isPaused : !playing) ? "Play" : "Pause"}
      wide
      onclick={toggle}
    />
    <Button icon="forward10" label="Forward 10 seconds" disabled={isLive} onclick={() => skip(10_000)} />
    <Button icon="newer" label="Next event" disabled={!newer} onclick={() => newer && goToVisit(newer)}>
      Next event
    </Button>
  </div>
  <div class="right">
    <div class="speed">
      <Button
        label="Speed"
        disabled={isLive}
        onclick={() => (speed = speeds[(speeds.indexOf(speed) + 1) % speeds.length]!)}
      >
        {speed}×
      </Button>
    </div>
    {#if camera.can_move}
      <Button
        icon="move"
        label={isMoving ? "Stop turning the camera" : "Turn the camera by dragging"}
        pressed={isMoving}
        disabled={!isLive}
        onclick={() => (isMoving = !isMoving)}
      />
    {/if}
    <SoundButton />
    <div class="save">
      <Button icon="download" label="Download a part" pressed={selection !== undefined} disabled={clips.length === 0} onclick={choose} />
    </div>
    <Button icon={isFull ? "small" : "full"} label={isFull ? "Leave full screen" : "Full screen"} onclick={toggleFull} />
  </div>
{/snippet}

<Layout
  fill
  back="/"
  camera={camera.id}
  actions={{
    toggle,
    skip,
    older: () => older && goToVisit(older),
    newer: () => (newer ? goToVisit(newer) : undefined),
    live: goLive,
    camera: (index) => {
      const other = cameras[index];
      if (other && other.id !== camera.id) router.visit(there(other));
    },
  }}
>
  {#snippet heading()}
    <h1>{camera.name}</h1>
    {#if cameras.length > 1}
      <!-- On a phone the name is where to change it. -->
      <select
        aria-label="Camera"
        value={camera.id}
        onchange={(event) => router.visit(there(cameras.find((c) => c.id === event.currentTarget.value)!))}
      >
        {#each cameras as other (other.id)}<option value={other.id}>{other.name}</option>{/each}
      </select>
    {/if}
  {/snippet}

  <div class="camera">
    {#if cameras.length > 1 && !narrow.current}
      <nav class="others" aria-label="Cameras">
        {#each cameras as other (other.id)}
          <Link href={there(other)} aria-current={other.id === camera.id ? "page" : undefined}>
            <div class="thumbnail">
              {#if isLive}<View camera={other} brief />{:else}<Moment camera={other.id} at={Math.floor(at / 5000) * 5000} />{/if}
            </div>
            {other.name}
          </Link>
        {/each}
      </nav>
    {/if}

    <div class="main">
      <section class="screen" aria-label={isLive ? "Live video" : "Recording"} bind:this={screen}>
        <div class="video">
          {#key camera.id}
            {#if !isLive}
              <Player
                bind:this={player}
                bind:isReady
                camera={camera.id}
                {clips}
                bind:at
                bind:playing
                {speed}
              />
            {/if}
            <!-- It stays until there is something of the past to see. -->
            {#if isLive || !isReady}
              <div class={["live", { waiting: !isLive }]}>
                {#if isMoving && isLive}
                  <Drag {camera}>
                    {#snippet children(isTurning)}<Live {camera} isFrozen={isTurning || isPaused} />{/snippet}
                  </Drag>
                {:else}
                  <Live {camera} isFrozen={isPaused || !isLive} />
                {/if}
              </div>
            {/if}
          {/key}
        </div>
        <div class="controls">{@render controls()}</div>
      </section>

      {#if selection}
        <div class="download">
          <p>
            <strong>{formatTime(selection.start)} – {formatTime(selection.end)}</strong>
            {formatLength(selection.end - selection.start)}
            <span>{isAnyRecorded ? "Drag its ends on the timeline." : "Nothing is recorded there."}</span>
          </p>
          <nav>
            {#if isAnyRecorded}
              <a class="button primary" {...download(camera, selection.start, selection.end)}>Download</a>
            {/if}
            <button type="button" class="button" onclick={() => (selection = undefined)}>Cancel</button>
          </nav>
        </div>
      {/if}

      {#if narrow.current && latest.length > 0}
        <ul class="latest" aria-label="Latest events">
          {#each latest.slice(0, 20) as event (keyOf(event))}
            <li>
              <button type="button" class={{ chosen: event.id === chosen }} onclick={() => goToVisit(event)}>
                <img src={pictureOf(event)} alt="" loading="lazy" />
                <strong>{nameOf(event)}</strong>
                <span>{isNow(event, now) ? "Now" : formatShortTime(event.start)}</span>
              </button>
            </li>
          {/each}
        </ul>
      {/if}

      {#if clips.length === 0}
        <p class="empty">
          {#if status === "loading"}
            Looking for recordings…
          {:else if status === "failed"}
            The recordings can’t be loaded. Trying again…
          {:else}
            Nothing is recorded yet. The first minute shows up here once it is complete.
          {/if}
        </p>
      {:else if narrow.current}
        <section class="down" aria-label="Timeline">
          <div class="tools">
            <DayChoice {at} {now} days={recordedDays} onchoose={goToDay} />
            <Zoom bind:value={span} min={SHORTEST} max={LONGEST} />
          </div>
          <div class="time" bind:clientHeight={height}>
            <Timeline
              {at}
              {now}
              {spans}
              {activity}
              {events}
              {visit}
              bind:selection
              scale={span / Math.max(1, height)}
              onscrub={scrub}
              onscrubend={scrubEnd}
              onvisit={goToVisit}
              onzoom={zoomBy}
            />
          </div>
        </section>
      {:else}
        <section class="across" aria-label="Timeline">
          <Across
            camera={camera.id}
            {at}
            {now}
            {isLive}
            {clips}
            {activity}
            {events}
            {visit}
            bind:selection
            bind:from
            {span}
            onscrub={scrub}
            onscrubend={scrubEnd}
            onvisit={goToVisit}
            onzoom={zoomBy}
          />
          <Zoom bind:value={span} min={SHORTEST} max={LONGEST} />
        </section>
      {/if}
    </div>
  </div>
</Layout>

<style>
  .camera {
    display: flex;
    height: 100%;
    min-height: 26rem;
  }

  .others {
    flex: 0 0 9.5rem;
    display: flex;
    flex-direction: column;
    gap: 0.25rem;
    overflow-y: auto;
    padding: 0.5rem;
    border-right: 1px solid var(--line);
    background: var(--panel);
    font-size: 0.8125rem;
    font-weight: 560;
  }

  .others :global(a) {
    flex: none;
    padding: 0.3rem;
    border-radius: var(--radius);
  }

  .others :global(a:hover) {
    background: var(--raised);
  }

  .others :global(a[aria-current]) {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
  }

  .thumbnail {
    overflow: hidden;
    margin-bottom: 0.25rem;
    border-radius: 4px;
  }

  .main {
    flex: 1;
    min-width: 0;
    display: flex;
    flex-direction: column;
  }

  .screen {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    background: var(--bg);
  }

  .video {
    position: relative;
    flex: 1;
    min-height: 0;
    display: grid;
    place-items: center;
    container-type: size;
    background: var(--screen);
  }

  /* As large as fits. */
  .live {
    width: min(100cqw, 100cqh * 16 / 9);
  }

  .waiting {
    position: absolute;
  }

  .controls {
    display: grid;
    grid-template-columns: 1fr auto 1fr;
    align-items: center;
    gap: 0.5rem 1rem;
    padding: 0.5rem 0.75rem;
    border-top: 1px solid var(--line);
  }

  .left,
  .middle,
  .right {
    display: flex;
    align-items: center;
    gap: 0.4rem;
  }

  .right {
    justify-content: flex-end;
  }

  time {
    min-width: 7.6rem;
    padding: 0.35rem 0.6rem;
    border: 1px solid var(--line);
    border-radius: 4px;
    background: var(--bg);
    font-family: var(--mono);
    font-size: 0.75rem;
    text-align: center;
    white-space: nowrap;
  }

  .across {
    display: grid;
    grid-template-columns: 1fr auto;
    align-items: center;
    gap: 0.75rem;
    padding: 0.4rem 0.75rem 0.65rem;
    border-top: 1px solid var(--line);
    background: var(--panel);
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

  .empty {
    padding: 0.75rem;
    border-top: 1px solid var(--line);
    color: var(--muted);
    font-size: 0.875rem;
  }

  select {
    display: none;
  }

  @media (min-width: 52.01rem) and (max-width: 75rem) {
    time {
      display: none;
    }
  }

  /* On a phone: the video, what to do with it, who was there, and the time from top to bottom. */
  @media (max-width: 52rem) {
    .camera {
      min-height: 0;
    }

    .screen {
      flex: none;
    }

    .video {
      flex: none;
      aspect-ratio: 16 / 9;
    }

    .screen:fullscreen .video {
      flex: 1;
      aspect-ratio: auto;
    }

    .controls {
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      gap: 0.4rem;
      padding: 0.5rem;
      border-top: 0;
      border-bottom: 1px solid var(--line);
    }

    .left,
    .middle,
    .right {
      gap: 0.25rem;
    }

    /* The timeline says it too. */
    time,
    .left .day {
      display: none;
    }

    .speed,
    .save {
      display: contents;
    }

    .latest {
      flex: none;
      display: flex;
      gap: 0.5rem;
      overflow-x: auto;
      padding: 0.6rem 0.5rem;
      border-bottom: 1px solid var(--line);
      scrollbar-width: none;
    }

    .latest button {
      display: grid;
      width: 4.5rem;
      padding: 0;
      border: 0;
      background: none;
      color: var(--muted);
      font: inherit;
      font-size: 0.75rem;
      line-height: 1.3;
      text-align: left;
      font-variant-numeric: tabular-nums;
      cursor: pointer;
    }

    .latest img {
      width: 4.5rem;
      height: 4.5rem;
      margin-bottom: 0.25rem;
      border-radius: var(--radius);
      background: var(--screen);
      object-fit: cover;
    }

    .latest .chosen img {
      box-shadow: 0 0 0 2px var(--accent-line);
    }

    .latest strong {
      color: var(--text);
      font-weight: 640;
    }

    .down {
      flex: 1;
      min-height: 0;
      display: flex;
      flex-direction: column;
    }

    .tools {
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 0.4rem 0.5rem 0;
    }

    .down .time {
      flex: 1;
      min-height: 0;
    }

    h1 {
      display: none;
    }

    h1:only-child,
    select {
      display: block;
    }

    select {
      max-width: 10rem;
      padding: 0.25rem 0;
      border: 0;
      background: none;
      color: inherit;
      font: inherit;
      font-weight: 640;
      text-align: center;
      text-align-last: center;
    }
  }
</style>
