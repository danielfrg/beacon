import { nameOf, pageOf, timelineOf } from "./events";
import { formatMoment, formatShortTime } from "./time";
import type { Camera, CameraEvent } from "./types";

/** Somewhere to go. */
export interface Place {
  name: string;
  /** What is there, or when. */
  about: string;
  href: string;
}

const pages: Place[] = [
  { name: "Cameras", about: "Page", href: "/" },
  { name: "Events", about: "Page", href: "/events" },
  { name: "System", about: "Settings", href: "/settings" },
  { name: "Logs", about: "Settings", href: "/settings#logs" },
  { name: "Configuration file", about: "Settings", href: "/settings#configuration" },
  { name: "Appearance", about: "Settings", href: "/settings#appearance" },
  { name: "Keys", about: "Settings", href: "/settings#keys" },
];

const DAYS = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"];
const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
/** Words that say nothing: "person at the driveway". */
const FILLERS = new Set(["at", "the", "in", "on", "a", "an", "by", "of", "last"]);
const HOUR = 60 * 60 * 1000;

/** Where `text` can lead to: a page, a camera, a time, both, or who was there. `current` is the camera
 * that is shown now. */
export function placesFor(
  text: string,
  cameras: Camera[],
  events: CameraEvent[],
  now: number,
  current?: string,
): Place[] {
  const query = readTimes(text.toLowerCase(), now);
  const words = query.rest.split(/[\s,]+/).filter((word) => word && !FILLERS.has(word));
  const matches = (name: string) => words.every((word) => name.toLowerCase().includes(word));
  const named = cameras.filter((camera) => matches(camera.name));
  const nameOfCamera = new Map(cameras.map((camera) => [camera.id, camera.name]));

  const visits = () =>
    events
      .filter((event) => nameOfCamera.has(event.camera))
      .filter((event) => matches(`${event.label} ${nameOfCamera.get(event.camera)}`))
      .sort((a, b) => b.start - a.start);
  const visitPlace = (event: CameraEvent): Place => ({
    name: `${nameOf(event)} at ${nameOfCamera.get(event.camera)}`,
    about: formatMoment(event.start, now),
    href: timelineOf(event),
  });

  if (query.times.length > 0) {
    // Without a name, it is most likely about the camera that is shown.
    const places = [...named].sort((a, b) => Number(b.id === current) - Number(a.id === current));
    const moments = places.flatMap((camera) =>
      query.times.map((time) => ({
        name: `${camera.name}, ${lower(formatMoment(time, now))}`,
        about: "Timeline",
        href: pageOf(camera, time),
      })),
    );
    const near = words.length === 0 ? [] : visits().filter((event) =>
      query.times.some((time) => Math.abs(event.start - time) < HOUR / 2),
    );
    return [...moments.slice(0, 8), ...near.slice(0, 5).map(visitPlace)];
  }

  const live = named.map((camera) => ({ name: camera.name, about: "Live", href: pageOf(camera) }));
  const found = pages.filter((page) => matches(`${page.name} ${page.about}`));
  if (words.length === 0) return [...live, ...found];
  return [...live, ...found, ...visits().slice(0, 6).map(visitPlace)];
}

const lower = (text: string) => text.replace(/^(Today|Yesterday)/, (word) => word.toLowerCase());

/** The times `text` can mean, all in the past, and what else it says. */
function readTimes(text: string, now: number): { times: number[]; rest: string } {
  let rest = text;
  const take = (pattern: RegExp) => {
    const found = rest.match(pattern);
    if (found) rest = rest.replace(found[0], " ");
    return found;
  };

  let days: Date[] | undefined;
  const midnight = (ago = 0) => {
    const day = new Date(now);
    day.setHours(0, 0, 0, 0);
    day.setDate(day.getDate() - ago);
    return day;
  };
  /** The last time it was that day. */
  const past = (year: number | undefined, month: number, date: number) => {
    const day = new Date(year ?? midnight().getFullYear(), month, date);
    if (year === undefined && day.getTime() > now) day.setFullYear(day.getFullYear() - 1);
    return [day];
  };
  const month = `(${MONTHS.join("|")})[a-z]*`;
  let found: RegExpMatchArray | null;
  if (take(/\btoday\b/)) days = [midnight()];
  else if (take(/\byesterday\b/)) days = [midnight(1)];
  else if ((found = take(/\b(\d{4})-(\d{1,2})-(\d{1,2})\b/)))
    days = past(Number(found[1]), Number(found[2]) - 1, Number(found[3]));
  else if ((found = take(new RegExp(`\\b${month}\\.? (\\d{1,2})\\b(?!:)`))))
    days = past(undefined, MONTHS.indexOf(found[1]!), Number(found[2]));
  else if ((found = take(new RegExp(`\\b(\\d{1,2})\\.? ${month}\\b`))))
    days = past(undefined, MONTHS.indexOf(found[2]!), Number(found[1]));
  else if ((found = take(/\b(sun|mon|tue|wed|thu|fri|sat)(day|sday|nesday|rsday|urday|s|rs|r)?\b/))) {
    const wanted = DAYS.findIndex((day) => day.startsWith(found![1]!));
    days = [midnight((midnight().getDay() - wanted + 7) % 7 || 7)];
  }

  const clock =
    take(/\b(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(am|pm)?(?![\d:])/) ?? take(/\b(\d{1,2})()()\s*(am|pm)\b/);
  if (!clock) {
    if (!days) return { times: [], rest: text };
    // The same time on that day.
    const time = new Date(now);
    return {
      times: days
        .map((day) => new Date(day).setHours(time.getHours(), time.getMinutes(), 0, 0))
        .filter((time) => time <= now),
      rest,
    };
  }

  const [hour, minute, second] = [Number(clock[1]), Number(clock[2] || 0), Number(clock[3] || 0)];
  const half = clock[4];
  if (hour > 23 || minute > 59 || second > 59) return { times: [], rest };
  let hours = [hour];
  if (half) hours = [(hour % 12) + (half === "pm" ? 12 : 0)];
  // "8:12" can be in the evening too, for those who say it like that.
  else if (hour >= 1 && hour <= 12 && !/^0/.test(clock[1]!) && usesHalves()) hours = [hour % 12, (hour % 12) + 12];
  const times = (days ?? [midnight(), midnight(1), midnight(2)])
    .flatMap((day) => hours.map((hour) => new Date(day).setHours(hour, minute, second, 0)))
    .filter((time) => time <= now);
  return { times: days ? times : times.slice(0, 2 * hours.length), rest };
}

/** Whether the user's clock says AM and PM. */
const usesHalves = () => /[ap]\.?m/i.test(formatShortTime(0));
