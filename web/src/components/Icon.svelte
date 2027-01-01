<script lang="ts" module>
  /** Lines in a square of 24. */
  const paths = {
    search: "M10.5 4.5a6 6 0 1 0 0 12 6 6 0 0 0 0-12M15 15l5 5",
    back: "M14.5 5.5L8 12l6.5 6.5",
    back10: "M4 5v5h5M4.6 10a8 8 0 1 1-.4 4",
    forward10: "M20 5v5h-5M19.4 10a8 8 0 1 0 .4 4",
    older: "M17 6l-8 6 8 6zM6 6v12",
    newer: "M7 6l8 6-8 6zM18 6v12",
    move: "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
    download: "M12 4v11M7 10.5l5 5 5-5M5 20h14",
    full: "M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5",
    small: "M9 4v5H4M20 9h-5V4M15 20v-5h5M4 15h5v5",
    sound: "M11 5L6.5 9H3v6h3.5L11 19zM15 9a4 4 0 0 1 0 6M17.8 6.2a8 8 0 0 1 0 11.6",
    silent: "M11 5L6.5 9H3v6h3.5L11 19zM16 9.5l5 5M21 9.5l-5 5",
    left: "M14.5 6.5L9 12l5.5 5.5",
    right: "M9.5 6.5L15 12l-5.5 5.5",
    up: "M6.5 14.5L12 9l5.5 5.5",
    down: "M6.5 9.5L12 15l5.5-5.5",
    aim: "M4 9V6a2 2 0 0 1 2-2h3M15 4h3a2 2 0 0 1 2 2v3M20 15v3a2 2 0 0 1-2 2h-3M9 20H6a2 2 0 0 1-2-2v-3M12 9v6M9 12h6",
    refresh: "M20 11a8 8 0 0 0-14.5-4.6M4 4v5h5M4 13a8 8 0 0 0 14.5 4.6M20 20v-5h-5",
    copy: "M9 9h10a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2M5 15H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v1",
    check: "M5 12.5l4.5 4.5L19 7.5",
  } as const;
  /** Filled in. */
  const shapes = { play: "M8 5l11 7-11 7z", pause: "M7 5h3.5v14H7zM13.5 5H17v14h-3.5z" } as const;
  export type IconName = keyof typeof paths | keyof typeof shapes;
</script>

<script lang="ts">
  let { name }: { name: IconName } = $props();
</script>

<svg viewBox="0 0 24 24" aria-hidden="true">
  {#if name in shapes}
    <path class="solid" d={shapes[name as keyof typeof shapes]} />
  {:else}
    <path d={paths[name as keyof typeof paths]} />
    {#if name === "back10" || name === "forward10"}
      <text x={name === "back10" ? 12.5 : 11.5} y="15.5">10</text>
    {/if}
  {/if}
</svg>

<style>
  svg {
    width: 1.25rem;
    height: 1.25rem;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.75;
    stroke-linecap: round;
    stroke-linejoin: round;
  }

  .solid,
  text {
    fill: currentColor;
    stroke: none;
  }

  text {
    font-size: 7.5px;
    font-weight: 700;
    text-anchor: middle;
  }
</style>
