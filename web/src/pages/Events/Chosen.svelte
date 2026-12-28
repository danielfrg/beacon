<script lang="ts">
  // One event: its video with where it was, and what the other cameras saw at the same time.
  import { Link } from "@inertiajs/svelte";
  import { untrack } from "svelte";
  import Button from "../../components/Button.svelte";
  import Icon from "../../components/Icon.svelte";
  import Moment from "../../components/Moment.svelte";
  import Player from "../../components/Player.svelte";
  import SoundButton from "../../components/SoundButton.svelte";
  import { AROUND, isOver, isReady, nameOf, pageOf, pictureOf, timelineOf } from "../../lib/events";
  import { every } from "../../lib/every";
  import { box } from "../../lib/box.svelte";
  import { download, loadClips } from "../../lib/recordings";
  import { formatDayNear, formatLength, formatTime } from "../../lib/time";
  import type { Camera, CameraEvent, Clip } from "../../lib/types";

  let {
    event,
    camera,
    others,
    now,
    hasOlder,
    hasNewer,
    onolder,
    onnewer,
    onclose,
  }: {
    event: CameraEvent;
    camera: Camera;
    others: Camera[];
    now: number;
    hasOlder: boolean;
    hasNewer: boolean;
    onolder: () => void;
    onnewer: () => void;
    /** Back to the list, on a phone. */
    onclose: () => void;
  } = $props();

  // svelte-ignore state_referenced_locally
  let at = $state(event.start - AROUND);
  let playing = $state(true);
  let hasVideo = $state(false);
  let clips = $state.raw<Clip[]>([]);
  let player: Player | undefined = $state();

  const from = $derived(event.start - AROUND);
  const to = $derived(event.end + AROUND);
  /** Where in the video a moment is, in percent. */
  const x = (time: number) => (100 * Math.min(to - from, Math.max(0, time - from))) / (to - from);

  // The minute it ends in comes last.
  let isComplete = false;
  $effect(() => {
    const { has_video } = event;
    if (!has_video || isComplete) return;
    return every(10_000, async (signal) => {
      if (isComplete) return;
      const found = await loadClips(camera.id, signal, from, to);
      if (found.length !== clips.length) clips = found;
      isComplete = Date.now() - event.end > 125_000;
    });
  });

  let hasStarted = false;
  $effect(() => {
    if (!player || clips.length === 0 || hasStarted) return;
    hasStarted = true;
    untrack(() => player!.seek(Math.max(from, clips[0]!.start)));
  });

  // It ends where the event does.
  $effect(() => {
    if (playing && at >= to) playing = false;
  });

  export function toggle() {
    if (!playing && at >= to - 200) player?.seek(from);
    playing = !playing;
  }

  export function skip(by: number) {
    player?.seek(Math.max(from, Math.min(to, at + by)));
  }

  let bar: HTMLElement;

  function seek(pointer: PointerEvent) {
    const { left, width } = bar.getBoundingClientRect();
    player?.seek(from + Math.max(0, Math.min(1, (pointer.clientX - left) / width)) * (to - from));
  }

  function key(event: KeyboardEvent) {
    const by = { PageUp: 5000, PageDown: -5000 }[event.key];
    if (!by) return;
    event.preventDefault();
    skip(by);
  }
</script>

