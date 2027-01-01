<script lang="ts">
  // Turns the camera with directional buttons, arrow keys, or (when toggled on) by dragging or clicking the picture.
  // A camera takes seconds to turn, so the picture stays where it was moved until the video is there too.
  import type { Snippet } from "svelte";
  import { moveCamera } from "../lib/move";
  import type { Camera } from "../lib/types";
  import Icon, { type IconName } from "./Icon.svelte";

  let { camera, children }: { camera: Camera; children: Snippet<[boolean]> } = $props();

  /** Pixels a click can move before it becomes a drag. */
  const CLICK = 5;
  /** How far a button press or arrow key turns, in parts of the picture. */
  const STEP = 0.25;
  /** Delay before holding a directional button starts repeating, and how often it repeats. */
  const HOLD_DELAY = 350;
  const HOLD_EVERY = 450;

  const DIRECTIONS: readonly { icon: IconName; label: string; right: number; down: number }[] = [
    { icon: "left", label: "Turn left", right: -STEP, down: 0 },
    { icon: "up", label: "Turn up", right: 0, down: -STEP },
    { icon: "down", label: "Turn down", right: 0, down: STEP },
    { icon: "right", label: "Turn right", right: STEP, down: 0 },
  ];

  const KEYS: Record<string, [number, number]> = {
    ArrowLeft: [-STEP, 0],
    ArrowRight: [STEP, 0],
    ArrowUp: [0, -STEP],
    ArrowDown: [0, STEP],
  };

  const TYPING = "input, textarea, select, [contenteditable], [role=dialog], [role=listbox]";

  let stage: HTMLElement;
  /** Whether dragging or clicking the video turns the camera. */
  let dragOn = $state(false);
  /** How far the picture is from its place, in parts of it. */
  let shift = $state({ x: 0, y: 0 });
  let grab = $state<{ id: number; x: number; y: number; from: { x: number; y: number }; isDrag: boolean }>();
  /** How many moves aren't done. */
  let moves = $state(0);
  let problem = $state("");

  let holdDelay: ReturnType<typeof setTimeout> | undefined;
  let holdInterval: ReturnType<typeof setInterval> | undefined;

  const status = $derived(moves > 0 ? "Turning…" : problem || (dragOn ? "Drag or click to turn" : ""));

  $effect(() => {
    window.addEventListener("keydown", key, { capture: true });
    window.addEventListener("blur", stopHold);
    return () => {
      window.removeEventListener("keydown", key, { capture: true });
      window.removeEventListener("blur", stopHold);
      stopHold();
    };
  });

  function down(event: PointerEvent) {
    if (!dragOn || event.button !== 0 || !event.isPrimary) return;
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
    const target = event.target instanceof Element ? event.target : undefined;
    if (target?.closest(TYPING) || document.querySelector("[role=dialog]")) return;
    event.preventDefault();
    turn(...by);
  }

  function press(right: number, down: number, event: PointerEvent) {
    if (event.button !== 0 || !event.isPrimary) return;
    event.stopPropagation();
    stopHold();
    turn(right, down);
    holdDelay = setTimeout(() => {
      holdInterval = setInterval(() => turn(right, down), HOLD_EVERY);
    }, HOLD_DELAY);
  }

  function stopHold() {
    clearTimeout(holdDelay);
    clearInterval(holdInterval);
    holdDelay = undefined;
    holdInterval = undefined;
  }

  function activate(right: number, down: number, event: MouseEvent) {
    event.stopPropagation();
    // Pointer presses already ran on pointerdown; handle keyboard Enter/Space here.
    if (event.detail === 0) turn(right, down);
  }

  function toggleDrag(event: MouseEvent) {
    event.stopPropagation();
    dragOn = !dragOn;
    if (!dragOn && grab) {
      shift = moves > 0 ? grab.from : { x: 0, y: 0 };
      grab = undefined;
    }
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
    // The video shows what was moved now, so both change at once.
    if (moves === 0) {
      shift = { x: 0, y: 0 };
      if (grab) grab = undefined;
    }
  }

  function limit(part: number) {
    return Math.max(-1, Math.min(1, part));
  }
