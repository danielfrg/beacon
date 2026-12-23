<script lang="ts">
  import { theme, themes } from "../lib/theme.svelte";
  import Choice from "./Choice.svelte";

  const icons = {
    System: "M4 5h16v11H4zM9 20h6M12 16v4",
    Light:
      "M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M18.7 5.3l-1.4 1.4M6.7 17.3l-1.4 1.4",
    Dark: "M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z",
  };
</script>

<Choice label="Theme" options={themes} bind:value={theme.value}>
  {#snippet icon(option)}
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d={icons[option]} /></svg>
  {/snippet}
</Choice>

<style>
  svg {
    width: 1rem;
    height: 1rem;
    fill: none;
    stroke: currentColor;
    stroke-width: 2;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
</style>
