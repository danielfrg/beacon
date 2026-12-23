/** Whether video plays with its sound. Off until someone turns it on: browsers don't start video with
 * sound on their own, so it isn't remembered after a reload either. */
let on = $state(false);

export const sound = {
  get on() {
    return on;
  },
  set on(next: boolean) {
    on = next;
  },
};
