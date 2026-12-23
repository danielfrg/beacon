const clock = new Intl.DateTimeFormat(undefined, { timeStyle: "medium" });
const shortClock = new Intl.DateTimeFormat(undefined, { timeStyle: "short" });
const day = new Intl.DateTimeFormat(undefined, { weekday: "short", month: "short", day: "numeric" });

/** `10:30:05 AM` */
export const formatTime = (at: number) => clock.format(at);
/** `10:30 AM` */
export const formatShortTime = (at: number) => shortClock.format(at);
/** `Tue, Jan 6` */
export const formatDay = (at: number) => day.format(at);

/** The day of `at` where the user is, as date inputs want it: `2026-01-06`. */
export function dayOf(at: number): string {
  const date = new Date(at);
  const two = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;
}

/** The time of `at`, on the day of a date input. */
export function onDay(at: number, day: string): number {
  const [year, month, date] = day.split("-").map(Number);
  return new Date(at).setFullYear(year!, month! - 1, date);
}
