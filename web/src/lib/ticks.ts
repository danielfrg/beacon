import { formatDayNear, formatShortTime } from "./time";

const SECOND = 1000;
const MINUTE = 60 * SECOND;
const HOUR = 60 * MINUTE;

/** How far labels can be apart, and in how many parts the ruler divides that. */
const steps = [
  [10 * SECOND, 10],
  [30 * SECOND, 6],
  [MINUTE, 6],
  [5 * MINUTE, 5],
  [10 * MINUTE, 10],
  [15 * MINUTE, 3],
  [30 * MINUTE, 6],
  [HOUR, 6],
  [3 * HOUR, 6],
  [6 * HOUR, 6],
  [12 * HOUR, 6],
  [24 * HOUR, 6],
] as const;

export interface Tick {
  time: number;
  /** Only some have one. */
  label?: string;
  isDay: boolean;
}

/** The marks between two times, with labels that are at least `space` milliseconds apart. */
export function ticksBetween(from: number, to: number, space: number): Tick[] {
  const [step, parts] = steps.find(([step]) => step >= space) ?? steps.at(-1)!;
  const part = step / parts;
  // Hours start where they do for the user, also where time zones are half an hour apart.
  const offset = new Date(to).getTimezoneOffset() * MINUTE;
  const ticks: Tick[] = [];
  for (let time = Math.ceil((from - offset) / part) * part + offset; time < to; time += part) {
    const isLabeled = (time - offset) % step === 0;
    const isDay = (time - offset) % (24 * HOUR) === 0;
    ticks.push({ time, isDay, label: isDay ? formatDayNear(time, Date.now()) : isLabeled ? formatShortTime(time) : undefined });
  }
  return ticks;
}
