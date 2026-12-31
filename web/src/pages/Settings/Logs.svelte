<script lang="ts">
  import { Toggle, ToggleGroup } from "@ui-sdk/svelte/toggle";
  import Icon from "../../components/Icon.svelte";
  import { loadFrom } from "../../lib/recordings";
  import { formatDay, formatTime } from "../../lib/time";
  import type { LogLine } from "../../lib/types";

  type Level = "all" | "info" | "warn" | "error";

  const LEVELS = [
    ["all", "All"],
    ["info", "Info"],
    ["warn", "Warn"],
    ["error", "Error"],
  ] as const;

  let lines = $state.raw<LogLine[]>();
  let isFailing = $state(false);
  let paused = $state(false);
  let search = $state("");
  let level = $state<Level>("all");
  let copied = $state(false);
  let refreshNonce = $state(0);

  const counts = $derived.by(() => {
    let info = 0;
    let warn = 0;
    let error = 0;
    for (const line of lines ?? []) {
      const l = line.level ?? "info";
      if (l === "error") error += 1;
      else if (l === "warn") warn += 1;
      else info += 1;
    }
    return { all: (lines ?? []).length, info, warn, error };
  });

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

  function handleLevelChange(next: string[]) {
    const chosen = next[0];
    if (chosen === "all" || chosen === "info" || chosen === "warn" || chosen === "error") {
      level = chosen;
    }
  }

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
  <div class="levels">
    <ToggleGroup
      value={[level]}
      deselectable={false}
      aria-label="Filter by level"
      onValueChange={handleLevelChange}
    >
      {#each LEVELS as [id, label] (id)}
        <Toggle value={id}>
          <span>{label}</span>
          {#if counts[id] > 0}<span class="count">{counts[id]}</span>{/if}
        </Toggle>
      {/each}
    </ToggleGroup>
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

  .levels :global([data-slot="toggle-group"]) {
    display: inline-flex;
    gap: 2px;
    padding: 2px;
    border: 1px solid var(--line);
    border-radius: var(--radius);
    background: var(--panel);
  }

  .levels :global([data-slot="toggle"]) {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 0.35rem;
    min-height: calc(2rem - 6px);
    padding: 0 0.55rem;
    border: 0;
    border-radius: calc(var(--radius) - 2px);
    background: transparent;
    color: var(--muted);
    font: inherit;
    font-size: 0.75rem;
    font-weight: 560;
    cursor: pointer;
    transition:
      background-color 120ms,
      color 120ms;
  }

  .levels :global([data-slot="toggle"]:hover:not([data-pressed])) {
    background: var(--raised);
    color: var(--text);
  }

  .levels :global([data-slot="toggle"][data-pressed]) {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
    color: var(--text);
  }

  .count {
    font-variant-numeric: tabular-nums;
    opacity: 0.72;
  }

  .actions {
    display: flex;
    gap: 0.25rem;
    margin-left: auto;
  }

  button.icon {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 2rem;
    min-height: 2rem;
    padding: 0;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: inherit;
    font: inherit;
    cursor: pointer;
  }

  button.icon :global(svg) {
    width: 0.95rem;
    height: 0.95rem;
  }

  button.icon:hover:not(:disabled) {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  button.icon:disabled {
    opacity: 0.45;
    cursor: default;
  }

  button.icon[aria-pressed="true"] {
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
