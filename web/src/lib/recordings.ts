import type { Clip } from "./types";

/** A stretch of time. */
export interface Span {
  start: number;
  end: number;
}

/** Clips closer than this follow each other: cameras take a moment between two. */
const SEAM = 3000;

export async function loadClips(camera: string, signal: AbortSignal): Promise<Clip[]> {
  const response = await fetch(`/api/cameras/${encodeURIComponent(camera)}/recordings`, { signal });
  if (!response.ok) throw new Error(`recordings: ${response.status}`);
  return response.json();
}

/** The clip that has the moment `at`. `clips` are in order. */
export function clipAt(clips: Clip[], at: number): Clip | undefined {
  // The newest one that starts before `at`.
  let low = 0;
  let high = clips.length;
  while (low < high) {
    const middle = (low + high) >> 1;
    if (clips[middle]!.start <= at) low = middle + 1;
    else high = middle;
  }
  const clip = clips[low - 1];
  return clip && at < clip.end ? clip : undefined;
}

/** `at`, or the closest moment after it that was recorded, or else the end of the last clip. */
export function nearest(clips: Clip[], at: number): number | undefined {
  if (clipAt(clips, at)) return at;
  const next = clips.find((clip) => clip.start > at);
  if (next) return next.start;
  const last = clips.at(-1);
  return last && Math.max(last.start, last.end - 5000);
}

/** The clips as the stretches they make together. */
export function spansOf(clips: Clip[]): Span[] {
  const spans: Span[] = [];
  for (const { start, end } of clips) {
    const last = spans.at(-1);
    if (last && start - last.end < SEAM) last.end = Math.max(last.end, end);
    else spans.push({ start, end });
  }
  return spans;
}
