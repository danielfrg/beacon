/** Light or dark. Kept in the browser, and set before the page is drawn by `inertia.blood`. */
export const themes = ["System", "Light", "Dark"] as const;
export type Theme = (typeof themes)[number];

const KEY = "theme";

let current = $state<Theme>(
  themes.find((theme) => theme === document.documentElement.dataset.theme) ?? "System",
);

export const theme = {
  get value() {
    return current;
  },
  set value(next: Theme) {
    current = next;
    document.documentElement.dataset.theme = next;
    try {
      localStorage.setItem(KEY, next);
    } catch {
      // The browser blocks storage: the choice lasts until the page is closed.
    }
  },
};
