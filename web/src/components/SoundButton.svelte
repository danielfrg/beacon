<script lang="ts">
  import { sound } from "../lib/sound.svelte";
</script>

<button
  type="button"
  aria-label="Sound"
  aria-pressed={sound.on}
  title={sound.on ? "Turn sound off" : "Turn sound on"}
  onclick={() => (sound.on = !sound.on)}
>
  <svg viewBox="0 0 24 24" aria-hidden="true">
    <path d="M11 5L6.5 9H3v6h3.5L11 19z" />
    <path d={sound.on ? "M15 9a4 4 0 0 1 0 6M17.8 6.2a8 8 0 0 1 0 11.6" : "M16 9.5l5 5M21 9.5l-5 5"} />
  </svg>
</button>

<style>
  button {
    display: grid;
    place-items: center;
    width: 2.25rem;
    height: 2rem;
    padding: 0;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: var(--text);
    cursor: pointer;
  }

  button:hover {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  svg {
    width: 1.3rem;
    height: 1.3rem;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.75;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
</style>
