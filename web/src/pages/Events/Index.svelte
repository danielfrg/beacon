<script lang="ts">
  // Everyone who was there: a list, and the chosen one next to it.
  import { router } from "@inertiajs/svelte";
  import Choice from "../../components/Choice.svelte";
  import Layout from "../../components/Layout.svelte";
  import { capitalize, isNow, isOver, keyOf, nameOf, pageOf, pictureOf } from "../../lib/events";
  import { every } from "../../lib/every";
  import { narrow } from "../../lib/narrow.svelte";
  import { daysBetween, loadEvents } from "../../lib/recordings";
  import { dayOf, formatDayNear, formatLength, formatShortTime } from "../../lib/time";
  import type { Camera, CameraEvent } from "../../lib/types";
  import Chosen from "./Chosen.svelte";

  let { cameras, days }: { cameras: Camera[]; days: string[] } = $props();

  const ALL = "All";
  /** How many are added at a time. */
  const PAGE = 60;
  const DAY = 24 * 60 * 60 * 1000;

  let loaded = $state.raw(new Map<string, CameraEvent[]>());
  let status = $state<"loading" | "failed" | "ready">("loading");
  let camera = $state(ALL);
  let label = $state(ALL);
  let limit = $state(PAGE);
  let now = $state(Date.now());
  /** The key of the one that was chosen. */
  let key = $state<string>();
  let chosenPart: Chosen | undefined = $state();

  const byId = $derived(new Map(cameras.map((camera) => [camera.id, camera])));
  const newestFirst = $derived(
    [...loaded.values()]
      .flat()
      .filter((event) => byId.has(event.camera))
      .sort((a, b) => b.start - a.start),
  );
  const labels = $derived([...new Set(newestFirst.map((event) => event.label))].sort().map(capitalize));
  const found = $derived(
    newestFirst.filter(
      (event) =>
        (camera === ALL || byId.get(event.camera)!.name === camera) && (label === ALL || nameOf(event) === label),
    ),
  );
  /** On a phone there is only room for the list until one is chosen. */
  const chosen = $derived(
    newestFirst.find((event) => keyOf(event) === key) ?? (narrow.current ? undefined : found[0]),
  );
  const index = $derived(chosen ? found.findIndex((event) => keyOf(event) === keyOf(chosen)) : -1);
  const newer = $derived(index > 0 ? found[index - 1] : undefined);
  const older = $derived(found[index + 1]);

  /** The next day to load, as long as there aren't enough. */
  const missing = $derived(
    found.length < limit || index > found.length - 5 ? days.find((day) => !loaded.has(day)) : undefined,
  );
  /** The ones to show, for each day where the user is. */
  const groups = $derived.by(() => {
    const groups: { day: string; events: CameraEvent[] }[] = [];
    for (const event of found.slice(0, Math.max(limit, index + 1))) {
      const day = dayOf(event.start);
      if (groups.at(-1)?.day !== day) groups.push({ day, events: [] });
      groups.at(-1)!.events.push(event);
    }
    return groups;
  });

  $effect(() => {
    if (!missing) {
      status = "ready";
      return;
    }
    const day = missing;
    status = "loading";
    return every(5000, async (signal) => {
      try {
        const events = await loadEvents(day, signal);
        loaded = new Map(loaded).set(day, events);
      } catch (error) {
        if (!signal.aborted) status = "failed";
        throw error;
      }
    });
  });

  // New ones show up on their own. They belong to the day they started on.
  $effect(() =>
    every(10_000, async (signal) => {
      now = Date.now();
      const newest = await Promise.all(
        daysBetween(now - DAY, now).map(async (day) => [day, await loadEvents(day, signal)] as const),
      );
      loaded = new Map([...loaded, ...newest]);
    }),
  );

  // The first one is chosen without a click, and stays it when there are newer ones.
  $effect(() => {
    if (!key && chosen) key = keyOf(chosen);
  });

  let list: HTMLElement;

  function choose(event: CameraEvent | undefined) {
    if (!event) return;
    key = keyOf(event);
    requestAnimationFrame(() => list?.querySelector("[aria-current]")?.scrollIntoView({ block: "nearest" }));
  }

  /** After another filter, one that it shows. */
  $effect(() => {
    if (key && index < 0 && found[0] && !narrow.current) key = keyOf(found[0]);
  });
