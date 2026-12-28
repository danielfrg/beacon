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

  <div class="page">
    <div class="top">
      {#if cameras.length === 0}
        <p class="empty">There are no cameras yet. They are in Beacon’s configuration file.</p>
      {:else}
        <div class={["wall", { few: cameras.length <= 4, single: cameras.length === 1 }]}>
          {#each cameras as camera, i (camera.id)}
            <div class={{ main: i === 0 }}>
              <Tile {camera} {at} {now} {playing} clips={clips[camera.id] ?? []} event={last.get(camera.id)} />
            </div>
          {/each}
        </div>
        <aside aria-label="Latest events">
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

  .top {
    flex: 1;
    min-height: 0;
    display: flex;
    gap: 0.75rem;
    padding: var(--edge);
    container-type: size;
  }

  /* It grows first, up to its largest width, and the events get the rest. */
  .wall {
    flex: 999 1 0;
    min-width: 0;
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    align-content: start;
    gap: 0.5rem;
    overflow-y: auto;
    /* So wide that the main one fits: two thirds of the width, and 16 by 9. */
    max-width: calc((100cqh - 2 * var(--edge)) * 16 / 9 * 1.5);
  }

  .main {
    grid-column: span 2;
    grid-row: span 2;
  }

  /* The others fit in one row, so the main one gets all of the width above them. */
  .few {
    max-width: calc((100cqh - 2 * var(--edge) - 0.5rem) * 16 / 9 * 0.75);
  }

  .few .main {
    grid-column: 1 / -1;
    grid-row: auto;
  }

  .wall.single {
    max-width: calc((100cqh - 2 * var(--edge)) * 16 / 9);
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

  /* All of the width that the cameras leave. */
  aside {
    flex: 1 0 16.5rem;
    display: flex;
    flex-direction: column;
    min-height: 0;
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
    grid-template-columns: repeat(auto-fill, minmax(min(17rem, 100%), 1fr));
    align-content: start;
    column-gap: 0.75rem;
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

  @media (max-width: 52rem) {
    .top {
      display: block;
      overflow-y: auto;
      container-type: normal;
    }

    .wall,
    .wall.few {
      grid-template-columns: minmax(0, 1fr);
      overflow: visible;
      max-width: none;
    }

    .wall .main {
      grid-area: auto;
    }

    aside {
      margin-top: 1rem;
    }

    ul {
      overflow: visible;
    }

    /* The timeline says it too. */
    .clock {
      display: none;
    }
  }
</style>
