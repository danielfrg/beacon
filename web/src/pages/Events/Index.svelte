<script lang="ts">
  import Choice from "../../components/Choice.svelte";
  import EventCard from "../../components/EventCard.svelte";
  import Layout from "../../components/Layout.svelte";
  import { daysBetween, loadEvents } from "../../lib/recordings";
  import { dayOf, formatDay } from "../../lib/time";
  import type { Camera, CameraEvent } from "../../lib/types";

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

  const byId = $derived(new Map(cameras.map((camera) => [camera.id, camera])));
  const newestFirst = $derived([...loaded.values()].flat().sort((a, b) => b.start - a.start));
  const labels = $derived([...new Set(newestFirst.map((event) => event.label))].sort());
  const found = $derived(
    newestFirst.filter(
      (event) =>
        byId.has(event.camera) &&
        (camera === ALL || byId.get(event.camera)!.name === camera) &&
        (label === ALL || event.label === label),
    ),
  );
  /** The next day to load, as long as there aren't enough. */
  const missing = $derived(
    found.length < limit ? days.find((day) => !loaded.has(day)) : undefined,
  );
  /** The ones to show, for each day where the user is. */
  const groups = $derived.by(() => {
    const groups: { day: string; events: CameraEvent[] }[] = [];
    for (const event of found.slice(0, limit)) {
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
    const stop = new AbortController();
    let timer: ReturnType<typeof setTimeout>;
    async function load() {
      try {
        const events = await loadEvents(day, stop.signal);
        loaded = new Map(loaded).set(day, events);
      } catch {
        if (stop.signal.aborted) return;
        status = "failed";
        timer = setTimeout(load, 5000);
      }
    }
    status = "loading";
    load();
    return () => {
      stop.abort();
      clearTimeout(timer);
    };
  });

  // New ones show up on their own. They belong to the day they started on.
  $effect(() => {
    const stop = new AbortController();
    const timer = setInterval(async () => {
      now = Date.now();
      try {
        const newest = await Promise.all(
          daysBetween(now - DAY, now).map(
            async (day) => [day, await loadEvents(day, stop.signal)] as const,
          ),
        );
        loaded = new Map([...loaded, ...newest]);
      } catch {
        // The next time.
      }
    }, 10_000);
    return () => {
      stop.abort();
      clearInterval(timer);
    };
  });

  const capitalize = (text: string) => text.charAt(0).toUpperCase() + text.slice(1);
</script>

<svelte:head><title>Events · Beacon</title></svelte:head>

<Layout>
  {#snippet tools()}
    {#if labels.length > 1}
      <Choice label="What" options={[ALL, ...labels]} bind:value={label} />
    {/if}
    {#if cameras.length > 1}
      <Choice label="Camera" options={[ALL, ...cameras.map((c) => c.name)]} bind:value={camera} />
    {/if}
  {/snippet}

  {#each groups as group (group.day)}
    <section>
      <h2>{formatDay(group.events[0]!.start)}</h2>
      <ul>
        {#each group.events as event (event.camera + event.id)}
          <li><EventCard {event} camera={byId.get(event.camera)!} {now} name={capitalize(event.label)} /></li>
        {/each}
      </ul>
    </section>
  {/each}

  {#if status === "failed"}
    <p>The events can't be loaded. Trying again…</p>
  {:else if status === "loading"}
    <p>Looking for events…</p>
  {:else if found.length === 0}
    <p>
      {#if newestFirst.length > 0}
        There are no events like that.
      {:else}
        Nobody was there yet. When the detector sees someone, the visit shows up here.
      {/if}
    </p>
  {:else if found.length > limit}
    <button type="button" class="button" onclick={() => (limit += PAGE)}>Show older ones</button>
  {/if}
</Layout>

<style>
  section {
    margin-bottom: 1.5rem;
  }

  h2 {
    margin-bottom: 0.5rem;
    font-size: 0.875rem;
    font-weight: 640;
  }

  ul {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(11.5rem, 45%), 1fr));
    gap: 0.5rem;
  }

  p {
    max-width: 34rem;
    color: var(--muted);
  }
</style>
