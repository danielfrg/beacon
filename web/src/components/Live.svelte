<script lang="ts">
  // A camera's live video. Its pictures show until the video starts, and whenever it can't.
  import { goToNewest, playLive } from "../lib/live";
  import { sound } from "../lib/sound.svelte";
  import type { Camera } from "../lib/types";
  import View from "./View.svelte";

  /** `isFrozen` keeps the frame that is shown, until it is false again. */
  let { camera, isFrozen = false }: { camera: Camera; isFrozen?: boolean } = $props();

  let video: HTMLVideoElement;
  let playing = $state(false);
  let hidden = $state(document.hidden);

  $effect(() => {
    // Nobody is looking: let the server and the camera rest.
    if (hidden) return;
    const url = `/api/cameras/${encodeURIComponent(camera.id)}/live`;
    const stop = new AbortController();
    keepPlaying(url, stop.signal);
    return () => stop.abort();
  });

  $effect(() => {
    if (isFrozen) video.pause();
    else if (playing) goToNewest(video);
  });

  async function keepPlaying(url: string, signal: AbortSignal) {
    while (!signal.aborted) {
      try {
        await playLive(video, url, signal, () => isFrozen);
      } catch (error) {
        if (!signal.aborted) console.info("live video stopped, trying again:", error);
      }
      if (signal.aborted) break;
      // Video that was playing can go on right away. A camera that is off needs some time.
      const wait = playing ? 0 : 3000;
      playing = false;
      await new Promise((resolve) => setTimeout(resolve, wait));
    }
  }
</script>

<svelte:document onvisibilitychange={() => (hidden = document.hidden)} />

<div class="live">
  {#if !playing}
    <View {camera} />
  {/if}
  <video
    bind:this={video}
    class={{ playing }}
    muted={!sound.on}
    autoplay
    playsinline
    onplaying={() => (playing = true)}
  ></video>
</div>

<style>
  .live {
    position: relative;
    aspect-ratio: 16 / 9;
    background: var(--screen);
  }

  video {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    visibility: hidden;
  }

  .playing {
    visibility: visible;
  }
</style>
