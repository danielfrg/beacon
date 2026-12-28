<script lang="ts">
  // The day that is shown, and a calendar to choose another one. Days without recordings are dimmed.
  import {
    Calendar,
    CalendarDay,
    CalendarGrid,
    CalendarHeading,
    CalendarNext,
    CalendarPrevious,
    CalendarWeekday,
    CalendarWeekdays,
    CalendarWeeks,
  } from "@ui-sdk/svelte/calendar";
  import { Popover, PopoverContent, PopoverTrigger } from "@ui-sdk/svelte/popover";
  import { dayOf, formatDay } from "../lib/time";

  let {
    at,
    now,
    days,
    onchoose,
  }: {
    at: number;
    now: number;
    /** Those with recordings, like `2026-01-31`, oldest first. There is at least one. */
    days: string[];
    onchoose: (day: string) => void;
  } = $props();

  let open = $state(false);
  const today = $derived(dayOf(now));

  function choose(day: string) {
    open = false;
    onchoose(day);
  }
</script>

<div class="day">
  <Popover bind:open>
    <PopoverTrigger aria-label={`Day: ${formatDay(at)}`}>
      <span>{formatDay(at)}</span>
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 10l5 5 5-5" /></svg>
    </PopoverTrigger>
    <PopoverContent
      class="days"
      presentation="popover"
      align="start"
      sideOffset={6}
      initialFocus={'[data-slot="calendar-day"][tabindex="0"]'}
      aria-label="Day"
    >
      <Calendar
        value={dayOf(at)}
        {today}
        min={days[0]}
        max={today}
        unavailable={(day: string) => !days.includes(day)}
        onValueChange={(day) => {
          if (typeof day === "string") choose(day);
        }}
      >
        <div class="month">
          <CalendarPrevious aria-label="Month before">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 6l-6 6 6 6" /></svg>
          </CalendarPrevious>
          <CalendarHeading />
          <CalendarNext aria-label="Month after">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 6l6 6-6 6" /></svg>
          </CalendarNext>
        </div>
        <CalendarGrid>
          <CalendarWeekdays>
            {#snippet children(index)}<CalendarWeekday {index} />{/snippet}
          </CalendarWeekdays>
          <CalendarWeeks>
            {#snippet children(cell)}<CalendarDay value={cell.date} />{/snippet}
          </CalendarWeeks>
        </CalendarGrid>
      </Calendar>
      <button
        type="button"
        class="button"
        disabled={!days.includes(today)}
        onclick={() => choose(today)}
      >
        Today
      </button>
    </PopoverContent>
  </Popover>
</div>

<style>
  .day {
    border-bottom: 1px solid var(--line);
  }

  .day :global([data-slot="popover-trigger"]) {
    display: flex;
    align-items: center;
    justify-content: space-between;
    width: 100%;
    padding: 0.5rem 0.6rem 0.5rem 0.75rem;
    border: 0;
    background: none;
    color: inherit;
    font: inherit;
    font-size: 0.8125rem;
    font-weight: 560;
    cursor: pointer;
  }

  .day :global([data-slot="popover-trigger"]:is(:hover, [data-open])) {
    background: var(--raised);
  }

  .day :global([data-slot="popover-trigger"]:focus-visible) {
    outline-offset: -2px;
  }

  svg {
    width: 1rem;
    height: 1rem;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.75;
    stroke-linecap: round;
    stroke-linejoin: round;
  }

  /* It is drawn at the end of the page, above everything. */
  :global(.days) {
    z-index: 10;
    padding: 0.75rem;
    border: 1px solid var(--line);
    border-radius: calc(var(--radius) + 4px);
    background: var(--panel);
    box-shadow: 0 12px 32px rgb(0 0 0 / 30%);
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
    outline: none;
  }

  .month {
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 0.5rem;
  }

  .month :global([data-slot="calendar-heading"]) {
    font-size: 0.875rem;
    font-weight: 640;
  }

  .month :global(button) {
    display: grid;
    place-items: center;
    width: 2rem;
    height: 2rem;
    padding: 0;
    border: 0;
    border-radius: var(--radius);
    background: none;
    color: var(--text);
    cursor: pointer;
  }

  .month :global(button:hover:not([data-disabled])) {
    background: var(--raised);
  }

  .month :global(button[data-disabled]) {
    color: var(--muted);
    opacity: 0.4;
    cursor: default;
  }

  :global(.days table) {
    border-spacing: 2px;
  }

  :global(.days th) {
    padding: 0.25rem 0;
    color: var(--muted);
    font-size: 0.75rem;
    font-weight: 560;
  }

  :global(.days [data-slot="calendar-day"]) {
    width: 2.1rem;
    height: 2.1rem;
    padding: 0;
    border-radius: var(--radius);
    font-weight: 560;
    text-align: center;
    cursor: pointer;
  }

  :global(.days [data-slot="calendar-day"]:hover) {
    background: var(--raised);
  }

  :global(.days [data-slot="calendar-day"][data-today]) {
    box-shadow: inset 0 0 0 1px var(--muted);
  }

  :global(.days [data-slot="calendar-day"]:is([data-disabled], [data-unavailable])) {
    background: none;
    color: var(--muted);
    font-weight: 400;
    opacity: 0.5;
    cursor: default;
  }

  :global(.days [data-slot="calendar-day"][data-outside]) {
    visibility: hidden;
  }

  :global(.days [data-slot="calendar-day"][data-selected]) {
    background: var(--accent);
    box-shadow: none;
    color: var(--on-accent);
    font-weight: 640;
    opacity: 1;
  }

  .button {
    width: 100%;
    margin-top: 0.5rem;
  }

  .button:disabled {
    opacity: 0.5;
    cursor: default;
  }
</style>
