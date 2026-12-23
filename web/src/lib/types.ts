/** `server/internal/cameras/camera.blood` */
export interface Camera {
  id: string;
  name: string;
}

/** `Motion` in `server/internal/motion/tracker.blood`. Times are milliseconds since 1970. */
export interface Motion {
  start: number;
  end: number;
}

/** `Activity` in `server/internal/motion/meter.blood`: the most that moved in ten seconds. */
export interface Activity {
  time: number;
  /** In hundredths of a percent of the picture. */
  amount: number;
}

/** `Clip` in `server/internal/recordings/recordings.blood`. Times are milliseconds since 1970. */
export interface Clip {
  file: string;
  start: number;
  end: number;
}
