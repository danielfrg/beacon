<script lang="ts">
  // Time from left to right. A click goes to that moment, dragging moves along, and scrolling shows what is
  // before and after. Moving over it shows the picture from then.
  import { keyOf, nameOf, pictureOf } from "../lib/events";
  import { barsOf, join, MAX_DOWNLOAD, spansOf, type Span } from "../lib/recordings";
  import { ticksBetween } from "../lib/ticks";
  import { formatDay, formatTime } from "../lib/time";
  import type { Activity, CameraEvent, Clip } from "../lib/types";
  import { untrack } from "svelte";
  import Still from "./Still.svelte";

  let {
    camera,
    at,
    now,
    isLive,
    clips,
    activity,
    events,
    visit,
    selection = $bindable(),
    from = $bindable(),
    span,
    onscrub,
    onscrubend,
    onvisit,
    onzoom,
  }: {
    camera: string;
    at: number;
    now: number;
    isLive: boolean;
    clips: Clip[];
    /** How much moved, oldest first. */
    activity: Activity[];
    /** Visits, oldest first. */
    events: CameraEvent[];
    /** The one that was chosen, to highlight it. */
    visit?: CameraEvent;
    /** What is chosen to be downloaded. Its ends can be dragged. */
    selection?: Span;
    /** When it starts on the left, and how much fits. */
    from: number;
    span: number;
    /** While moving, with where it is now. */
    onscrub: (at: number) => void;
    onscrubend: (at: number) => void;
    onvisit: (visit: CameraEvent) => void;
    /** Pinching, with how many times more should fit. */
    onzoom: (factor: number) => void;
  } = $props();

  const SECOND = 1000;
  const MINUTE = 60 * SECOND;
  const LABEL_SPACE = 84;
  /** How high the bars can be, and how wide the name of a visit is at most. */
  const [BAR, NAME] = [34, 76];

  let width = $state(0);
  const scale = $derived(span / Math.max(1, width));
  const to = $derived(from + span);
  const x = (time: number) => (time - from) / scale;

  const spans = $derived(spansOf(clips));
  const oldest = $derived(spans[0]?.start ?? now);
  const newest = $derived(spans.at(-1)?.end ?? now);
  const clamp = (time: number) => Math.min(now, Math.max(oldest, time));
  /** There is nothing after now to look at. */
  const startAt = (time: number) => Math.min(now - span, Math.max(oldest - span / 2, time));

  /** What the window was the last time, and the moment that keeps its place when that changes. */
  let last = { at: 0, span: 0 };
  let anchor: number | undefined;

  $effect(() => {
    [at, span, now];
    untrack(() => {
      if (span !== last.span) {
        const isInView = last.at >= from && last.at <= from + last.span;
        const fixed = anchor ?? (isInView ? last.at : from + last.span / 2);
        const place = last.span ? (fixed - from) / last.span : 1;
        from = startAt((last.span ? fixed : at) - span * place);
      }
      const wasInView = last.at >= from && last.at <= from + span + 2 * SECOND;
      const isJump = Math.abs(at - last.at) > 5 * SECOND;
      if ((at < from || at > from + span) && (isJump || wasInView)) {
        // Playing on turns the page, and a jump ends up in the middle.
        from = startAt(at - span * (isJump ? 0.5 : 0.1));
      }
      anchor = undefined;
      last = { at, span };
    });
  });

  const place = (spans: Span[]) =>
    spans
      .filter((part) => part.end > from && part.start < to)
      .map((part) => {
        const left = Math.max(-4, x(part.start));
        return { start: part.start, left, width: Math.max(2, Math.min(width + 4, x(part.end)) - left) };
      });

  const ticks = $derived(ticksBetween(from, to, LABEL_SPACE * scale).filter((tick) => tick.label));
  /** Whether a label that starts there fits, also next to the time that is shown. */
  const isFree = (left: number) => {
    const shown = Math.max(40, Math.min(width - 40, x(at)));
    return left < width - 65 && (left + 65 < shown - 40 || left > shown + 40);
  };

  const bars = $derived.by(() => {
    let path = "";
    for (const { start, end, part } of barsOf(activity, from, to, scale)) {
      const height = Math.max(2, BAR * part);
      const length = (end - start) / scale;
      const gap = Math.min(1, length / 4);
      path += `M${x(start) + gap / 2} ${BAR}v${-height}h${length - gap}v${height}z`;
    }
    return path;
  });

  const seen = $derived(join(events, 3 * scale));

  /** The names above: one for all that is too close together to have its own. */
  const names = $derived(
    join(seen, NAME * scale)
      .filter((group) => group.end > from && group.start < to)
      .map(({ start, end }) => {
        const inside = events.filter((event) => event.start >= start && event.start <= end);
        const labels = new Set(inside.map(nameOf));
        const left = Math.min(width - 24, Math.max(0, x(start)));
        return { start, end, left, visit: inside[0]!, text: [...labels].join(", "), count: inside.length };
      }),
  );

  let box: HTMLElement;
  let hover = $state<number>();
  let drag: { x: number; moved: boolean; name?: CameraEvent } | undefined;

  const timeAt = (event: MouseEvent) => from + (event.clientX - box.getBoundingClientRect().left) * scale;

  function down(event: PointerEvent) {
    if (event.button !== 0) return;
    box.setPointerCapture(event.pointerId);
    const start = event.target instanceof HTMLElement && event.target.dataset.visit;
    const name = start ? names.find((name) => name.start === Number(start))?.visit : undefined;
    drag = { x: event.clientX, moved: false, name };
  }

  function move(event: PointerEvent) {
    if (drag && Math.abs(event.clientX - drag.x) > 3) drag.moved = true;
    if (drag?.moved) onscrub(clamp(timeAt(event)));
    hover = drag?.moved || event.pointerType === "touch" ? undefined : event.clientX - box.getBoundingClientRect().left;
  }

  function up(event: PointerEvent) {
    if (!drag) return;
    const { name, moved } = drag;
    drag = undefined;
    if (event.type === "pointercancel") return onscrubend(at);
    if (name && !moved) onvisit(name);
    else onscrubend(clamp(timeAt(event)));
  }

  function wheel(event: WheelEvent) {
    event.preventDefault();
    // Browsers report pinching as scrolling with Ctrl.
    if (event.ctrlKey) {
      anchor = timeAt(event);
      return onzoom(Math.exp(event.deltaY * 0.01));
    }
    const by = Math.abs(event.deltaX) > Math.abs(event.deltaY) ? event.deltaX : event.deltaY;
    from = startAt(from + (event.deltaMode === WheelEvent.DOM_DELTA_LINE ? by * 16 : by) * scale);
  }

  function key(event: KeyboardEvent) {
    // The arrows to the sides do the same on the whole page.
    const by = { PageUp: 10 * MINUTE, PageDown: -10 * MINUTE }[event.key];
    if (!by) return;
    event.preventDefault();
    onscrubend(clamp(at + by));
  }

  // Looking before jumping. The pointer stops for a moment first, so moving over it loads nothing.
  const hovered = $derived(hover === undefined ? undefined : from + hover * scale);
  const hoveredEvent = $derived(
    hovered === undefined
      ? undefined
      : events.findLast((event) => event.start - 4 * scale <= hovered && event.end + 4 * scale >= hovered),
  );
  let looked = $state<number>();
  $effect(() => {
    const time = hovered;
    if (time === undefined) return void (looked = undefined);
    const timer = setTimeout(() => (looked = time), 90);
    return () => clearTimeout(timer);
  });

  type End = "start" | "end";
  const ends: End[] = ["start", "end"];
  let pulled = $state<End>();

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

  function keyEnd(event: KeyboardEvent, end: End) {
    const by = { ArrowRight: SECOND, ArrowLeft: -SECOND, PageUp: MINUTE, PageDown: -MINUTE }[event.key];
    if (!by || !selection) return;
    event.preventDefault();
    event.stopPropagation();
    moveEnd(end, selection[end] + by);
  }

  /** Shifts a label so that it stays inside, by where it is. */
  const shift = (left: number) => `${-100 * Math.min(1, Math.max(0, left / Math.max(1, width)))}%`;
