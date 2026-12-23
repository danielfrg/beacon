/** `server/internal/cameras/camera.blood` */
export interface Camera {
  id: string;
  name: string;
}

/** `Clip` in `server/internal/recordings/recordings.blood`. Times are milliseconds since 1970. */
export interface Clip {
  file: string;
  start: number;
  end: number;
}
