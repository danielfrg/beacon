<script lang="ts">
  // Time from top (newest) to bottom. The line stays where it is and time moves below it, by
  // dragging, scrolling or with the arrow keys. A click goes to that moment, and one on a name to when that
  // visit started.
  import { join, MAX_DOWNLOAD, type Span } from "../lib/recordings";
  import { formatDay, formatShortTime, formatTime } from "../lib/time";
  import type { Activity, CameraEvent } from "../lib/types";

  let {
    at,
    now,
    spans,
    motion,
    activity,
    events,
    visit,
    selection = $bindable(),
    scale,
    onscrub,
    onscrubend,
    onvisit,
    onzoom,
  }: {
    at: number;
    now: number;
    spans: Span[];
    /** When something moved. */
    motion: Span[];
    /** How much moved, oldest first. */
    activity: Activity[];
    /** Visits of people and animals, oldest first. */
    events: CameraEvent[];
    /** The one that was chosen, to highlight it. */
    visit?: Span;
    /** What is chosen to be downloaded. Its ends can be dragged. */
    selection?: Span;
    /** Milliseconds in a pixel. */
    scale: number;
    /** While moving, with where it is now. */
    onscrub: (at: number) => void;
    onscrubend: (at: number) => void;
    onvisit: (visit: Span) => void;
    /** Pinching, with how many times more should fit. */
    onzoom: (factor: number) => void;
  } = $props();

  const SECOND = 1000;
  const MINUTE = 60 * SECOND;
  const HOUR = 60 * MINUTE;
  /** How far the labels can be apart, and in how many parts the ruler divides that. */
  const steps = [
    [10 * SECOND, 10],
    [30 * SECOND, 6],
    [MINUTE, 6],
    [5 * MINUTE, 10],
    [10 * MINUTE, 10],
    [30 * MINUTE, 6],
    [HOUR, 6],
    [3 * HOUR, 6],
    [6 * HOUR, 6],
  ] as const;
  const LABEL_SPACE = 44;

  let height = $state(0);
  const line = $derived(Math.round(height * 0.3));
  const y = (time: number) => line + (at - time) / scale;
  const top = $derived(at + line * scale);
  const bottom = $derived(at - (height - line) * scale);
  const oldest = $derived(spans[0]?.start ?? now);
  const newest = $derived(spans.at(-1)?.end ?? now);

  /** The ones in view, and where to draw them. */
  const place = (spans: Span[]) =>
    spans
      .filter((span) => span.end > bottom && span.start < top)
      .map((span) => {
        const from = Math.max(-10, y(span.end));
        const to = Math.min(height + 10, y(span.start));
        return { start: span.start, from, height: Math.max(3, to - from) };
      });

  // Zoomed out, a day can have thousands of moments with motion: those that touch are drawn as one.
  const joinedMotion = $derived(join(motion, 3 * scale));

  /** How wide the bars can be. */
  const BAR = 56;
  /** The amount with the widest bar: a tenth of the picture. */
  const FULL = 1000;

  /** A bar for each ten seconds, or for more of them when zoomed out: then the largest counts. */
  const bars = $derived.by(() => {
    const step = Math.max(1, Math.ceil((3 * scale) / (10 * SECOND))) * 10 * SECOND;
    const largest = new Map<number, number>();
    for (const { time, amount } of activity) {
      if (time < bottom - step || time > top) continue;
      const start = Math.floor(time / step) * step;
      largest.set(start, Math.max(amount, largest.get(start) ?? 0));
    }
    let path = "";
    for (const [start, amount] of largest) {
      // By the root, or a person far away would be too narrow to see next to a car.
      const width = Math.max(2, BAR * Math.min(1, Math.sqrt(amount / FULL)));
      const length = step / scale;
      const gap = Math.min(1, length / 4);
      path += `M0 ${y(start + step) + gap / 2}h${width}v${length - gap}h${-width}z`;
    }
    return path;
  });

  /** How tall the name of what was seen is, and how far from the ends, where the timeline fades. */
  const [NAME, FADE] = [20, 64];

  /** When someone was there. Visits that touch are the same line. */
  const seen = $derived(join(events, 3 * scale));

  /** The names next to it: one for all that is too close together to have its own. */
  const names = $derived(
    join(seen, (NAME + 4) * scale)
      .filter((group) => group.end > bottom && group.start < top)
      .map(({ start, end }) => {
        const inside = events.filter((event) => event.start >= start && event.start <= end);
        const labels = new Set(inside.map((event) => event.label));
        // The first one, together with who else was there meanwhile.
        const visit = join(inside, 0)[0]!;
        // At the newest end, or as close to it as there is to see, below the word "Live".
        const from = Math.max(y(end), y(now) + 14, Math.min(FADE, y(start) - NAME));
        return { start, end, from, visit, text: [...labels].join(", ") };
      }),
  );

  const ticks = $derived.by(() => {
    const [step, parts] = steps.find(([step]) => step / scale >= LABEL_SPACE) ?? steps.at(-1)!;
    const part = step / parts;
    // Hours start where they do for the user, also where time zones are half an hour apart.
    const offset = new Date(at).getTimezoneOffset() * MINUTE;
    const ticks: { time: number; label?: string; isDay: boolean }[] = [];
    for (let time = Math.ceil((bottom - offset) / part) * part + offset; time < top; time += part) {
      const isLabeled = (time - offset) % step === 0;
      const isDay = (time - offset) % (24 * HOUR) === 0;
      const label = isDay ? formatDay(time) : isLabeled ? formatShortTime(time) : undefined;
      ticks.push({ time, label, isDay });
    }
    return ticks;
  });

  /** Whether a label at `time` would be behind the time on one of the lines. */
  const isCovered = (time: number) =>
    [line, hover].some((other) => other !== undefined && Math.abs(y(time) - other) < 18);

  const clamp = (time: number) => Math.min(now, Math.max(oldest, time));

  let drag: { y: number; at: number; moved: boolean; visit?: Span } | undefined;
  let hover = $state<number>();

  /** With `visit` when it is on a name. */
  function down(event: PointerEvent & { currentTarget: HTMLElement }, visit?: Span) {
    if (event.button !== 0) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    drag = { y: event.clientY, at, moved: false, visit };
  }

  function move(event: PointerEvent & { currentTarget: HTMLElement }) {
    const distance = drag ? event.clientY - drag.y : 0;
    if (drag && Math.abs(distance) > 3) drag.moved = true;
    if (drag?.moved) onscrub(clamp(drag.at + distance * scale));
    hover =
      drag?.moved || event.pointerType === "touch"
        ? undefined
        : event.clientY - event.currentTarget.getBoundingClientRect().top;
  }

  function up(event: PointerEvent & { currentTarget: HTMLElement }) {
    if (!drag) return;
    const clicked = event.clientY - event.currentTarget.getBoundingClientRect().top;
    if (drag.visit && !drag.moved && event.type === "pointerup") onvisit(drag.visit);
    else onscrubend(drag.moved ? at : clamp(at + (line - clicked) * scale));
    drag = undefined;
  }

  /** The visit whose name was pressed. */
  function visitAt(target: EventTarget | null): Span | undefined {
    const start = target instanceof HTMLElement && target.dataset.visit;
    return start ? names.find((name) => name.start === Number(start))?.visit : undefined;
  }

  type End = "start" | "end";
  const ends: End[] = ["end", "start"];

  /** Moves one end of the selection, as far as the other one lets it. */
  function moveEnd(end: End, time: number) {
    if (!selection) return;
    const { start } = selection;
    if (end === "start") {
      selection.start = Math.max(oldest, selection.end - MAX_DOWNLOAD, Math.min(time, selection.end - SECOND));
    } else {
      selection.end = Math.min(newest, start + MAX_DOWNLOAD, Math.max(time, start + SECOND));
    }
  }

  let pulled = $state<End>();

  function pull(event: PointerEvent & { currentTarget: HTMLElement }, end: End) {
    event.stopPropagation();
    if (pulled !== end) return;
    const { top } = event.currentTarget.parentElement!.getBoundingClientRect();
    moveEnd(end, at + (line - (event.clientY - top)) * scale);
  }

  function keyEnd(event: KeyboardEvent, end: End) {
    const by = { ArrowUp: SECOND, ArrowDown: -SECOND, PageUp: MINUTE, PageDown: -MINUTE }[event.key];
    if (!by || !selection) return;
    event.preventDefault();
    event.stopPropagation();
    moveEnd(end, selection[end] + by);
  }

  let wheelEnd: ReturnType<typeof setTimeout>;

  function wheel(event: WheelEvent) {
    event.preventDefault();
    // Browsers report pinching as scrolling with Ctrl.
    if (event.ctrlKey) return onzoom(Math.exp(event.deltaY * 0.01));
    const pixels = event.deltaMode === WheelEvent.DOM_DELTA_LINE ? event.deltaY * 16 : event.deltaY;
    onscrub(clamp(at - pixels * scale));
    clearTimeout(wheelEnd);
    wheelEnd = setTimeout(() => onscrubend(at), 200);
  }

  function key(event: KeyboardEvent) {
    const moves: Record<string, number> = {
      ArrowUp: 10 * SECOND,
      ArrowDown: -10 * SECOND,
      PageUp: 10 * MINUTE,
      PageDown: -10 * MINUTE,
    };
    const by = moves[event.key];
    if (!by) return;
    event.preventDefault();
    onscrubend(clamp(at + by));
  }

  $effect(() => () => clearTimeout(wheelEnd));
