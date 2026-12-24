<script lang="ts">
  import { loadFrom } from "../../lib/recordings";
  import { formatDay, formatTime } from "../../lib/time";
  import type { LogLine } from "../../lib/types";

  let lines = $state.raw<LogLine[]>();
  let isFailing = $state(false);

  $effect(() => {
    const stop = new AbortController();
    let timer: ReturnType<typeof setTimeout>;
    async function refresh() {
      try {
        lines = (await loadFrom<LogLine[]>("/api/logs", stop.signal)).reverse();
        isFailing = false;
      } catch {
        if (stop.signal.aborted) return;
        isFailing = true;
      }
      timer = setTimeout(refresh, 3000);
    }
    refresh();
    return () => {
      stop.abort();
      clearTimeout(timer);
    };
  });
</script>

<p class="note" role="status">
  {#if isFailing}
    Beacon doesn't answer. Trying again…
  {:else}
    What Beacon said since it started, newest first. Only the last 500 lines are kept.
  {/if}
</p>

{#if lines}
  <ol>
    {#each lines as line, i (lines.length - i)}
      <li>
        <time datetime={new Date(line.time).toISOString()}>
          {formatDay(line.time)}, {formatTime(line.time)}
        </time>
        <span>{line.text}</span>
      </li>
    {/each}
  </ol>
{/if}

<style>
  ol {
    margin: 0;
    padding: 0.5rem 0.75rem;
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
    gap: 0 1rem;
  }

  time {
    flex: none;
    color: var(--muted);
  }

  span {
    min-width: 0;
    overflow-wrap: anywhere;
  }
</style>
