<script lang="ts">
  // Says that there is no picture, over the last one there was. That one gets the class `gone`.
  import { formatDayNear, formatShortTime } from "../lib/time";

  /** `brief` only says that there is none, for where it is small. */
  let { since, brief = false }: { since?: number; brief?: boolean } = $props();

  /** Only when it wasn't today. */
  const day = $derived.by(() => {
    const day = since === undefined ? "Today" : formatDayNear(since, Date.now());
    return day === "Today" ? "" : `${day === "Yesterday" ? "yesterday" : day}, `;
  });
</script>

<p role="status">
  <strong>No picture</strong>
  {#if since !== undefined && !brief}
    <span>
      Last one from {day}{formatShortTime(since)}
    </span>
  {/if}
</p>

<style>
  p {
    position: absolute;
    inset: 0;
    display: grid;
    place-content: center;
    container-type: size;
    text-align: center;
    pointer-events: none;
    /* On a dimmed picture, so the same in light and dark. */
    background: rgb(11 11 11 / 20%);
    color: #f5f5f5;
  }

  strong {
    font-size: clamp(0.8125rem, 4.5cqw, 2rem);
    font-weight: 640;
    line-height: 1.3;
  }

  span {
    font-size: clamp(0.75rem, 2.6cqw, 1.125rem);
  }

  /* Too small for more. */
  @container (max-width: 7rem) {
    span {
      display: none;
    }
  }
</style>
