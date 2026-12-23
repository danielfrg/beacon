import "@fontsource-variable/archivo/wdth.css";
import "./app.css";
import { createInertiaApp, type ResolvedComponent } from "@inertiajs/svelte";

const pages = import.meta.glob<ResolvedComponent>("./pages/**/*.svelte", { eager: true });

void createInertiaApp({
  // The server names a page, "Cameras/Index", and this finds its component.
  resolve: (name) => {
    const page = pages[`./pages/${name}.svelte`];
    if (!page) throw new Error(`There is no page ${name}`);
    return page;
  },
  progress: { color: "var(--lamp)" },
});
