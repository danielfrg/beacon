/** The most the picture may lag behind what has arrived, in seconds. */
const MAX_LAG = 2.5;
/** How far behind it starts. Cameras send in bursts, up to half a second apart. */
const START_LAG = 0.8;
/** Seconds of played video kept in memory. */
const KEEP = 5;

/** Plays the endless MP4 at `url` in `video`. Returns or throws when it ends. While `isFrozen`, it is
 * only kept for later. */
export async function playLive(
  video: HTMLVideoElement,
  url: string,
  signal: AbortSignal,
  isFrozen: () => boolean,
) {
  const response = await fetch(url, { signal });
  if (!response.ok || !response.body) throw new Error(`live video: ${response.status}`);
  const reader = response.body.getReader();

  // iPhones only have the managed one.
  const Source = window.MediaSource ?? window.ManagedMediaSource;
  const source = new Source();
  const address = URL.createObjectURL(source);
  try {
    video.disableRemotePlayback = true;
    video.src = address;
    await event(source, "sourceopen", signal);

    // The header says what is in the video, and it arrives first.
    let chunk = await read(reader);
    while (chunk && !hasHeader(chunk) && chunk.length < 65536) {
      const more = await read(reader);
      if (!more) return;
      chunk = join(chunk, more);
    }
    const codecs = chunk && codecsOf(chunk);
    if (!chunk || !codecs) return;

    const buffer = source.addSourceBuffer(`video/mp4; codecs="${codecs}"`);
    while (chunk) {
      buffer.appendBuffer(chunk);
      await event(buffer, "updateend", signal);
      if (video.error) throw video.error;
      if (!isFrozen()) await keepUp(video, buffer, signal);
      chunk = await read(reader);
    }
  } finally {
    reader.cancel().catch(() => {});
    video.removeAttribute("src");
    video.load();
    URL.revokeObjectURL(address);
  }
}

async function read(reader: ReadableStreamDefaultReader<Uint8Array<ArrayBuffer>>) {
  return (await reader.read()).value;
}

/** Goes on after it was frozen, with what the camera sees now. */
export function goToNewest(video: HTMLVideoElement) {
  const { buffered } = video;
  if (!video.paused || buffered.length === 0) return;
  const last = buffered.length - 1;
  video.currentTime = Math.max(buffered.start(last), buffered.end(last) - START_LAG);
  video.play().catch(() => {});
}

/** Stays close to the newest frame, and forgets the old ones. */
async function keepUp(video: HTMLVideoElement, buffer: SourceBuffer, signal: AbortSignal) {
  const { buffered } = buffer;
  if (buffered.length === 0) return;
  // When something was lost there is a hole, and only what comes after it plays on.
  const start = buffered.start(buffered.length - 1);
  const end = buffered.end(buffered.length - 1);
  // Wait for enough to start with.
  if (video.currentTime < start && end - start < START_LAG) return;
  if (video.currentTime < start || end - video.currentTime > MAX_LAG) {
    video.currentTime = Math.max(start, end - START_LAG);
  }
  if (video.currentTime - buffered.start(0) > KEEP * 2) {
    buffer.remove(0, video.currentTime - KEEP);
    await event(buffer, "updateend", signal);
  }
}

/** Whether the header is there in full: the boxes `ftyp` and `moov`, which start with their size. */
function hasHeader(bytes: Uint8Array<ArrayBuffer>): boolean {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.length);
  if (bytes.length < 8) return false;
  const moov = view.getUint32(0);
  return bytes.length >= moov + 8 && bytes.length >= moov + view.getUint32(moov);
}

/** The codecs in the header, as browsers want them: `avc1.4d4032,mp4a.40.2`. */
function codecsOf(header: Uint8Array): string | undefined {
  const avcC = find(header, "avcC");
  if (avcC < 0 || header.length < avcC + 8) return;
  const profile = header.slice(avcC + 5, avcC + 8);
  const video = "avc1." + [...profile].map((b) => b.toString(16).padStart(2, "0")).join("");
  // The sound is always AAC.
  return find(header, "mp4a") < 0 ? video : `${video},mp4a.40.2`;
}

/** Where the box `name` is, or -1. */
function find(bytes: Uint8Array, name: string): number {
  return bytes.findIndex((_, i) => [...name].every((c, j) => bytes[i + j] === c.charCodeAt(0)));
}

function join(a: Uint8Array, b: Uint8Array): Uint8Array<ArrayBuffer> {
  const both = new Uint8Array(a.length + b.length);
  both.set(a);
  both.set(b, a.length);
  return both;
}

/** Waits for `name`, or throws when `signal` is aborted. */
function event(target: EventTarget, name: string, signal: AbortSignal): Promise<void> {
  return new Promise((resolve, reject) => {
    const abort = () => reject(signal.reason);
    if (signal.aborted) return abort();
    signal.addEventListener("abort", abort, { once: true });
    target.addEventListener(
      name,
      () => {
        signal.removeEventListener("abort", abort);
        resolve();
      },
      { once: true },
    );
  });
}

declare global {
  interface Window {
    ManagedMediaSource: typeof MediaSource;
  }
}
