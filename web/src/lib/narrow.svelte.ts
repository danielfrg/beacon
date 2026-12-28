/** Whether there is only room for one thing next to another, like on a phone. The same width as in the styles. */
import { MediaQuery } from "svelte/reactivity";

export const narrow = new MediaQuery("max-width: 52rem");
