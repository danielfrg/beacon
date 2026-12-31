<script lang="ts">
  import Icon from "../../components/Icon.svelte";
  import { loadFrom } from "../../lib/recordings";
  import { formatDay, formatTime } from "../../lib/time";
  import type { LogLine } from "../../lib/types";

  type Level = "all" | "info" | "warn" | "error";

  let lines = $state.raw<LogLine[]>();
  let isFailing = $state(false);
  let paused = $state(false);
  let search = $state("");
  let level = $state<Level>("all");
  let copied = $state(false);
  let refreshNonce = $state(0);

  const visible = $derived.by(() => {
    if (!lines) return [];
    const q = search.trim().toLowerCase();
    return lines.filter((line) => {
      const l = line.level ?? "info";
      if (level !== "all" && l !== level) return false;
      if (q && !line.text.toLowerCase().includes(q)) return false;
      return true;
    });
  });

  $effect(() => {
    const isPaused = paused;
    void refreshNonce;
    const stop = new AbortController();
    let timer: ReturnType<typeof setTimeout> | undefined;
    async function refresh() {
      try {
        lines = (await loadFrom<LogLine[]>("/api/logs", stop.signal)).reverse();
        isFailing = false;
      } catch {
        if (stop.signal.aborted) return;
        isFailing = true;
      }
      if (!isPaused && !stop.signal.aborted) {
        timer = setTimeout(refresh, 3000);
      }
    }
    refresh();
    return () => {
      stop.abort();
      if (timer !== undefined) clearTimeout(timer);
    };
  });

  async function copyVisible() {
    const text = visible
      .map((line) => `${new Date(line.time).toISOString()} [${line.level ?? "info"}] ${line.text}`)
      .join("\n");
    try {
      await navigator.clipboard.writeText(text);
      copied = true;
      setTimeout(() => (copied = false), 1500);
    } catch {}
  }
</script>

<div class="bar">
  <input type="search" aria-label="Filter logs" placeholder="Filter logs…" bind:value={search} />
  <div class="levels" role="group" aria-label="Filter by level">
    {#each [
      ["all", "All"],
      ["info", "Info"],
      ["warn", "Warn"],
      ["error", "Error"],
    ] as const as [id, label] (id)}
      <button type="button" aria-pressed={level === id} onclick={() => (level = id)}>{label}</button>
    {/each}
  </div>
  <div class="actions">
    <button
      type="button"
      class="icon"
      title={paused ? "Resume auto-refresh" : "Pause auto-refresh"}
      aria-label={paused ? "Resume auto-refresh" : "Pause auto-refresh"}
      aria-pressed={paused}
      onclick={() => (paused = !paused)}
    >
      <Icon name={paused ? "play" : "pause"} />
    </button>
    <button
      type="button"
      class="icon"
      title="Refresh now"
      aria-label="Refresh now"
      onclick={() => (refreshNonce += 1)}
    >
      <Icon name="refresh" />
    </button>
    <button
      type="button"
      class="icon"
      disabled={visible.length === 0}
      title={copied ? "Copied" : "Copy visible log lines"}
      aria-label="Copy visible log lines"
      onclick={copyVisible}
    >
      <Icon name={copied ? "check" : "copy"} />
    </button>
  </div>
</div>

{#if isFailing}<p class="note" role="status">Beacon doesn’t answer. Trying again…</p>{/if}

{#if lines}
  {#if visible.length === 0}
    <p class="note">{lines.length === 0 ? "No log entries yet." : "No matching log entries."}</p>
  {:else}
    <ol>
      {#each visible as line (line.seq)}
        <li data-level={line.level ?? "info"}>
          <time datetime={new Date(line.time).toISOString()}>
            {formatDay(line.time)}, {formatTime(line.time)}
          </time>
          {#if line.level && line.level !== "info"}<strong class="tag">{line.level}</strong>{/if}
          <span>{line.text}</span>
        </li>
      {/each}
    </ol>
  {/if}
{/if}

<style>
  .bar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 0.4rem;
    margin-bottom: 0.75rem;
  }

  input {
    flex: 1 1 11rem;
    max-width: 18rem;
    min-height: 2rem;
    padding: 0 0.6rem;
    border: 1px solid var(--line);
    border-radius: var(--radius);
    background: var(--panel);
    color: inherit;
    font: inherit;
    font-size: 0.8125rem;
  }

  .levels,
  .actions {
    display: flex;
    gap: 0.25rem;
  }

  .actions {
    margin-left: auto;
  }

  button {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    min-height: 2rem;
    padding: 0 0.6rem;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: inherit;
    font: inherit;
    font-size: 0.75rem;
    font-weight: 560;
    cursor: pointer;
  }

  button.icon {
    width: 2rem;
    padding: 0;
  }

  button.icon :global(svg) {
    width: 0.95rem;
    height: 0.95rem;
  }

  button:hover:not(:disabled) {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  button:disabled {
    opacity: 0.45;
    cursor: default;
  }

  button[aria-pressed="true"] {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
  }

  ol {
    margin: 0;
    padding: 0.5rem 0;
    border-radius: var(--radius);
    background: var(--panel);
    font-family: var(--mono);
    font-size: 0.6875rem;
    line-height: 1.9;
    list-style: none;
  }

  li {
    display: flex;
    flex-wrap: wrap;
    gap: 0 0.75rem;
    padding: 0 0.75rem;
    border-radius: 0;
  }

  li[data-level="error"] {
    background: color-mix(in oklab, var(--accent-line) 14%, transparent);
  }

  li[data-level="warn"] {
    background: color-mix(in oklab, #eab308 12%, transparent);
  }

  time {
    flex: none;
    color: var(--muted);
  }

  .tag {
    flex: none;
    font-weight: 640;
    text-transform: uppercase;
  }

  li[data-level="error"] .tag {
    color: var(--accent-line);
  }

  li[data-level="warn"] .tag {
    color: #eab308;
  }

  span {
    min-width: 0;
    overflow-wrap: anywhere;
  }
</style>
