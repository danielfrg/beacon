<script lang="ts">
  // The last day of all cameras, below each other. A click or dragging goes to that moment for all of them.
  import { join, spansOf, type Span } from "../lib/recordings";
  import { ticksBetween } from "../lib/ticks";
  import { formatDay, formatTime } from "../lib/time";
  import type { Camera, CameraEvent, Clip, Motion } from "../lib/types";

  let {
    cameras,
    at,
    now,
    span,
    clips,
    motion,
    events,
    onscrub,
    onlive,
  }: {
    cameras: Camera[];
    /** Without it, it is live. */
    at?: number;
    now: number;
    /** How much time there is to see. */
    span: number;
    /** Of each camera, by its id. */
    clips: Record<string, Clip[]>;
    motion: Record<string, Motion[]>;
    events: CameraEvent[];
    onscrub: (at: number) => void;
    onlive: () => void;
  } = $props();

  const MINUTE = 60 * 1000;

  let width = $state(0);
  // A minute isn't a pixel wide, so there is no need to draw it again every second.
  const to = $derived(Math.ceil(now / (MINUTE / 2)) * (MINUTE / 2));
  const from = $derived(to - span);
  const scale = $derived(span / Math.max(1, width));
  /** Where the pointer is. */
  let hover = $state<number>();
  const x = (time: number) => Math.max(0, Math.min(width, (time - from) / scale));

  /** The parts of a lane, those too narrow to see a little wider. */
  function pathOf(parts: Span[], least: number): string {
    let path = "";
    for (const { start, end } of join(parts, scale)) {
      if (end < from) continue;
      path += `M${x(start).toFixed(1)} 0h${Math.max(least, x(end) - x(start)).toFixed(1)}v10H${x(start).toFixed(1)}z`;
    }
    return path;
  }

  const lanes = $derived(
    cameras.map((camera) => ({
      camera,
      recorded: pathOf(spansOf(clips[camera.id] ?? []), 1),
      motion: pathOf(motion[camera.id] ?? [], 1.5),
      seen: pathOf(events.filter((event) => event.camera === camera.id), 5),
    })),
  );
  const place = $derived(at === undefined ? width : x(at));
  /** The middle of a text there, so that all of it is in view. */
  const inside = (left: number) => Math.max(40, Math.min(width - 40, left));
  /** Whether two texts at these places would be on top of each other. */
  const isClose = (a: number, b: number | undefined) => b !== undefined && Math.abs(inside(a) - inside(b)) < 76;
  /** Those whose text fits, also next to the time that is shown and the one below the pointer. */
  const ticks = $derived(
    ticksBetween(from, to, 64 * scale).filter(({ label, time }) => {
      const left = x(time);
      return label && left > 30 && left < width - 30 && !isClose(left, hover) && !(at !== undefined && isClose(left, place));
    }),
  );

  let box: HTMLElement;
  let isDragged = false;

  function go(event: PointerEvent) {
    const time = from + (event.clientX - box.getBoundingClientRect().left) * scale;
    // The last minutes aren't recorded yet.
    if (time > now - Math.max(2 * MINUTE, 3 * scale)) onlive();
    else onscrub(Math.max(from, time));
  }

  function key(event: KeyboardEvent) {
    const by = { PageUp: 10 * MINUTE, PageDown: -10 * MINUTE }[event.key];
    if (!by) return;
    event.preventDefault();
    const time = (at ?? now) + by;
    if (time > now - 2 * MINUTE) onlive();
    else onscrub(Math.max(from, time));
  }
</script>

