const clock = new Intl.DateTimeFormat(undefined, { timeStyle: "medium" });
const shortClock = new Intl.DateTimeFormat(undefined, { timeStyle: "short" });
const day = new Intl.DateTimeFormat(undefined, { weekday: "short", month: "short", day: "numeric" });

/** `10:30:05 AM` */
export const formatTime = (at: number) => clock.format(at);
/** `10:30 AM` */
export const formatShortTime = (at: number) => shortClock.format(at);
/** `Tue, Jan 6` */
export const formatDay = (at: number) => day.format(at);

/** `Today`, `Yesterday` or `Tue, Jan 6` */
export function formatDayNear(at: number, now: number): string {
  if (dayOf(at) === dayOf(now)) return "Today";
  if (dayOf(at) === dayOf(new Date(now).setDate(new Date(now).getDate() - 1))) return "Yesterday";
  return formatDay(at);
}

/** `Today 10:30 AM` */
export const formatMoment = (at: number, now: number) => `${formatDayNear(at, now)} ${formatShortTime(at)}`;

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

/** `45 s`, `12 min` or `1 h 5 min` */
export function formatLength(milliseconds: number): string {
  const seconds = Math.max(1, Math.round(milliseconds / 1000));
  if (seconds < 60) return `${seconds} s`;
  if (seconds < 600 && seconds % 60) return `${Math.floor(seconds / 60)} min ${seconds % 60} s`;
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return `${minutes} min`;
  return minutes % 60 ? `${Math.floor(minutes / 60)} h ${minutes % 60} min` : `${minutes / 60} h`;
}
