/** Whether events are shown with a box around where the detector saw them best. Lasts until the page is
 * loaded again. */
let on = $state(true);

export const box = {
  get on() {
    return on;
  },
  set on(next: boolean) {
    on = next;
  },
};
