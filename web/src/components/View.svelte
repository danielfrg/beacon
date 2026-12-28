<script lang="ts">
  // What a camera sees: its newest picture, about once a second. Without a new one, the last one stays.
  import { every } from "../lib/every";
  import type { Camera } from "../lib/types";
  import Gone from "./Gone.svelte";

  /** `quiet` doesn't say that there is no picture, and `brief` says only that, without the last one. */
  let { camera, quiet = false, brief = false }: { camera: Camera; quiet?: boolean; brief?: boolean } = $props();

  let picture = $state<string>();
  /** When the last picture is from, once there are no new ones. */
  let gone = $state<{ since?: number }>();

  $effect(() => {
    const path = `/api/cameras/${encodeURIComponent(camera.id)}`;
    let newest: number | undefined;

    function show(next: string) {
      if (picture) URL.revokeObjectURL(picture);
      picture = next;
    }

    const stop = every(1000, async (signal) => {
      if (document.hidden) return;
      const next = await load(`${path}/picture`, signal);
      if (next) {
        show(next.url);
        newest = Date.now();
        gone = undefined;
      } else if (!signal.aborted && !gone) {
        const last = newest ? undefined : await load(`${path}/last-picture`, signal);
        if (signal.aborted) return;
        if (last) show(last.url);
        gone = { since: newest ?? last?.time };
      }
    });
    return () => {
      stop();
      if (picture) URL.revokeObjectURL(picture);
      picture = undefined;
      gone = undefined;
    };
  });

  /** The picture at `url`, ready to be drawn so that swapping it in doesn't flicker. */
  async function load(url: string, signal: AbortSignal) {
    let address: string | undefined;
    try {
      const response = await fetch(url, { signal });
      if (!response.ok) return;
      const time = Number(response.headers.get("Beacon-Time")) || undefined;
      const image = new Image();
      image.src = address = URL.createObjectURL(await response.blob());
      await image.decode();
      if (!signal.aborted) return { url: address, time };
    } catch {
      // Beacon can't be reached. The next one tries again.
    }
    if (address) URL.revokeObjectURL(address);
  }
</script>

<div class="view">
  {#if picture && !(gone && brief)}<img class={{ gone }} src={picture} alt="" />{/if}
  {#if gone && !quiet}<Gone since={gone.since} {brief} />{/if}
</div>

<style>
  .view {
    position: relative;
    overflow: hidden;
    aspect-ratio: 16 / 9;
    background: var(--screen);
  }

  img {
    display: block;
    width: 100%;
    height: 100%;
    object-fit: contain;
  }
</style>
