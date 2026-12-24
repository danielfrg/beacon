import type { Activity, Clip, Motion, Sighting } from "./types";

/** A stretch of time. */
export interface Span {
  start: number;
  end: number;
}

/** Clips closer than this follow each other: cameras take a moment between two. */
const SEAM = 3000;

export const loadClips = (camera: string, signal: AbortSignal) =>
  load<Clip[]>(camera, "recordings", signal);

/** When something moved. */
export const loadMotion = (camera: string, signal: AbortSignal) =>
  load<Motion[]>(camera, "motion", signal);

/** How much moved on one of the days `daysBetween` gives. */
export const loadActivity = (camera: string, day: string, signal: AbortSignal) =>
  load<Activity[]>(camera, `activity/${day}`, signal);

/** What was seen on one of those days. */
export const loadSightings = (camera: string, day: string, signal: AbortSignal) =>
  load<Sighting[]>(camera, `sightings/${day}`, signal);

/** The days in UTC, like `2026-01-31`, from one moment to another. */
export function daysBetween(from: number, to: number): string[] {
  const DAY = 24 * 60 * 60 * 1000;
  const days: string[] = [];
  for (let day = Math.floor(from / DAY) * DAY; day <= to; day += DAY)
    days.push(new Date(day).toISOString().slice(0, 10));
  return days;
}

async function load<T>(camera: string, what: string, signal: AbortSignal): Promise<T> {
  const response = await fetch(`/api/cameras/${encodeURIComponent(camera)}/${what}`, { signal });
  if (!response.ok) throw new Error(`${what}: ${response.status}`);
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
export const spansOf = (clips: Clip[]) => join(clips, SEAM);

/** `parts`, which are in order, with those closer than `gap` as one. */
export function join(parts: Span[], gap: number): Span[] {
  const spans: Span[] = [];
  for (const { start, end } of parts) {
    const last = spans.at(-1);
    if (last && start - last.end < gap) last.end = Math.max(last.end, end);
    else spans.push({ start, end });
  }
  return spans;
}
