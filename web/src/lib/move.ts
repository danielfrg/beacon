import type { Camera } from "./types";

/** How far the player is behind what has arrived, in milliseconds. */
const PLAYER_LAG = 800;

/** Moves what the camera sees, by parts of its picture. Done when the video shows it. */
export async function moveCamera(camera: Camera, right: number, down: number) {
  const url = `/api/cameras/${encodeURIComponent(camera.id)}/move`;
  const by = { right: Math.round(right * 1000), down: Math.round(down * 1000) };
  let state = await ask(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(by),
  });
  while (state.is_moving) {
    await sleep(200);
    state = await ask(url);
  }
  await sleep(PLAYER_LAG);
}

/** Starts turning continuously at a speed (-1..1), or stops when both are 0. */
export async function driveCamera(camera: Camera, right: number, down: number) {
  const url = `/api/cameras/${encodeURIComponent(camera.id)}/move`;
  const by = { right: Math.round(right * 1000), down: Math.round(down * 1000) };
  await ask(url, {
    method: "PUT",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(by),
  });
}

async function ask(url: string, init?: RequestInit): Promise<{ is_moving: boolean }> {
  const response = await fetch(url, init);
  if (!response.ok) throw new Error(String(response.status));
  return response.json();
}

function sleep(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