</script>

<section
  bind:this={stage}
  class={{ interactive: dragOn, grabbed: grab?.isDrag }}
  aria-label="Camera controls. Use the buttons, arrow keys, or drag mode to turn the camera."
  onpointerdown={down}
  onpointermove={drag}
  onpointerup={up}
  onpointercancel={cancel}
>
  <div class={{ glide: !grab && moves > 0 }} style:transform={`translate(${shift.x * 100}%, ${shift.y * 100}%)`}>
    {@render children(moves > 0)}
  </div>

  <p role="status" class={{ shown: Boolean(status) }}>{status}</p>

  <div class="pad" role="group" aria-label="Turn camera" onpointerdown={(event) => event.stopPropagation()}>
    {#each DIRECTIONS as dir (dir.icon)}
      <button
        type="button"
        aria-label={dir.label}
        title={dir.label}
        onpointerdown={(event) => press(dir.right, dir.down, event)}
        onpointerup={stopHold}
        onpointercancel={stopHold}
        onpointerleave={stopHold}
        onblur={stopHold}
        onclick={(event) => activate(dir.right, dir.down, event)}
      >
        <Icon name={dir.icon} />
      </button>
    {/each}
    <span class="divider" aria-hidden="true"></span>
    <button
      type="button"
      aria-label={dragOn ? "Disable drag or click to turn" : "Enable drag or click to turn"}
      title={dragOn ? "Disable drag or click to turn" : "Drag or click video to turn"}
      aria-pressed={dragOn}
      onclick={toggleDrag}
    >
      <Icon name="aim" />
    </button>
  </div>
</section>

<style>
  section {
    position: relative;
    overflow: hidden;
    background: var(--screen);
    user-select: none;
    -webkit-user-select: none;
  }

  .interactive {
    cursor: grab;
    touch-action: none;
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
    border: 1px solid var(--line);
    border-radius: var(--radius);
    background: color-mix(in oklab, var(--panel) 84%, transparent);
    backdrop-filter: blur(10px);
    -webkit-backdrop-filter: blur(10px);
    font-size: 0.8125rem;
    font-weight: 560;
    white-space: nowrap;
    opacity: 0;
    transform: translateX(-50%);
    transition: opacity 0.15s;
    pointer-events: none;
  }

  .shown {
    opacity: 1;
  }

  .pad {
    position: absolute;
    bottom: 0.75rem;
    left: 50%;
    display: flex;
    align-items: center;
    gap: 0.25rem;
    padding: 0.25rem;
    border: 1px solid var(--line);
    border-radius: calc(var(--radius) + 3px);
    background: color-mix(in oklab, var(--panel) 84%, transparent);
    backdrop-filter: blur(10px);
    -webkit-backdrop-filter: blur(10px);
    box-shadow: 0 4px 16px rgb(0 0 0 / 0.28);
    transform: translateX(-50%);
  }

  .pad button {
    display: grid;
    place-items: center;
    width: 2.25rem;
    height: 2.25rem;
    padding: 0;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: var(--text);
    cursor: pointer;
    touch-action: manipulation;
    transition:
      background 120ms,
      transform 80ms;
  }

  .pad button:hover {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  .pad button:active {
    background: color-mix(in oklab, var(--raised), var(--text) 18%);
    transform: scale(0.95);
  }

  .pad button[aria-pressed="true"] {
    background: var(--accent);
    color: var(--on-accent);
  }

  .pad button[aria-pressed="true"]:hover {
    background: color-mix(in oklab, var(--accent), var(--text) 10%);
  }

  .divider {
    width: 1px;
    height: 1.25rem;
    margin: 0 0.1rem;
    background: var(--line);
  }

  @media (max-width: 52rem) {
    .pad {
      bottom: 0.5rem;
    }

    .pad button {
      width: 2.6rem;
      height: 2.6rem;
    }
  }
</style>
