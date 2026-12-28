import { loadFrom } from "./recordings";
import type { Camera } from "./types";

let all = $state.raw<Camera[]>([]);
let isAsked = false;

/** Every camera, for what is on all pages: going somewhere by typing or with a key. The main one is first. */
export const cameras = {
  get all() {
    return all;
  },
  /** Asks for them, once. They only change when Beacon starts again. */
  async load() {
    if (isAsked) return;
    isAsked = true;
    try {
      all = await loadFrom<Camera[]>("/api/cameras", new AbortController().signal);
    } catch {
      isAsked = false; // The next page tries again.
    }
  },
};
