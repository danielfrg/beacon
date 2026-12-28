<script lang="ts">
  // Plays the clips of a camera as if they were one long video. While one of the two videos is
  // shown, the other gets the next clip ready.
  import { clipNear } from "../lib/recordings";
  import { sound } from "../lib/sound.svelte";
  import type { Clip } from "../lib/types";

  let {
    camera,
    clips,
    at = $bindable(),
    playing = $bindable(),
    speed,
  }: { camera: string; clips: Clip[]; at: number; playing: boolean; speed: number } = $props();

  let videos: HTMLVideoElement[] = $state([]);
  let shown = $state(0);
  let problem = $state<string>();
  /** The clip in each video. */
  const loaded: (Clip | undefined)[] = [undefined, undefined];

  let wanted: number | undefined;
  let seeking = false;
  let gone = false;

  /** Goes to a moment. While it is on its way there, only the latest call counts. */
  export async function seek(to: number) {
    wanted = to;
    at = to;
    if (seeking) return;
    seeking = true;
    while (wanted !== undefined && !gone) {
      const time: number = wanted;
      wanted = undefined;
      await show(time);
    }
    seeking = false;
    if (playing && !gone) play();
  }

  async function show(time: number) {
    const clip = clipNear(clips, time);
    if (!clip) {
      // Clips show up when their minute is over.
      const newest = clips.at(-1)?.end ?? 0;
      const isRecording = time > newest && Date.now() - newest < 150_000;
      problem = isRecording ? "Still being recorded" : "Nothing was recorded here";
      videos[shown]?.pause();
      return;
    }
    const index = loaded[shown]?.file === clip.file ? shown : 1 - shown;
    const video = load(index, clip);
    try {
      if (video.readyState < HTMLMediaElement.HAVE_METADATA) await event(video, "loadedmetadata");
      const seconds = Math.min((time - clip.start) / 1000, Math.max(0, video.duration - 0.1));
      if (Math.abs(video.currentTime - seconds) > 0.01) {
        const done = event(video, "seeked");
        video.currentTime = seconds;
        await done;
      }
      if (video.readyState < HTMLMediaElement.HAVE_CURRENT_DATA) await event(video, "loadeddata");
      if (index !== shown) videos[shown]?.pause();
      shown = index;
      problem = undefined;
    } catch {
      loaded[index] = undefined;
      problem = "This recording can't be played";
    }
  }

  function load(index: number, clip: Clip): HTMLVideoElement {
    const video = videos[index]!;
    if (loaded[index]?.file !== clip.file) {
      loaded[index] = clip;
      video.src = `/api/cameras/${encodeURIComponent(camera)}/recordings/${clip.file}`;
    }
    return video;
  }

  /** The clip after the one that is shown. */
  function next(): Clip | undefined {
    const current = loaded[shown];
    return current && clips.find((clip) => clip.start > current.start);
  }

  function play() {
    const video = videos[shown];
    if (!video || !loaded[shown] || problem) return;
    video.playbackRate = speed;
    video.play().catch(() => {
      // Interrupted by a seek, or the browser wants a click first.
      if (video.paused && !seeking) playing = false;
    });
    const following = next();
    if (following) load(1 - shown, following);
  }

  function ended() {
    const following = next();
    if (following) seek(following.start);
    else playing = false;
  }

  $effect(() => {
    if (playing) play();
    else videos[shown]?.pause();
  });

  $effect(() => {
    for (const video of videos) video.playbackRate = speed;
  });

  // The time moves along with the video.
  $effect(() => {
    if (!playing) return;
    let frame = requestAnimationFrame(function tick() {
      const clip = loaded[shown];
      const video = videos[shown];
      if (!seeking && clip && video && !video.paused) at = clip.start + video.currentTime * 1000;
      frame = requestAnimationFrame(tick);
    });
    return () => cancelAnimationFrame(frame);
  });

  $effect(() => () => {
    gone = true;
    // Stops the downloads.
    for (const video of videos) {
      video?.removeAttribute("src");
      video?.load();
    }
  });

  /** Waits for `name`. Fails on an error, or when it takes too long. */
  function event(video: HTMLVideoElement, name: string): Promise<void> {
    return new Promise((resolve, reject) => {
      const finish = (how: () => void) => () => {
        clearTimeout(timer);
        video.removeEventListener(name, good);
        video.removeEventListener("error", bad);
        how();
      };
      const good = finish(resolve);
      const bad = finish(() => reject(new Error(name)));
      const timer = setTimeout(bad, 10_000);
      video.addEventListener(name, good);
      video.addEventListener("error", bad);
    });
  }
</script>

<div class="player">
  {#each [0, 1] as index (index)}
    <video
      bind:this={videos[index]}
      class={{ shown: shown === index && !problem }}
      muted={!sound.on || shown !== index}
      playsinline
      preload="auto"
      onended={() => index === shown && ended()}
    ></video>
  {/each}
  {#if problem}<p>{problem}</p>{/if}
</div>

<style>
  .player {
    position: relative;
    display: grid;
    place-items: center;
    width: 100%;
    height: 100%;
    background: var(--screen);
  }

  video {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    visibility: hidden;
  }

  video.shown {
    visibility: visible;
  }

  p {
    padding: 1rem;
    font-size: clamp(1.25rem, 3vw, 2.25rem);
    font-weight: 640;
    line-height: 1.2;
    text-align: center;
    text-wrap: balance;
  }
</style>
