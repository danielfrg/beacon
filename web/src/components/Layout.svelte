<script lang="ts">
  import { Link, page } from "@inertiajs/svelte";
  import type { Snippet } from "svelte";
  import ThemeChoice from "./ThemeChoice.svelte";

  let {
    heading,
    tools,
    fill = false,
    children,
  }: {
    /** For pages below one of those in the menu. */
    heading?: Snippet;
    tools?: Snippet;
    /** The page is as high as the window, and goes up to its edges. */
    fill?: boolean;
    children: Snippet;
  } = $props();

  const menu = [
    ["Cameras", "/"],
    ["Events", "/events"],
    ["Settings", "/settings"],
  ] as const;
  const isCurrent = (href: string) => page.url.split("?")[0] === href;
</script>

<div class={{ fill }}>
  <header>
    <div class="start">
      <nav aria-label="Beacon">
        {#each menu as [name, href] (href)}
          <Link class="menu" {href} aria-current={isCurrent(href) ? "page" : undefined}>{name}</Link>
        {/each}
      </nav>
      {#if heading}<div class="heading">{@render heading()}</div>{/if}
    </div>
    <div class="tools">
      {@render tools?.()}
      <ThemeChoice />
    </div>
  </header>

  <main>{@render children()}</main>
</div>

<style>
  header {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 0.5rem 1.5rem;
    min-height: var(--header);
    padding: 0.5rem var(--edge);
    border-bottom: 1px solid var(--line);
  }

  .start {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 0.25rem 1rem;
  }

  .start nav {
    gap: 0.15rem;
    margin-left: -0.6rem;
  }

  .start :global(.menu) {
    padding: 0.3rem 0.6rem;
    border-radius: var(--radius);
    color: var(--muted);
    font-size: 0.875rem;
    font-weight: 560;
  }

  .start :global(.menu:hover),
  .start :global(.menu[aria-current]) {
    color: var(--text);
  }

  .start :global(.menu[aria-current]) {
    background: var(--raised);
  }

  .heading {
    display: flex;
    align-items: baseline;
    gap: 0.6rem;
  }

  .heading :global(h1) {
    font-size: 1rem;
    font-weight: 640;
  }

  .tools {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 0.5rem 0.75rem;
  }

  main {
    padding: var(--edge);
  }

  .fill {
    display: flex;
    flex-direction: column;
    height: 100dvh;
  }

  .fill main {
    flex: 1;
    min-height: 0;
    padding: 0;
  }
</style>
