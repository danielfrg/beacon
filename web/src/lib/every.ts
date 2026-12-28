/** Calls `load` now and `wait` milliseconds after each time it is done. Returns how to stop, for an effect. */
export function every(wait: number, load: (signal: AbortSignal) => Promise<void>): () => void {
  const stop = new AbortController();
  let timer: ReturnType<typeof setTimeout>;
  async function run() {
    try {
      await load(stop.signal);
    } catch (error) {
      if (!stop.signal.aborted) console.info("trying again:", error);
    }
    if (!stop.signal.aborted) timer = setTimeout(run, wait);
  }
  run();
  return () => {
    stop.abort();
    clearTimeout(timer);
  };
}
