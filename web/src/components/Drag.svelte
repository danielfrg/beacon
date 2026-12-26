<script lang="ts">
  // Turns the camera by dragging its picture, or by clicking what should be in the middle. A camera takes
  // seconds to turn, so the picture stays where it was dragged until the video is there too.
  import type { Snippet } from "svelte";
  import { moveCamera } from "../lib/move";
  import type { Camera } from "../lib/types";

  let { camera, children }: { camera: Camera; children: Snippet<[boolean]> } = $props();

  /** Pixels a click can move. */
  const CLICK = 5;
  /** How far an arrow key goes, in parts of the picture. */
  const KEY = 0.25;
  const KEYS: Record<string, [number, number]> = {
    ArrowLeft: [-KEY, 0],
    ArrowRight: [KEY, 0],
    ArrowUp: [0, -KEY],
    ArrowDown: [0, KEY],
  };

  let stage: HTMLElement;
  /** How far the picture is from its place, in parts of it. */
  let shift = $state({ x: 0, y: 0 });
  let grab = $state<{ id: number; x: number; y: number; from: { x: number; y: number }; isDrag: boolean }>();
  /** How many moves aren't done. */
  let moves = $state(0);
  let problem = $state("");

  function down(event: PointerEvent) {
    if (event.button !== 0 || !event.isPrimary) return;
    stage.setPointerCapture(event.pointerId);
    grab = { id: event.pointerId, x: event.clientX, y: event.clientY, from: { ...shift }, isDrag: false };
  }

  function drag(event: PointerEvent) {
    if (grab?.id !== event.pointerId) return;
    const [x, y] = [event.clientX - grab.x, event.clientY - grab.y];
    if (!grab.isDrag && Math.hypot(x, y) < CLICK) return;
    grab.isDrag = true;
    shift = { x: limit(grab.from.x + x / stage.clientWidth), y: limit(grab.from.y + y / stage.clientHeight) };
  }

  function up(event: PointerEvent) {
    if (grab?.id !== event.pointerId) return;
    const { from, isDrag } = grab;
    grab = undefined;
    if (isDrag) return move(from.x - shift.x, from.y - shift.y);
    const box = stage.getBoundingClientRect();
    turn((event.clientX - box.left) / box.width - 0.5, (event.clientY - box.top) / box.height - 0.5);
  }

  function cancel(event: PointerEvent) {
    if (grab?.id !== event.pointerId) return;
    shift = moves > 0 ? grab.from : { x: 0, y: 0 };
    grab = undefined;
  }

  function key(event: KeyboardEvent) {
    const by = KEYS[event.key];
    if (!by || event.metaKey || event.ctrlKey || event.altKey) return;
    event.preventDefault();
    turn(...by);
  }

  function turn(right: number, down: number) {
    const from = shift;
    shift = { x: limit(from.x - right), y: limit(from.y - down) };
    move(from.x - shift.x, from.y - shift.y);
  }

  async function move(right: number, down: number) {
    problem = "";
    moves += 1;
    try {
      await moveCamera(camera, right, down);
    } catch {
      problem = "The camera couldn't be moved.";
    }
    moves -= 1;
    // The video shows what was dragged now, so both change at once.
    if (moves === 0) {
      shift = { x: 0, y: 0 };
      if (grab) grab = undefined;
    }
  }

  function limit(part: number) {
    return Math.max(-1, Math.min(1, part));
  }
</script>

<!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
<section
  bind:this={stage}
  class={{ grabbed: grab?.isDrag }}
  tabindex="0"
  aria-label="Live video. Drag it, or use the arrow keys, to turn the camera."
  onpointerdown={down}
  onpointermove={drag}
  onpointerup={up}
  onpointercancel={cancel}
  onkeydown={key}
>
  <div class={{ glide: !grab && moves > 0 }} style:transform={`translate(${shift.x * 100}%, ${shift.y * 100}%)`}>
    {@render children(moves > 0)}
  </div>
  <p role="status" class={{ shown: moves > 0 || problem }}>{moves > 0 ? "Turning…" : problem}</p>
</section>

<style>
  section {
    position: relative;
    overflow: hidden;
    background: var(--screen);
    cursor: grab;
    touch-action: none;
    user-select: none;
    -webkit-user-select: none;
  }

  section:focus-visible {
    outline-offset: -2px;
  }

  .grabbed {
    cursor: grabbing;
  }

  .glide {
    transition: transform 0.25s ease-out;
  }

  p {
    position: absolute;
    top: 0.75rem;
    left: 50%;
    padding: 0.25rem 0.7rem;
    border-radius: var(--radius);
    background: var(--raised);
    font-size: 0.8125rem;
    font-weight: 560;
    opacity: 0;
    transform: translateX(-50%);
    transition: opacity 0.15s;
    pointer-events: none;
  }

  .shown {
    opacity: 1;
  }
</style>