</script>

<div class="across">
  <div
    bind:this={box}
    bind:clientWidth={width}
    class="timeline"
    role="slider"
    tabindex="0"
    aria-label="Time"
    aria-valuemin={oldest}
    aria-valuemax={now}
    aria-valuenow={at}
    aria-valuetext={`${formatDay(at)}, ${formatTime(at)}`}
    onpointerdown={down}
    onpointermove={move}
    onpointerup={up}
    onpointercancel={up}
    onpointerleave={() => (hover = undefined)}
    onwheel={wheel}
    onkeydown={key}
  >
    {#each ticks as tick (tick.time)}
      <span class={["tick", { day: tick.isDay }]} style:left={`${x(tick.time)}px`}>
        {isFree(x(tick.time)) ? tick.label : ""}
      </span>
    {/each}

    {#if visit}
      {#each place([visit]) as part (part.start)}
        <div class="visit" style:left={`${part.left}px`} style:width={`${part.width}px`}></div>
      {/each}
    {/if}

    <svg {width} height={BAR} aria-hidden="true"><path d={bars} /></svg>
    <div class="track" style:width={`${Math.min(width, x(now))}px`}></div>
    {#each place(spans) as part (part.start)}
      <div class="recorded" style:left={`${part.left}px`} style:width={`${part.width}px`}></div>
    {/each}
    {#each place(seen) as part (part.start)}
      <div class="seen" style:left={`${part.left}px`} style:width={`${part.width}px`}></div>
    {/each}
    {#each names as name (name.start)}
      <button
        type="button"
        class={["name", { chosen: visit && visit.start >= name.start && visit.start <= name.end }]}
        style:left={`${name.left}px`}
        data-visit={name.start}
        onclick={(event) => event.detail === 0 && onvisit(name.visit)}
      >
        {name.text}{name.count > 1 ? ` ${name.count}` : ""}
      </button>
    {/each}

    {#if selection}
      {#each place([selection]) as part (part.start)}
        <div class="selection" style:left={`${part.left}px`} style:width={`${part.width}px`}></div>
      {/each}
      {#each ends as end (end)}
        <div
          class={["end", end]}
          role="slider"
          tabindex="0"
          aria-label={end === "start" ? "Start of the download" : "End of the download"}
          aria-valuemin={oldest}
          aria-valuemax={newest}
          aria-valuenow={selection[end]}
          aria-valuetext={formatTime(selection[end])}
          style:left={`${x(selection[end])}px`}
          onpointerdown={(event) => {
            event.stopPropagation();
            event.currentTarget.setPointerCapture(event.pointerId);
            pulled = end;
            hover = undefined;
          }}
          onpointermove={(event) => {
            event.stopPropagation();
            if (pulled === end) moveEnd(end, timeAt(event));
          }}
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

    {#if hover !== undefined}<div class="hover" style:left={`${hover}px`}></div>{/if}
    <div class="line" style:left={`${x(at)}px`}>
      <span style:translate={`${shift(x(at))} 0`}>{isLive ? "Live" : formatTime(at)}</span>
    </div>
  </div>

  {#if hover !== undefined && hovered !== undefined}
    <div class="look" style:left={`clamp(0px, ${hover - 92}px, ${Math.max(0, width - 184)}px)`}>
      <div class="picture">
        {#if hoveredEvent}
          {#key keyOf(hoveredEvent)}<img src={pictureOf(hoveredEvent)} alt="" />{/key}
        {:else if looked !== undefined}
          <Still {camera} {clips} at={Math.min(looked, now)} />
        {/if}
      </div>
      <p>
        {#if hoveredEvent}<strong>{nameOf(hoveredEvent)}</strong>{/if}
        <span>{formatTime(Math.min(hovered, now))}</span>
      </p>
    </div>
  {/if}
</div>

<style>
  .across {
    position: relative;
    min-width: 0;
  }

  .timeline {
    position: relative;
    overflow: hidden;
    height: 5.25rem;
    cursor: pointer;
    touch-action: none;
    user-select: none;
    -webkit-user-select: none;
    font-size: 0.75rem;
    font-variant-numeric: tabular-nums;
  }

  .timeline:focus-visible {
    outline: none;
  }

  .timeline:focus-visible .line span {
    outline: 2px solid var(--text);
    outline-offset: -2px;
  }

  .timeline > * {
    position: absolute;
    pointer-events: none;
  }

  .tick {
    top: 0;
    bottom: 0;
    padding-left: 5px;
    border-left: 1px solid var(--line);
    color: var(--muted);
    white-space: nowrap;
  }

  .tick.day {
    border-color: var(--muted);
    color: var(--text);
    font-weight: 640;
  }

  svg {
    bottom: 8px;
    left: 0;
    fill: var(--motion);
  }

  .track,
  .recorded {
    bottom: 0;
    left: 0;
    height: 6px;
    border-radius: 3px;
    background: var(--recorded-track);
  }

  .recorded {
    background: var(--recorded);
  }

  /* From the name down to the video. */
  .seen {
    bottom: 6px;
    height: 2px;
    background: var(--seen);
  }

  .visit {
    top: 0;
    bottom: 0;
    background: color-mix(in oklab, var(--accent) 22%, transparent);
  }

  .timeline > .name {
    top: 23px;
    max-width: 14rem;
    overflow: hidden;
    padding: 0 7px;
    border: 0;
    border-radius: 0 var(--radius) var(--radius) 0;
    background: var(--seen);
    color: var(--on-seen);
    font: inherit;
    font-weight: 640;
    line-height: 19px;
    text-overflow: ellipsis;
    white-space: nowrap;
    pointer-events: auto;
    cursor: pointer;
  }

  .name:hover {
    background: color-mix(in oklab, var(--seen), var(--text) 20%);
  }

  .timeline > .name.chosen {
    background: var(--accent);
    color: var(--on-accent);
  }

  .name:focus-visible {
    outline-offset: -2px;
    outline-color: var(--text);
  }

  .line,
  .hover {
    top: 0;
    bottom: 0;
    width: 2px;
    margin-left: -1px;
    background: var(--accent);
  }

  .hover {
    width: 1px;
    margin-left: 0;
    background: var(--text);
  }

  .line span {
    position: absolute;
    top: 0;
    left: 0;
    padding: 1px 7px;
    border-radius: var(--radius);
    background: var(--accent);
    color: var(--on-accent);
    font-weight: 640;
    white-space: nowrap;
  }

  .selection {
    top: 0;
    bottom: 0;
    background: color-mix(in oklab, var(--text) 14%, transparent);
  }

  .timeline > .end {
    top: 0;
    bottom: 0;
    width: 2px;
    margin-left: -1px;
    background: var(--text);
    outline: none;
    pointer-events: auto;
  }

  /* What can be grabbed: outside of the selection, so that there is room when it is short. */
  .end span {
    position: absolute;
    bottom: 0;
    padding: 0.3rem 0.45rem;
    background: var(--text);
    color: var(--bg);
    font-weight: 640;
    white-space: nowrap;
    cursor: ew-resize;
  }

  .end.start span {
    right: 100%;
    border-radius: var(--radius) 0 0 var(--radius);
  }

  .end.end span {
    left: 100%;
    border-radius: 0 var(--radius) var(--radius) 0;
  }

  .end:focus-visible span {
    outline: 2px solid var(--accent-line);
    outline-offset: 1px;
  }

  .look {
    position: absolute;
    z-index: 5;
    bottom: calc(100% + 0.6rem);
    width: 184px;
    padding: 4px;
    border-radius: var(--radius);
    background: var(--raised);
    box-shadow: 0 8px 24px rgb(0 0 0 / 35%);
    pointer-events: none;
  }

  .picture {
    overflow: hidden;
    aspect-ratio: 16 / 9;
    border-radius: 4px;
    background: var(--screen);
  }

  .picture img {
    display: block;
    width: 100%;
    height: 100%;
    object-fit: contain;
  }

  .look p {
    display: flex;
    justify-content: space-between;
    padding: 4px 4px 1px;
    font-size: 0.75rem;
    font-variant-numeric: tabular-nums;
  }

  .look strong {
    color: var(--seen);
    font-weight: 640;
  }

  .look span {
    margin-left: auto;
  }
</style>
