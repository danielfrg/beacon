/** What the keys do on a page. The same ones do the same everywhere, see `Layout.svelte`. */
export interface Actions {
  /** Play or pause. */
  toggle?: () => void;
  /** Moves by some milliseconds. */
  skip?: (by: number) => void;
  older?: () => void;
  newer?: () => void;
  live?: () => void;
  /** Goes to a camera, by its place. Without it, to what it sees now. */
  camera?: (index: number) => void;
}

const isMac = /Mac|iPhone|iPad/.test(navigator.platform);
/** Opens "Go to…". */
export const GO_TO = isMac ? "⌘K" : "Ctrl K";

/** For the list in the settings. */
export const keys: { keys: string[]; what: string }[] = [
  { keys: [GO_TO], what: "Go to a page, a camera or a moment" },
  { keys: ["Space"], what: "Play or pause" },
  { keys: ["←", "→"], what: "10 seconds back or forward" },
  { keys: ["J", "K"], what: "Older or newer event" },
  { keys: ["L"], what: "Back to live" },
  { keys: ["1", "–", "9"], what: "Camera by its place, at the same moment" },
];

/** Things with a use of their own for a key. */
const TYPING = "input, textarea, select, [contenteditable], [role=dialog], [role=listbox]";
const PRESSING = "button, a, [role=switch], [role=tab]";

/** What was pressed last, if that was with the mouse or a finger. */
let pointed: Element | undefined;
addEventListener("pointerdown", (event) => (pointed = event.target instanceof Element ? event.target : undefined), true);

/** Does what the pressed key is for. */
export function press(event: KeyboardEvent, actions: Actions, goToCamera: (index: number) => void) {
  if (event.key === "Tab") pointed = undefined;
  if (event.defaultPrevented || event.metaKey || event.ctrlKey || event.altKey) return;
  const target = event.target instanceof Element ? event.target : undefined;
  // Also when the palette or a calendar is open and nothing in it has the focus.
  if (target?.closest(TYPING) || document.querySelector("[role=dialog]")) return;

  const action = {
    " ": actions.toggle,
    ArrowLeft: actions.skip && (() => actions.skip!(-10_000)),
    ArrowRight: actions.skip && (() => actions.skip!(10_000)),
    j: actions.older,
    k: actions.newer,
    l: actions.live,
  }[event.key.length === 1 ? event.key.toLowerCase() : event.key];
  // Whoever uses the page with the keyboard presses buttons with the space bar. After a click it isn't for the
  // button, and without the focus the browser doesn't press it either.
  const button = target?.closest(PRESSING);
  if (event.key === " " && button instanceof HTMLElement) {
    if (!pointed || !button.contains(pointed)) return;
    button.blur();
  }

  if (action) {
    event.preventDefault();
    action();
  } else if (/^[1-9]$/.test(event.key) && !event.shiftKey) {
    event.preventDefault();
    (actions.camera ?? goToCamera)(Number(event.key) - 1);
  }
}
