<script lang="ts">
  // What a camera sees: its newest picture, about once a second.
  import type { Camera } from "../lib/types";

  let { camera }: { camera: Camera } = $props();

  let picture = $state<string>();
  let missing = $state(false);

  $effect(() => {
    const url = `/api/cameras/${encodeURIComponent(camera.id)}/picture`;
    const stop = new AbortController();
    let timer: ReturnType<typeof setTimeout>;

    function show(next?: string) {
      if (picture) URL.revokeObjectURL(picture);
      picture = next;
      missing = !next;
    }

    async function refresh() {
      if (!document.hidden) {
        const next = await load(url, stop.signal);
        if (stop.signal.aborted) {
          if (next) URL.revokeObjectURL(next);
          return;
        }
        show(next);
      }
      timer = setTimeout(refresh, 1000);
    }

    refresh();
    return () => {
      stop.abort();
      clearTimeout(timer);
      show();
      missing = false;
    };
  });

  /** The picture at `url`, ready to be drawn so that swapping it in doesn't flicker. */
  async function load(url: string, signal: AbortSignal): Promise<string | undefined> {
    try {
      const response = await fetch(url, { signal });
      if (!response.ok) return;
      const image = new Image();
      image.src = URL.createObjectURL(await response.blob());
      try {
        await image.decode();
        return image.src;
      } catch {
        URL.revokeObjectURL(image.src);
      }
    } catch {
      // Beacon can't be reached. The next refresh tries again.
    }
  }
</script>

<div class="view">
  {#if picture}
    <img src={picture} alt="" />
  {:else if missing}
    <p>No picture</p>
  {/if}
</div>

<style>
  .view {
    display: grid;
    place-items: center;
    aspect-ratio: 16 / 9;
    background: var(--screen);
  }

  img {
    width: 100%;
    height: 100%;
    min-height: 0;
    object-fit: contain;
  }

  p {
    font-size: 0.8125rem;
    color: var(--muted);
  }
</style>
