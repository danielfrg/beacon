import type { Camera, CameraEvent } from "./types";

/** How much video from before and after an event belongs to it, in milliseconds. */
export const AROUND = 5000;
/** A visit that goes on is saved every minute, and the page asks for it a moment later. */
const NOW = 75_000;
/** The minute an event ends in has to be recorded completely. */
const READY_AFTER = 85_000;
/** Until then it can go on. */
const OVER_AFTER = 125_000;

/** Whether someone is still there. */
export const isNow = (event: CameraEvent, now: number) => now - event.end < NOW;
/** Whether all of its video is there. */
export const isReady = (event: CameraEvent, now: number) =>
  event.has_video && now - event.end > READY_AFTER;
export const isOver = (event: CameraEvent, now: number) => now - event.end > OVER_AFTER;

export const nameOf = (event: CameraEvent) => capitalize(event.label);
export const capitalize = (text: string) => text.charAt(0).toUpperCase() + text.slice(1);

/** Ids are only unique for a camera. */
export const keyOf = (event: CameraEvent) => `${event.camera}/${event.id}`;

export const pictureOf = (event: CameraEvent) =>
  `/api/cameras/${encodeURIComponent(event.camera)}/events/${event.id}/picture`;

/** The page of a camera, live or at a moment. */
export function pageOf(camera: Camera | string, at?: number, event?: CameraEvent): string {
  const path = `/cameras/${encodeURIComponent(typeof camera === "string" ? camera : camera.id)}`;
  if (at === undefined) return path;
  return `${path}?at=${Math.floor(at)}${event ? `&event=${event.id}` : ""}`;
}

/** The page of its camera, just before it started. */
export const timelineOf = (event: CameraEvent) => pageOf(event.camera, event.start - AROUND, event);
