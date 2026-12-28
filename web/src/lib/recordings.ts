import { dayOf, formatTime } from "./time";
import type { Activity, Camera, CameraEvent, Clip, Motion } from "./types";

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

/** The events of all cameras that started on one of those days. */
export const loadEvents = (day: string, signal: AbortSignal) =>
  loadFrom<CameraEvent[]>(`/api/events/${day}`, signal);

/** The days in UTC, like `2026-01-31`, from one moment to another. */
export function daysBetween(from: number, to: number): string[] {
  const DAY = 24 * 60 * 60 * 1000;
  const days: string[] = [];
  for (let day = Math.floor(from / DAY) * DAY; day <= to; day += DAY)
    days.push(new Date(day).toISOString().slice(0, 10));
  return days;
}

const load = <T,>(camera: string, what: string, signal: AbortSignal) =>
  loadFrom<T>(`/api/cameras/${encodeURIComponent(camera)}/${what}`, signal);

export async function loadFrom<T>(url: string, signal: AbortSignal): Promise<T> {
  const response = await fetch(url, { signal });
  if (!response.ok) throw new Error(`${url}: ${response.status}`);
  return response.json();
}

/** The longest video that can be downloaded, in milliseconds. */
export const MAX_DOWNLOAD = 2 * 60 * 60 * 1000;

/** What a link needs to download the video between two times. */
export function download(camera: Camera, start: number, end: number) {
  const [from, to] = [Math.floor(start), Math.ceil(end)];
  const time = formatTime(from).replace(/[:\u202f]/g, (c) => (c === ":" ? "." : " "));
  return {
    href: `/api/cameras/${encodeURIComponent(camera.id)}/download?from=${from}&to=${to}`,
    download: `${camera.name} ${dayOf(from)} ${time}.mp4`,
  };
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

/** Like `clipAt`, but the short seam after a clip still belongs to it. */
export const clipNear = (clips: Clip[], at: number) =>
  clipAt(clips, at) ?? clipAt(clips, at - SEAM);

/** The days with recordings where the user is, like `2026-01-31`, oldest first. */
export function daysOf(spans: Span[]): string[] {
  const days = new Set<string>();
  for (const { start, end } of spans) {
    // Noon, because days with a clock change aren't 24 hours long.
    for (let noon = new Date(start).setHours(12, 0, 0, 0); dayOf(noon) <= dayOf(end); ) {
      days.add(dayOf(noon));
      noon = new Date(noon).setDate(new Date(noon).getDate() + 1);
    }
  }
  return [...days];
}

/**
 * `at`, or the closest recorded moment on the same day: the start of what comes after it, or the last
 * minute of what came before, so that there is something to watch.
 */
export function nearestOnDay(spans: Span[], at: number): number | undefined {
  const from = new Date(at).setHours(0, 0, 0, 0);
  const to = new Date(at).setHours(24, 0, 0, 0);
  let best: number | undefined;
  for (const span of spans) {
    const [start, end] = [Math.max(span.start, from), Math.min(span.end, to)];
    if (start >= end) continue;
    if (start <= at && at < end) return at;
    const time = start > at ? start : Math.max(start, end - 60_000);
    if (best === undefined || Math.abs(time - at) < Math.abs(best - at)) best = time;
  }
  return best;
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
