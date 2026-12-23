/** The most the picture may lag behind what has arrived, in seconds. */
const MAX_LAG = 2.5;
/** How far behind it starts. Cameras send in bursts, up to half a second apart. */
const START_LAG = 0.8;
/** Seconds of played video kept in memory. */
const KEEP = 5;

/** Plays the endless MP4 at `url` in `video`. Returns or throws when it ends. */
export async function playLive(video: HTMLVideoElement, url: string, signal: AbortSignal) {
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

    // The header says what kind of H.264 this is, and it arrives first.
    let chunk = await read(reader);
    let codec = chunk && codecOf(chunk);
    while (chunk && !codec && chunk.length < 65536) {
      const more = await read(reader);
      if (!more) return;
      chunk = join(chunk, more);
      codec = codecOf(chunk);
    }
    if (!chunk || !codec) return;

    const buffer = source.addSourceBuffer(`video/mp4; codecs="${codec}"`);
    while (chunk) {
      buffer.appendBuffer(chunk);
      await event(buffer, "updateend", signal);
      if (video.error) throw video.error;
      await keepUp(video, buffer, signal);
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

/** Stays close to the newest frame, and forgets the old ones. */
async function keepUp(video: HTMLVideoElement, buffer: SourceBuffer, signal: AbortSignal) {
  const { buffered } = buffer;
  if (buffered.length === 0) return;
  const start = buffered.start(0);
  const end = buffered.end(buffered.length - 1);
  // Wait for enough to start with.
  if (video.currentTime < start && end - start < START_LAG) return;
  if (video.currentTime < start || end - video.currentTime > MAX_LAG) {
    video.currentTime = Math.max(start, end - START_LAG);
  }
  if (video.currentTime - start > KEEP * 2) {
    buffer.remove(0, video.currentTime - KEEP);
    await event(buffer, "updateend", signal);
  }
}

/** The codec in the `avcC` box, as browsers want it: `avc1.4d4032`. */
function codecOf(bytes: Uint8Array): string | undefined {
  const [a, v, c, C] = [0x61, 0x76, 0x63, 0x43];
  const at = bytes.findIndex(
    (b, i) => b === a && bytes[i + 1] === v && bytes[i + 2] === c && bytes[i + 3] === C,
  );
  if (at < 0 || bytes.length < at + 8) return;
  const profile = bytes.slice(at + 5, at + 8);
  return "avc1." + [...profile].map((b) => b.toString(16).padStart(2, "0")).join("");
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
