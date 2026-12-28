<script lang="ts">
  // A still of a camera where its recordings aren't known yet: asks only for those around `at`.
  import { loadClips } from "../lib/recordings";
  import type { Clip } from "../lib/types";
  import Still from "./Still.svelte";

  let { camera, at }: { camera: string; at: number } = $props();

  const HOUR = 60 * 60 * 1000;
  /** Moving along doesn't ask again for every moment. */
  const part = $derived(Math.floor(at / HOUR) * HOUR);
  let clips = $state.raw<Clip[]>();

  $effect(() => {
    const stop = new AbortController();
    loadClips(camera, stop.signal, part - HOUR, part + HOUR)
      .then((found) => (clips = found))
      .catch(() => {});
    return () => stop.abort();
  });
</script>

{#if clips}<Still {camera} {clips} {at} brief />{:else}<div></div>{/if}

<style>
  div {
    aspect-ratio: 16 / 9;
    background: var(--screen);
  }
</style>
