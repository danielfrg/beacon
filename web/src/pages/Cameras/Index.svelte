<script lang="ts">
  // The wall: all cameras, live or at the same moment, who was there, and the last day.
  import { Link, router } from "@inertiajs/svelte";
  import Lanes from "../../components/Lanes.svelte";
  import Layout from "../../components/Layout.svelte";
  import Tile from "../../components/Tile.svelte";
  import { AROUND, isNow, keyOf, nameOf, pageOf, pictureOf } from "../../lib/events";
  import { every } from "../../lib/every";
  import { daysBetween, loadClips, loadEvents, loadMotion, renew } from "../../lib/recordings";
  import { formatDayNear, formatShortTime, formatTime } from "../../lib/time";
  import type { Camera, CameraEvent, Clip, Motion } from "../../lib/types";

  /** The main one comes first. */
  let { cameras }: { cameras: Camera[] } = $props();

  const MINUTE = 60 * 1000;
  const DAY = 24 * 60 * MINUTE;

  let now = $state(Date.now());
  /** The moment all cameras are at. Without it, they are live. */
  let at = $state<number>();
  let playing = $state(false);
  let clips = $state.raw<Record<string, Clip[]>>({});
  let motion = $state.raw<Record<string, Motion[]>>({});
  /** Of the last day, newest first. */
  let events = $state.raw<CameraEvent[]>([]);

  const names = $derived(new Map(cameras.map((camera) => [camera.id, camera.name])));
  /** Who was there last, for each camera. */
  const last = $derived(
    new Map(cameras.map(({ id }) => [id, events.find((event) => event.camera === id && event.start <= (at ?? now))])),
  );

  $effect(() => {
    const timer = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(timer);
  });

  $effect(() =>
    every(10_000, async (signal) => {
      const since = Date.now() - DAY;
      const days = await Promise.all(daysBetween(since, Date.now()).map((day) => loadEvents(day, signal)));
      events = days
        .flat()
        .filter((event) => event.end > since && names.has(event.camera))
        .sort((a, b) => b.start - a.start);
    }),
  );

  $effect(() => {
    const ids = cameras.map((camera) => camera.id);
    const known: Record<string, { clips: Clip[]; motion: Motion[] }> = {};
    return every(20_000, async (signal) => {
      const oldest = Date.now() - DAY - MINUTE;
      await Promise.all(
        ids.map(async (id) => {
          const before = known[id];
          // Only what is new. Motion can be saved a minute after it happened.
          const since = before ? Date.now() - 5 * MINUTE : oldest;
          const [newClips, newMotion] = await Promise.all([
            loadClips(id, signal, since),
            loadMotion(id, signal, since),
          ]);
          const recent = (span: { end: number }) => span.end > oldest;
          known[id] = {
            clips: renew(before?.clips ?? [], newClips, since).filter(recent),
            motion: renew(before?.motion ?? [], newMotion, since).filter(recent),
          };
        }),
      );
      clips = Object.fromEntries(ids.map((id) => [id, known[id]!.clips]));
      motion = Object.fromEntries(ids.map((id) => [id, known[id]!.motion]));
    });
  });

  // While it plays, all cameras follow one clock.
  $effect(() => {
    if (!playing) return;
    let before = performance.now();
    const timer = setInterval(() => {
      const time = performance.now();
      if (at !== undefined) at += time - before;
      before = time;
      if (at !== undefined && at > Date.now() - 2 * MINUTE) goLive();
    }, 250);
    return () => clearInterval(timer);
  });

  function goLive() {
    at = undefined;
    playing = false;
  }

  function goTo(time: number) {
    at = Math.max(Date.now() - DAY, time);
    if (at > Date.now() - 2 * MINUTE) goLive();
  }

  function goToEvent(event: CameraEvent) {
    // Its video is only there once the minute is over, and then it can still be seen live.
    if (event.start - AROUND > Date.now() - 2 * MINUTE) return goLive();
    goTo(event.start - AROUND);
    playing = true;
  }

  const place = $derived(at === undefined ? now : at + AROUND);
  const older = $derived(events.find((event) => event.start < place - 1000));
  const newer = $derived(events.findLast((event) => event.start > place + 1000));
  const isShown = (event: CameraEvent) =>
    at !== undefined && event.start - AROUND - 1000 <= at && at <= event.end + AROUND;
</script>

<svelte:head><title>Beacon</title></svelte:head>

<Layout
  fill
  actions={{
    toggle: () => {
      if (at !== undefined) playing = !playing;
    },
    skip: (by) => goTo((at ?? now - 2 * MINUTE) + by),
    older: () => older && goToEvent(older),
    newer: () => (newer ? goToEvent(newer) : goLive()),
    live: goLive,
    camera: (index) => {
      const camera = cameras[index];
      if (camera) router.visit(pageOf(camera, at));
    },
  }}
