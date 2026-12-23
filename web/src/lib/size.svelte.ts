/** How large the pictures are on the home page. Kept in the browser. */
export const sizes = ["Small", "Medium", "Large"] as const;
export type Size = (typeof sizes)[number];

const KEY = "picture-size";

function saved(): Size {
  try {
    return sizes.find((size) => size === localStorage.getItem(KEY)) ?? "Medium";
  } catch {
    return "Medium"; // The browser blocks storage.
  }
}

let current = $state<Size>(saved());

export const size = {
  get value() {
    return current;
  },
  set value(next: Size) {
    current = next;
    try {
      localStorage.setItem(KEY, next);
    } catch {
      // The browser blocks storage: the choice lasts until the page is closed.
    }
  },
};