</script>

<svelte:head><title>Events · Beacon</title></svelte:head>

<Layout
  fill
  actions={{
    toggle: () => chosenPart?.toggle(),
    skip: (by) => chosenPart?.skip(by),
    older: () => choose(older),
    newer: () => choose(newer),
    live: () => chosen && router.visit(pageOf(chosen.camera)),
    camera: (index) => {
      const other = cameras[index];
      if (other) router.visit(pageOf(other, chosen?.start));
    },
  }}
>
  <div class={["events", { open: narrow.current && chosen }]}>
    <section class="list" aria-label="Events">
      <div class="filters">
        {#if cameras.length > 1}
          <Choice label="Camera" options={[ALL, ...cameras.map((c) => c.name)]} bind:value={camera} />
        {/if}
        {#if labels.length > 1}<Choice label="What" options={[ALL, ...labels]} bind:value={label} />{/if}
      </div>
      <div class="scroll" bind:this={list}>
        {#each groups as group (group.day)}
          <h2>{formatDayNear(group.events[0]!.start, now)}</h2>
          <ul>
            {#each group.events as event (keyOf(event))}
              <li>
                <button
                  type="button"
                  aria-current={chosen && keyOf(event) === keyOf(chosen) ? "true" : undefined}
                  onclick={() => (key = keyOf(event))}
                >
                  <img src={pictureOf(event)} alt="" loading="lazy" />
                  <span><strong>{nameOf(event)}</strong>{byId.get(event.camera)!.name}</span>
                  <span class="when">
                    <time datetime={new Date(event.start).toISOString()}>{formatShortTime(event.start)}</time>
                    {isNow(event, now) ? "Now" : isOver(event, now) ? formatLength(event.end - event.start) : ""}
                  </span>
                </button>
              </li>
            {/each}
          </ul>
        {/each}

        {#if status === "failed"}
          <p>The events can’t be loaded. Trying again…</p>
        {:else if status === "loading"}
          <p>Looking for events…</p>
        {:else if found.length === 0}
          <p>
            {newestFirst.length > 0
              ? "There are no events like that."
              : "Nobody was there yet. When the detector sees someone, the visit shows up here."}
          </p>
        {:else if found.length > limit}
          <button type="button" class="button more" onclick={() => (limit += PAGE)}>Show older ones</button>
        {/if}
      </div>
    </section>

    {#if chosen}
      {#key keyOf(chosen)}
        <Chosen
          bind:this={chosenPart}
          event={chosen}
          camera={byId.get(chosen.camera)!}
          others={cameras.filter((camera) => camera.id !== chosen.camera)}
          {now}
          hasOlder={older !== undefined}
          hasNewer={newer !== undefined}
          onolder={() => choose(older)}
          onnewer={() => choose(newer)}
          onclose={() => (key = undefined)}
        />
      {/key}
    {/if}
  </div>
</Layout>

<style>
  .events {
    display: flex;
    height: 100%;
  }

  .list {
    flex: 0 0 21rem;
    display: flex;
    flex-direction: column;
    min-height: 0;
    border-right: 1px solid var(--line);
  }

  .filters {
    display: flex;
    flex-wrap: wrap;
    gap: 0.5rem;
    padding: 0.75rem;
  }

  .filters:empty {
    display: none;
  }

  .scroll {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 0 0.5rem 0.75rem;
  }

  h2 {
    padding: 0.6rem 0.5rem 0.3rem;
    font-size: 0.8125rem;
    font-weight: 640;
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

  li button:hover {
    background: var(--raised);
  }

  li button[aria-current] {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
  }

  li button:focus-visible {
    outline-offset: -2px;
  }

  img {
    flex: none;
    width: 3.75rem;
    height: 3.75rem;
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

  strong {
    color: var(--text);
    font-size: 0.875rem;
    font-weight: 640;
  }

  li .when {
    flex: none;
    justify-items: end;
    font-variant-numeric: tabular-nums;
  }

  .when time {
    color: var(--text);
  }

  p {
    padding: 0.5rem;
    color: var(--muted);
    font-size: 0.875rem;
  }

  .more {
    margin: 0.5rem;
  }

  @media (max-width: 52rem) {
    .list {
      flex: 1;
      min-width: 0;
      border-right: 0;
    }

    .open .list {
      display: none;
    }
  }
</style>
