<script lang="ts">
  // Turns the camera with continuous directional buttons / arrow keys, or (when toggled on) by dragging or
  // clicking the picture.
  import type { Snippet } from "svelte";
  import { driveCamera, moveCamera } from "../lib/move";
  import type { Camera } from "../lib/types";
  import Icon, { type IconName } from "./Icon.svelte";

  let { camera, children }: { camera: Camera; children: Snippet<[boolean]> } = $props();

  /** Pixels a click can move before it becomes a drag. */
  const CLICK = 5;
  /** Continuous pan/tilt speed (0..1). */
  const SPEED = 0.35;
  /** Refresh interval while holding a direction so the server watchdog knows we're still holding. */
  const HEARTBEAT = 2000;
  /** Pulse length for keyboard Enter/Space activation of a directional button. */
  const PULSE = 120;

  const DIRECTIONS: readonly { icon: IconName; label: string; right: number; down: number }[] = [
    { icon: "left", label: "Turn left", right: -SPEED, down: 0 },
    { icon: "up", label: "Turn up", right: 0, down: -SPEED },
    { icon: "down", label: "Turn down", right: 0, down: SPEED },
    { icon: "right", label: "Turn right", right: SPEED, down: 0 },
  ];

  const KEYS: Record<string, [number, number]> = {
    ArrowLeft: [-SPEED, 0],
    ArrowRight: [SPEED, 0],
    ArrowUp: [0, -SPEED],
    ArrowDown: [0, SPEED],
  };

  const TYPING = "input, textarea, select, [contenteditable], [role=dialog], [role=listbox]";

  let stage: HTMLElement;
  /** Whether dragging or clicking the video turns the camera. */
  let dragOn = $state(false);
  /** How far the picture is from its place, in parts of it (during drag/click relative moves). */
  let shift = $state({ x: 0, y: 0 });
  let grab = $state<{ id: number; x: number; y: number; from: { x: number; y: number }; isDrag: boolean }>();
  /** How many relative moves aren't done. */
  let moves = $state(0);
  /** Whether a directional button or arrow key is currently driving the camera. */
  let driving = $state(false);
  let problem = $state("");

  let drivePromise: Promise<void> | undefined;
  let heartbeat: ReturnType<typeof setInterval> | undefined;
  let pulseTimer: ReturnType<typeof setTimeout> | undefined;
  let activeKey: string | undefined;

  const status = $derived(
    moves > 0 || driving ? "Turning…" : problem || (dragOn ? "Drag or click to turn" : ""),
  );

  $effect(() => {
    window.addEventListener("keydown", keyDown, { capture: true });
    window.addEventListener("keyup", keyUp, { capture: true });
    window.addEventListener("blur", stopDrive);
    return () => {
      window.removeEventListener("keydown", keyDown, { capture: true });
      window.removeEventListener("keyup", keyUp, { capture: true });
      window.removeEventListener("blur", stopDrive);
      stopDrive();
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

  function keyDown(event: KeyboardEvent) {
    const by = KEYS[event.key];
    if (!by || event.metaKey || event.ctrlKey || event.altKey) return;
    const target = event.target instanceof Element ? event.target : undefined;
    if (target?.closest(TYPING) || document.querySelector("[role=dialog]")) return;
    event.preventDefault();
    if (event.repeat) return;
    activeKey = event.key;
    startDrive(...by);
  }

  function keyUp(event: KeyboardEvent) {
    if (event.key === activeKey) stopDrive();
  }

  function press(right: number, down: number, event: PointerEvent) {
    if (event.button !== 0 || !event.isPrimary) return;
    event.stopPropagation();
    startDrive(right, down);
  }

  function startDrive(right: number, down: number) {
    clearTimeout(pulseTimer);
    pulseTimer = undefined;
    clearInterval(heartbeat);
    problem = "";
    driving = true;
    const cam = camera;
    drivePromise = driveCamera(cam, right, down).catch(() => {
      if (driving) problem = "The camera couldn't be moved.";
    });
    heartbeat = setInterval(() => {
      void driveCamera(cam, right, down).catch(() => {});
    }, HEARTBEAT);
  }

  function stopDrive() {
    clearTimeout(pulseTimer);
    pulseTimer = undefined;
    clearInterval(heartbeat);
    heartbeat = undefined;
    activeKey = undefined;
    if (!driving) return;
    driving = false;
    const cam = camera;
    const pending = drivePromise;
    drivePromise = undefined;
    // Wait for the start request to reach the server so quick taps always pair start -> stop.
    void (pending ?? Promise.resolve()).finally(() => {
      void driveCamera(cam, 0, 0).catch(() => {});
    });
  }

  function activate(right: number, down: number, event: MouseEvent) {
    event.stopPropagation();
    // Pointer presses already ran on pointerdown; handle keyboard Enter/Space with a short pulse.
    if (event.detail === 0) {
      startDrive(right, down);
      pulseTimer = setTimeout(stopDrive, PULSE);
    }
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
  aria-label="Camera controls. Hold the buttons or arrow keys, or enable drag mode, to turn the camera."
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
        onpointerup={stopDrive}
        onpointercancel={stopDrive}
        onpointerleave={stopDrive}
        onblur={stopDrive}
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