>
  {#snippet heading()}
    {#if at === undefined}
      <h1><i></i>Live</h1>
    {:else}
      <time class="clock" datetime={new Date(at).toISOString()}>{formatDayNear(at, now)} {formatTime(at)}</time>
      <button type="button" class="button primary" onclick={goLive}>Back to live</button>
    {/if}
  {/snippet}

  <div class="page" style:--cameras={cameras.length}>
    <div class="top">
      {#if cameras.length === 0}
        <p class="empty">There are no cameras yet. They are in Beacon’s configuration file.</p>
      {:else}
        {#snippet tile(camera: Camera)}
          <Tile {camera} {at} {now} {playing} clips={clips[camera.id] ?? []} event={last.get(camera.id)} />
        {/snippet}
        <div class="main">{@render tile(cameras[0]!)}</div>
        <aside>
          {#if cameras.length > 1}
            <div class={["others", { many: cameras.length > 3 }]}>
              {#each cameras.slice(1) as camera (camera.id)}{@render tile(camera)}{/each}
            </div>
          {/if}
          <div class="title">
            <h2>Events</h2>
            <Link href="/events">All events</Link>
          </div>
          <ul>
            {#each events.slice(0, 40) as event (keyOf(event))}
              <li>
                <button type="button" class={{ shown: isShown(event) }} onclick={() => goToEvent(event)}>
                  <img src={pictureOf(event)} alt="" loading="lazy" />
                  <span><strong>{nameOf(event)}</strong>{names.get(event.camera)}</span>
                  <time datetime={new Date(event.start).toISOString()}>
                    {isNow(event, now) ? "Now" : formatShortTime(event.start)}
                  </time>
                </button>
              </li>
            {:else}
              <li class="empty">Nobody, in the last 24 hours.</li>
            {/each}
          </ul>
        </aside>
      {/if}
    </div>
    {#if cameras.length > 0}
      <Lanes {cameras} {at} {now} span={DAY} {clips} {motion} {events} onscrub={goTo} onlive={goLive} />
    {/if}
  </div>
</Layout>

<style>
  .page {
    display: flex;
    flex-direction: column;
    height: 100%;
  }

  /* The main camera is as large as the window lets it, above the timeline and with room for the others next to it. */
  .top {
    --lanes: calc(22px + 1.25rem + 1px + var(--cameras) * 16px);
    --height: calc(100dvh - var(--header) - var(--lanes) - 2 * var(--edge));
    display: grid;
    grid-template-columns: min(var(--height) * 16 / 9, 100% - 16.75rem) minmax(0, 1fr);
    gap: 0.75rem;
    padding: var(--edge);
  }

  aside {
    display: flex;
    flex-direction: column;
    min-width: 0;
    /* As high as the main camera, however much is in it. */
    contain: size;
    contain-intrinsic-size: none;
  }

  .others {
    flex: none;
    display: grid;
    gap: 0.5rem;
    overflow-y: auto;
    max-height: 65%;
    margin: -2px -2px 0.5rem;
    /* Room for the outlines. */
    padding: 2px;
  }

  .many {
    grid-template-columns: 1fr 1fr;
  }

  h1 {
    display: flex;
    align-items: center;
    gap: 0.45rem;
  }

  h1 i {
    width: 7px;
    height: 7px;
    border-radius: 50%;
    background: var(--motion);
  }

  .clock {
    padding: 0.3rem 0.6rem;
    border: 1px solid var(--line);
    border-radius: 4px;
    font-family: var(--mono);
    font-size: 0.75rem;
    white-space: nowrap;
  }

  .title {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    padding: 0.25rem 0.5rem 0.5rem;
  }

  h2 {
    font-size: 0.875rem;
    font-weight: 640;
  }

  .title :global(a) {
    color: var(--muted);
    font-size: 0.8125rem;
  }

  .title :global(a:hover) {
    color: var(--text);
  }

  ul {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(15rem, 100%), 1fr));
    align-content: start;
    flex: 1;
    min-height: 0;
    overflow-y: auto;
  }

  li button {
    display: flex;
    align-items: center;
    gap: 0.75rem;
    width: 100%;
    padding: 0.45rem 0.5rem;
    border: 0;
    border-radius: var(--radius);
    background: none;
    color: inherit;
    font: inherit;
    text-align: left;
    cursor: pointer;
  }

  li button:hover,
  .shown {
    background: var(--raised);
  }

  li button:focus-visible {
    outline-offset: -2px;
  }

  img {
    flex: none;
    width: 4rem;
    height: 4rem;
    border-radius: 4px;
    background: var(--screen);
    object-fit: cover;
  }

  li span {
    flex: 1;
    min-width: 0;
    display: grid;
    color: var(--muted);
    font-size: 0.8125rem;
  }

  li strong {
    color: var(--text);
    font-size: 0.875rem;
    font-weight: 640;
  }

  li time {
    align-self: flex-start;
    padding-top: 0.7rem;
    color: var(--muted);
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  .empty {
    padding: 0.5rem;
    color: var(--muted);
    font-size: 0.875rem;
  }

  /* In a window that is higher than wide, the others are below the main one. */
  @media (max-aspect-ratio: 5 / 4) {
    .top {
      flex: 1;
      grid-template-columns: minmax(0, 1fr);
      grid-template-rows: auto minmax(0, 1fr);
      min-height: 0;
    }

    .others {
      grid-template-columns: repeat(auto-fill, minmax(14rem, 1fr));
    }

    .page :global(section) {
      flex: none;
    }
  }

  @media (max-width: 52rem) {
    .top {
      flex: 1;
      display: block;
      min-height: 0;
      overflow-y: auto;
    }

    aside {
      contain: none;
    }

    .others {
      grid-template-columns: minmax(0, 1fr);
      max-height: none;
      margin: 0.5rem 0 1rem;
      padding: 0;
      overflow: visible;
    }

    ul {
      overflow: visible;
    }

    .page :global(section) {
      flex: none;
    }

    /* The timeline says it too. */
    .clock {
      display: none;
    }
  }
</style>