<section aria-label="Last 24 hours">
  <div class="names">
    {#each cameras as camera (camera.id)}<div>{camera.name}</div>{/each}
  </div>
  <div
    bind:this={box}
    bind:clientWidth={width}
    class="lanes"
    role="slider"
    tabindex="0"
    aria-label="Time for all cameras"
    aria-valuemin={from}
    aria-valuemax={now}
    aria-valuenow={at ?? now}
    aria-valuetext={at === undefined ? "Live" : `${formatDay(at)}, ${formatTime(at)}`}
    onpointerdown={(event) => {
      if (event.button !== 0) return;
      box.setPointerCapture(event.pointerId);
      isDragged = true;
      go(event);
    }}
    onpointermove={(event) => {
      if (isDragged) go(event);
      hover = event.pointerType === "touch" ? undefined : event.clientX - box.getBoundingClientRect().left;
    }}
    onpointerup={() => (isDragged = false)}
    onpointercancel={() => (isDragged = false)}
    onpointerleave={() => (hover = undefined)}
    onkeydown={key}
  >
    <div class="ticks">
      {#each ticks as tick (tick.time)}
        <span class={{ day: tick.isDay }} style:left={`${x(tick.time)}px`}>{tick.label}</span>
      {/each}
    </div>
    {#each lanes as lane (lane.camera.id)}
      <svg viewBox={`0 0 ${Math.max(1, width)} 10`} preserveAspectRatio="none" aria-hidden="true">
        <path class="recorded" d={lane.recorded} />
        <path class="motion" d={lane.motion} />
        <path class="seen" d={lane.seen} />
      </svg>
    {/each}
    {#if hover !== undefined}
      <div class="line hover" style:left={`${hover}px`}>
        <span style:left={`${inside(hover) - hover}px`}>{formatTime(from + hover * scale)}</span>
      </div>
    {/if}
    <div class="line" style:left={`${place}px`}>
      {#if at !== undefined && !isClose(place, hover)}
        <span style:left={`${inside(place) - place}px`}>{formatTime(at)}</span>
      {/if}
    </div>
  </div>
  <button type="button" class={["button", { primary: at === undefined }]} aria-pressed={at === undefined} onclick={onlive}>
    Live
  </button>
</section>

<style>
  /* Where there is room, the lanes are taller. */
  section {
    flex: 1;
    display: flex;
    gap: 0.75rem;
    padding: 0.5rem var(--edge) 0.75rem;
    border-top: 1px solid var(--line);
    background: var(--panel);
    font-size: 0.75rem;
  }

  .names {
    display: flex;
    flex-direction: column;
    flex: none;
    max-width: 7rem;
    padding-top: 22px;
    color: var(--muted);
  }

  .names div {
    flex: 1;
    align-content: center;
    min-height: 16px;
    max-height: 4rem;
    line-height: 16px;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .lanes {
    position: relative;
    display: flex;
    flex-direction: column;
    flex: 1;
    min-width: 0;
    cursor: pointer;
    touch-action: none;
    user-select: none;
    -webkit-user-select: none;
    font-variant-numeric: tabular-nums;
  }

  .lanes:focus-visible {
    outline: none;
  }

  .lanes:focus-visible .line:not(.hover) span {
    outline: 2px solid var(--text);
  }

  .ticks {
    flex: none;
    position: relative;
    overflow: hidden;
    height: 22px;
    color: var(--muted);
  }

  .ticks span {
    position: absolute;
    translate: -50% 0;
    white-space: nowrap;
  }

  .ticks .day {
    color: var(--text);
    font-weight: 640;
  }

  svg {
    display: block;
    flex: 1;
    width: 100%;
    min-height: 10px;
    max-height: calc(4rem - 6px);
    margin: 3px 0;
    border-radius: 3px;
    background: var(--recorded-track);
  }

  .recorded {
    fill: var(--recorded);
  }

  .motion {
    fill: var(--motion);
  }

  .seen {
    fill: var(--seen);
  }

  .line {
    position: absolute;
    top: 18px;
    bottom: 0;
    width: 2px;
    margin-left: -1px;
    background: var(--accent);
    pointer-events: none;
  }

  .line span {
    position: absolute;
    bottom: 100%;
    translate: -50% 0;
    padding: 1px 7px;
    border-radius: var(--radius);
    background: var(--accent);
    color: var(--on-accent);
    font-weight: 640;
    white-space: nowrap;
  }

  /* In line with the lanes. */
  .button {
    align-self: flex-start;
    margin-top: 22px;
  }

  .hover {
    background: var(--muted);
  }

  .hover span {
    background: var(--raised);
    color: var(--text);
  }
</style>
