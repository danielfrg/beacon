/** `512 kB`, `48 MB` or `1.5 GB` */
export function formatSize(bytes: number): string {
  if (bytes < 1e6) return `${Math.round(bytes / 1e3)} kB`;
  if (bytes < 1e9) return `${Math.round(bytes / 1e6)} MB`;
  return `${(bytes / 1e9).toFixed(bytes < 1e11 ? 1 : 0)} GB`;
}

/** `2.5%`, or a line as long as it isn't known. */
export const formatPercent = (percent: number | undefined) =>
  percent === undefined ? "–" : `${percent.toFixed(percent < 10 ? 1 : 0)}%`;