</script>

<div
  class="timeline"
  role="slider"
  tabindex="0"
  aria-label="Time"
  aria-orientation="vertical"
  aria-valuemin={oldest}
  aria-valuemax={now}
  aria-valuenow={at}
  aria-valuetext={`${formatDay(at)}, ${formatTime(at)}`}
  bind:clientHeight={height}
  onpointerdown={(event) => down(event, visitAt(event.target))}
  onpointermove={move}
  onpointerup={up}
  onpointercancel={up}
  onpointerleave={() => (hover = undefined)}
  onwheel={wheel}
  onkeydown={key}
>
  {#each ticks as tick (tick.time)}
    <div
      class={["tick", { labeled: tick.label, future: tick.time > now }]}
      style:translate={`0 ${y(tick.time)}px`}
    >
      {#if tick.label && !isCovered(tick.time)}
        <span class={{ day: tick.isDay }}>{tick.label}</span>
      {/if}
    </div>
  {/each}

  <div class="track" style:top={`${Math.max(-10, y(now))}px`}></div>
  {#each place(spans) as span (span.start)}
    <div class="span" style:translate={`0 ${span.from}px`} style:height={`${span.height}px`}></div>
  {/each}
  {#each place(joinedMotion) as span (span.start)}
    <div
      class="span motion"
      style:translate={`0 ${span.from}px`}
      style:height={`${span.height}px`}
    ></div>
  {/each}

  {#if visit}
    {#each place([visit]) as span (span.start)}
      <div
        class="visit"
        style:translate={`0 ${span.from}px`}
        style:height={`${span.height}px`}
      ></div>
    {/each}
  {/if}

  <svg class="bars" width={BAR} {height} aria-hidden="true"><path d={bars} /></svg>

  {#each place(seen) as span (span.start)}
    <div
      class="seen"
      style:translate={`0 ${span.from}px`}
      style:height={`${span.height}px`}
    ></div>
  {/each}
  {#each names as name (name.start)}
    <!-- The timeline takes the pointer, so that it can be dragged from here too. -->
    <button
      type="button"
      class={["name", { chosen: visit && visit.start >= name.start && visit.start <= name.end }]}
      data-visit={name.start}
      title="Go to when it started"
      style:translate={`0 ${name.from}px`}
      style:height={`${NAME}px`}
      onclick={(event) => event.detail === 0 && onvisit(name.visit)}
    >
      {name.text}
    </button>
  {/each}

  {#if selection}
    {#each place([selection]) as span (span.start)}
      <div
        class="selection"
        style:translate={`0 ${span.from}px`}
        style:height={`${span.height}px`}
      ></div>
    {/each}
    {#each ends as end (end)}
      <div
        class={["end", end, { pulled: pulled === end }]}
        role="slider"
        tabindex="0"
        aria-label={end === "start" ? "Start of the download" : "End of the download"}
        aria-orientation="vertical"
        aria-valuemin={oldest}
        aria-valuemax={newest}
        aria-valuenow={selection[end]}
        aria-valuetext={formatTime(selection[end])}
        style:translate={`0 ${y(selection[end])}px`}
        onpointerdown={(event) => {
          event.stopPropagation();
          event.currentTarget.setPointerCapture(event.pointerId);
          pulled = end;
          hover = undefined;
        }}
        onpointermove={(event) => pull(event, end)}
        onpointerup={(event) => {
          event.stopPropagation();
          pulled = undefined;
        }}
        onpointercancel={() => (pulled = undefined)}
        onkeydown={(event) => keyEnd(event, end)}
      >
        <span>{formatTime(selection[end])}</span>
      </div>
    {/each}
  {/if}

  {#if hover !== undefined}
    <div class="hover" style:translate={`0 ${hover}px`}>
      <span>{formatTime(at + (line - hover) * scale)}</span>
    </div>
  {/if}
  <div class="line" style:translate={`0 ${line}px`}><span>{formatTime(at)}</span></div>
  {#if y(now) > 0}
    <div class="live" style:translate={`0 ${y(now)}px`}><span>Live</span></div>
  {/if}
</div>

<style>
  .timeline {
    /* Where the ruler ends and the video starts. */
    --ruler: 5.5rem;
    position: relative;
    overflow: hidden;
    height: 100%;
    cursor: grab;
    touch-action: none;
    user-select: none;
    font-size: 0.75rem;
    font-variant-numeric: tabular-nums;
    mask-image: linear-gradient(transparent, #000 4rem calc(100% - 4rem), transparent);
  }

  .timeline:active {
    cursor: grabbing;
  }

  /* The keyboard moves the line, so that is what shows the focus. */
  .timeline:focus-visible {
    outline: none;
  }

  .timeline:focus-visible .line span {
    outline: 2px solid var(--text);
  }

  .timeline > * {
    position: absolute;
    top: 0;
    pointer-events: none;
  }

  .tick {
    left: calc(var(--ruler) - 0.35rem);
    width: 0.35rem;
    border-top: 1px solid color-mix(in oklab, var(--muted) 45%, transparent);
  }

  .tick.labeled {
    left: calc(var(--ruler) - 0.65rem);
    width: 0.65rem;
    border-color: var(--muted);
  }

  .tick.future {
    opacity: 0.4;
  }

  .tick span {
    position: absolute;
    right: calc(100% + 0.35rem);
    translate: 0 -50%;
    color: var(--muted);
    white-space: nowrap;
  }

  .tick .day {
    color: var(--text);
    font-weight: 640;
  }

  .track,
  .span {
    left: calc(var(--ruler) + 0.3rem);
    width: 0.5rem;
    border-radius: 0.25rem;
  }

  .track {
    bottom: 0;
    background: var(--recorded-track);
  }

  .span {
    background: var(--recorded);
  }

  .motion {
    background: var(--motion);
  }

  .bars {
    left: calc(var(--ruler) + 1rem);
    fill: var(--motion);
  }

  /* Past the widest bar. */
  .seen {
    left: calc(var(--ruler) + 1.25rem + 56px);
    width: 3px;
    border-radius: 2px;
    background: var(--seen);
  }

  .name {
    /* Readable also where the line is. */
    z-index: 1;
    left: calc(var(--ruler) + 1.25rem + 56px);
    max-width: calc(100% - var(--ruler) - 1.5rem - 56px);
    overflow: hidden;
    padding: 0 0.4rem;
    border: 0;
    border-radius: 0 var(--radius) var(--radius) 0;
    background: var(--seen);
    color: var(--on-seen);
    font: inherit;
    font-weight: 640;
    line-height: 20px;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .timeline > .name {
    pointer-events: auto;
    cursor: pointer;
  }

  .name:hover {
    background: color-mix(in oklab, var(--seen), var(--text) 20%);
  }

  .name.chosen {
    background: var(--accent);
    color: var(--on-accent);
  }

  .name:focus-visible {
    outline-offset: -2px;
    outline-color: var(--text);
  }

  /* From when it started until it ended, across the timeline. */
  .visit {
    left: 0;
    width: 100%;
    background: color-mix(in oklab, var(--accent) 22%, transparent);
  }

  .name::first-letter {
    text-transform: uppercase;
  }

  .selection {
    left: 0;
    width: 100%;
    background: color-mix(in oklab, var(--text) 12%, transparent);
  }

  .end {
    z-index: 2;
    left: 0;
    width: 100%;
    height: 0;
    border-top: 2px solid var(--text);
    outline: none;
  }

  /* What can be grabbed: outside of the selection, so that there is room when it is short. */
  .timeline > .end span {
    position: absolute;
    right: 0.35rem;
    padding: 0.35rem 0.5rem;
    background: var(--text);
    color: var(--bg);
    font-weight: 640;
    line-height: 1.2;
    white-space: nowrap;
    pointer-events: auto;
    cursor: ns-resize;
  }

  .end.end span {
    bottom: 1px;
    border-radius: var(--radius) var(--radius) 0 0;
  }

  .end.start span {
    top: -1px;
    bottom: auto;
    border-radius: 0 0 var(--radius) var(--radius);
  }

  .end:focus-visible span {
    outline: 2px solid var(--accent-line);
    outline-offset: 1px;
  }

  .line,
  .hover,
  .live {
    left: 0;
    width: 100%;
    border-top: 2px solid var(--accent);
  }

  .line span,
  .hover span,
  .live span {
    position: absolute;
    left: 0.35rem;
    translate: 0 calc(-50% - 1px);
    padding: 0.2rem 0.45rem;
    border-radius: var(--radius);
    background: var(--accent);
    color: var(--on-accent);
    font-weight: 640;
    line-height: 1.2;
    white-space: nowrap;
  }

  .hover,
  .live {
    border-top: 1px solid var(--muted);
  }

  .hover span,
  .live span {
    background: var(--raised);
    color: var(--text);
  }

  /* On the other side, so the time on the line doesn't cover it. */
  .live span {
    right: 0.35rem;
    left: auto;
    text-transform: uppercase;
    letter-spacing: 0.04em;
  }
</style>
