<script lang="ts">
  // How much of something is used.
  import { Meter, MeterIndicator, MeterLabel, MeterTrack, MeterValue } from "@ui-sdk/svelte/meter";

  /** `share` is from 0 to 1. */
  let { label, share, text }: { label: string; share: number; text: string } = $props();
</script>

<div class="meter">
  <Meter value={Math.round(share * 100)} aria-valuetext={text}>
    <MeterLabel>{label}</MeterLabel>
    <MeterValue>{text}</MeterValue>
    <MeterTrack><MeterIndicator /></MeterTrack>
  </Meter>
</div>

<style>
  .meter :global([data-slot="meter"]) {
    display: grid;
    grid-template-columns: 1fr auto;
    gap: 0.35rem 1rem;
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  .meter :global([data-slot="meter-value"]) {
    color: var(--muted);
  }

  .meter :global([data-slot="meter-track"]) {
    grid-column: 1 / -1;
    overflow: hidden;
    height: 0.4rem;
    border-radius: 0.2rem;
    background: var(--raised);
  }

  .meter :global([data-slot="meter-indicator"]) {
    height: 100%;
    background: var(--text);
  }
</style>