<section class="chosen" aria-label="Chosen event">
  <header>
    <button type="button" class="close" aria-label="Back to the list" onclick={onclose}><Icon name="back" /></button>
    <div class="title">
      <h1>{nameOf(event)} at {camera.name}</h1>
      <span>
        {formatDayNear(event.start, now)}
        {formatTime(event.start)}{isOver(event, now) ? `, ${formatLength(event.end - event.start)}` : ""}
      </span>
    </div>
    <nav>
      <button type="button" class="button" aria-pressed={box.on} onclick={() => (box.on = !box.on)}>
        {box.on ? "Hide box" : "Show box"}
      </button>
      {#if isReady(event, now)}
        <a class="button" {...download(camera, from, to)}>Download</a>
      {/if}
      {#if event.has_video}<Link class="button primary" href={timelineOf(event)}>Open in timeline</Link>{/if}
    </nav>
  </header>

  <div class="body">
    <div class="watch">
      <div class="video">
        {#if clips.length > 0}
          <Player bind:this={player} bind:isReady={hasVideo} camera={camera.id} {clips} bind:at bind:playing />
        {/if}
        {#if !hasVideo}<img src={pictureOf(event)} alt={`${nameOf(event)} at ${camera.name}`} />{/if}
        {#if box.on && hasVideo}
          <div
            class="box"
            style:left={`${event.area.left}%`}
            style:top={`${event.area.top}%`}
            style:width={`${event.area.right - event.area.left}%`}
            style:height={`${event.area.bottom - event.area.top}%`}
          >
            <span class={{ inside: event.area.top < 8 }}>{nameOf(event)} {event.score}%</span>
          </div>
        {/if}
      </div>
      <div class="controls">
        <Button icon={playing ? "pause" : "play"} label={playing ? "Pause" : "Play"} disabled={!hasVideo} onclick={toggle} />
        <div
          bind:this={bar}
          class="bar"
          role="slider"
          tabindex="0"
          aria-label="Time in the video"
          aria-valuemin={0}
          aria-valuemax={100}
          aria-valuenow={Math.round(x(at))}
          aria-valuetext={formatTime(at)}
          onpointerdown={(event) => {
            bar.setPointerCapture(event.pointerId);
            seek(event);
          }}
          onpointermove={(event) => event.buttons > 0 && seek(event)}
          onkeydown={key}
        >
          <i class="visit" style:left={`${x(event.start)}%`} style:right={`${100 - x(event.end)}%`}></i>
          <i class="line" style:left={`${x(at)}%`}></i>
        </div>
        <SoundButton />
        <button type="button" class="button step" disabled={!hasOlder} onclick={onolder}>Older <kbd>J</kbd></button>
        <button type="button" class="button step" disabled={!hasNewer} onclick={onnewer}>Newer <kbd>K</kbd></button>
      </div>
    </div>

    {#if others.length > 0 && event.has_video}
      <aside>
        <h2>At the same time</h2>
        <div class="others">
          {#each others as other (other.id)}
            <Link href={pageOf(other, event.start)}>
              <div class="picture"><Moment camera={other.id} at={event.start} /></div>
              {other.name}
            </Link>
          {/each}
        </div>
      </aside>
    {/if}
  </div>
</section>

<style>
  .chosen {
    flex: 1;
    min-width: 0;
    overflow-y: auto;
    padding: 0.9rem 1.25rem 1.25rem;
  }

  header {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 0.5rem 1rem;
    margin-bottom: 0.75rem;
  }

  .title {
    display: flex;
    flex-wrap: wrap;
    align-items: baseline;
    gap: 0.1rem 0.75rem;
  }

  h1 {
    font-size: 1.25rem;
    font-weight: 640;
  }

  .title span {
    color: var(--muted);
    font-size: 0.875rem;
    font-variant-numeric: tabular-nums;
  }

  .close {
    display: none;
  }

  .button,
  header :global(.button) {
    min-height: 2rem;
    display: inline-flex;
    align-items: center;
  }

  .button:disabled {
    opacity: 0.4;
    cursor: default;
  }

  .body {
    display: flex;
    flex-wrap: wrap;
    gap: 1rem;
  }

  .watch {
    flex: 999 1 30rem;
    min-width: 0;
    /* The controls below it stay in view. */
    max-width: calc((100dvh - 12rem) * 16 / 9);
  }

  .video {
    position: relative;
    overflow: hidden;
    aspect-ratio: 16 / 9;
    border-radius: var(--radius);
    background: var(--screen);
  }

  .video img {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    object-fit: contain;
  }

  /* On the picture, so it is the same in light and dark. */
  .box {
    position: absolute;
    border: 2px solid #7db4ff;
    border-radius: 4px;
    pointer-events: none;
  }

  .box span {
    position: absolute;
    bottom: 100%;
    left: -2px;
    padding: 1px 7px;
    border-radius: 4px 4px 0 0;
    background: #7db4ff;
    color: #0b1a30;
    font-size: 0.75rem;
    font-weight: 640;
    white-space: nowrap;
  }

  .box .inside {
    top: 0;
    bottom: auto;
    left: 0;
    border-radius: 0 0 4px;
  }

  .controls {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    margin-top: 0.6rem;
  }

  .bar {
    position: relative;
    flex: 1;
    height: 8px;
    margin: 0 0.35rem;
    border-radius: 4px;
    background: var(--recorded);
    touch-action: none;
    cursor: pointer;
  }

  /* More to grab. */
  .bar::before {
    content: "";
    position: absolute;
    inset: -12px 0;
  }

  .bar i {
    position: absolute;
    top: 0;
    bottom: 0;
    border-radius: 4px;
    pointer-events: none;
  }

  .bar .visit {
    background: var(--seen);
  }

  .bar .line {
    top: -6px;
    bottom: -6px;
    width: 3px;
    margin-left: -1.5px;
    background: var(--accent-line);
  }

  kbd {
    margin-left: 0.35rem;
    color: var(--muted);
    font: inherit;
    font-weight: 400;
  }

  aside {
    flex: 1 1 10.75rem;
    min-width: 0;
  }

  h2 {
    margin-bottom: 0.5rem;
    font-size: 0.8125rem;
    font-weight: 640;
  }

  .others {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(9.5rem, 100%), 1fr));
    gap: 0.5rem;
  }

  .others :global(a) {
    max-width: 20rem;
    color: var(--muted);
    font-size: 0.75rem;
  }

  .others :global(a:hover) {
    color: var(--text);
  }

  .picture {
    overflow: hidden;
    margin-bottom: 0.2rem;
    border-radius: 4px;
  }

  @media (max-width: 52rem) {
    .chosen {
      padding: 0.5rem;
    }

    header {
      justify-content: flex-start;
    }

    .title {
      flex: 1;
    }

    h1 {
      font-size: 1rem;
    }

    header nav {
      width: 100%;
    }

    .close {
      display: grid;
      place-items: center;
      width: 2.5rem;
      height: 2.5rem;
      padding: 0;
      border: 0;
      background: none;
      color: inherit;
    }

    .watch {
      max-width: none;
    }

    .button {
      min-height: 2.75rem;
    }

    kbd {
      display: none;
    }

    .controls {
      flex-wrap: wrap;
    }

    .bar {
      flex: 1 1 100%;
      order: -1;
      margin: 0.6rem 0;
    }

    .step {
      flex: 1;
      justify-content: center;
    }
  }
</style>
