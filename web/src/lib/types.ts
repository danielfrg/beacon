/** `server/internal/cameras/camera.blood` */
export interface Camera {
  id: string;
  name: string;
  /** Whether it can be turned. */
  can_move: boolean;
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

/** `Event` in `server/internal/events/event.blood`: a visit of someone or something to a camera. */
export interface CameraEvent {
  id: string;
  /** The id of the camera. */
  camera: string;
  /** As the model calls it, like `person`. */
  label: string;
  /** Milliseconds since 1970. As long as it goes on, `end` moves every minute. */
  start: number;
  end: number;
  /** How sure the model was, in percent. */
  score: number;
  /** Where it was, in percent of the picture. */
  area: { left: number; top: number; right: number; bottom: number };
  has_video: boolean;
}

/** `server/internal/cameras/camera.blood`: what Beacon does with a camera now. */
export interface Switches {
  on: boolean;
  record: boolean;
  sound: boolean;
  detect: boolean;
}

/** `server/handlers/api/system.blood`. Sizes are bytes, and times milliseconds since 1970. */
export interface Status {
  now: number;
  started: number;
  /** `last_picture` is null when there was none since Beacon started. */
  cameras: { id: string; is_connected: boolean; last_picture: number | null }[];
  detector: {
    state: "off" | "starting" | "running" | "failed";
    device: string;
    /** How many it looked at. */
    pictures: number;
    /** How long it takes for one, in microseconds. */
    picture_us: number;
  };
  /** `cpu_ms` is how much of a processor each used since it started. */
  processes: { id: number; name: string; cpu_ms: number; memory: number }[];
  /** The whole computer, all processors together. */
  machine: { cpu_ms: number; cpu_busy_ms: number; memory: number; memory_free: number } | null;
  storage: {
    disk: { size: number; free: number } | null;
    cameras: { camera: string; bytes: number; event_bytes: number; oldest: number }[];
  } | null;
}

/** `vial.web.LogLine` */
export interface LogLine {
  seq: number;
  time: number;
  level: "info" | "warn" | "error";
  text: string;
}

/** `Clip` in `server/internal/recordings/recordings.blood`. Times are milliseconds since 1970. */
export interface Clip {
  file: string;
  start: number;
  end: number;
}
