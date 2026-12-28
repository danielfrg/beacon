<script lang="ts">
  // What a camera saw at a moment, from its recordings. A video that is only looked at: the browser keeps
  // a part of one clip, and nothing is made on the server. Can also play on, following `at`.
  import { clipBefore, clipNear } from "../lib/recordings";
  import type { Clip } from "../lib/types";
  import Gone from "./Gone.svelte";

  let {
    camera,
    clips,
    at,
    playing = false,
    brief = false,
  }: {
    camera: string;
    clips: Clip[];
    at: number;
    playing?: boolean;
    /** Small: where there is no picture, it only says that. */
    brief?: boolean;
  } = $props();

  let video: HTMLVideoElement;
  let isShown = $state(false);

  const current = $derived(clipNear(clips, at));
  /** Where nothing was recorded, the end of what was. */
  const clip = $derived(current ?? (brief ? undefined : clipBefore(clips, at)));
  const file = $derived(clip?.file);
  const seconds = () => (current ? (at - current.start) / 1000 : Number.MAX_VALUE);

  $effect(() => {
    if (!file) return;
    isShown = false;
    video.src = `/api/cameras/${encodeURIComponent(camera)}/recordings/${file}`;
    return () => {
      video.removeAttribute("src");
      video.load();
    };
  });

  /** Goes to `at`, and once it is there, to where that is by then. */
  function follow() {
    if (video.readyState < HTMLMediaElement.HAVE_METADATA || video.seeking) return;
    const to = Math.max(0, Math.min(seconds(), video.duration - 0.1));
    // While it plays, being close is enough.
    if (Math.abs(video.currentTime - to) > (playing && !video.paused ? 1.5 : 0.05)) video.currentTime = to;
    if (playing && current) video.play().catch(() => {});
    else video.pause();
  }

  $effect(() => {
    at;
    playing;
    file;
    follow();
  });
</script>

<div class="still">
  <video
    bind:this={video}
    class={{ gone: !current, shown: isShown && clip }}
    muted
    playsinline
    preload="metadata"
    onloadedmetadata={follow}
    onloadeddata={() => (isShown ||= !video.seeking)}
    onseeked={() => {
      isShown = true;
      follow();
    }}
  ></video>
  {#if !current}<Gone since={clip?.end} {brief} />{/if}
</div>

<style>
  .still {
    position: relative;
    overflow: hidden;
    aspect-ratio: 16 / 9;
    background: var(--screen);
  }

  video {
    display: block;
    width: 100%;
    height: 100%;
    visibility: hidden;
  }

  .shown {
    visibility: visible;
  }
</style>
