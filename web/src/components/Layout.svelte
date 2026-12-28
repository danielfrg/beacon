<script lang="ts">
  import { Link, page } from "@inertiajs/svelte";
  import type { Snippet } from "svelte";

  let {
    heading,
    tools,
    fill = false,
    children,
  }: {
    /** In the middle, for pages below one of those in the menu. */
    heading?: Snippet;
    /** What changes the page, on the right. */
    tools?: Snippet;
    /** The page is as high as the window, and goes up to its edges. */
    fill?: boolean;
    children: Snippet;
  } = $props();

  const menu = [
    ["Cameras", "/"],
    ["Events", "/events"],
  ] as const;
  const path = $derived(page.url.split("?")[0]!);
  /** A camera's own pages belong to the cameras. */
  const isCurrent = (href: string) => path === href || (href === "/" && path.startsWith("/cameras/"));
</script>

<div class={{ fill }}>
  <header>
    <nav aria-label="Beacon">
      {#each menu as [name, href] (href)}
        <Link class="menu" {href} aria-current={isCurrent(href) ? "page" : undefined}>{name}</Link>
      {/each}
    </nav>
    {#if heading}<div class="heading">{@render heading()}</div>{/if}
    <div class="end">
      {#if tools}<div class="tools">{@render tools()}</div>{/if}
      <Link
        class="menu settings"
        href="/settings"
        aria-label="Settings"
        title="Settings"
        aria-current={isCurrent("/settings") ? "page" : undefined}
      >
        <svg viewBox="0 0 24 24" aria-hidden="true">
          <path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z" />
          <circle cx="12" cy="12" r="3" />
        </svg>
      </Link>
    </div>
  </header>

  <main>{@render children()}</main>
</div>

<style>
  /* The sides are as wide as each other, so that the heading is in the middle of the page. */
  header {
    display: grid;
    grid-template-columns: 1fr auto 1fr;
    align-items: center;
    gap: 0.5rem 1rem;
    min-height: var(--header);
    padding: 0.5rem var(--edge);
    border-bottom: 1px solid var(--line);
  }

  nav {
    gap: 0.15rem;
    margin-left: -0.6rem;
  }

  header :global(.menu) {
    padding: 0.3rem 0.6rem;
    border-radius: var(--radius);
    color: var(--muted);
    font-size: 0.875rem;
    font-weight: 560;
  }

  header :global(.menu:hover),
  header :global(.menu[aria-current]) {
    color: var(--text);
  }

  header :global(.menu[aria-current]) {
    background: var(--raised);
  }

  header :global(.settings) {
    display: grid;
    place-items: center;
    width: 2rem;
    height: 1.8rem;
    padding: 0;
  }

  svg {
    width: 1.15rem;
    height: 1.15rem;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.75;
    stroke-linecap: round;
    stroke-linejoin: round;
  }

  .heading {
    grid-column: 2;
    display: flex;
    align-items: baseline;
    gap: 0.5rem;
  }

  .heading :global(h1) {
    font-size: 1rem;
    font-weight: 640;
  }

  .heading :global(span) {
    color: var(--muted);
    font-size: 0.875rem;
  }

  .end {
    grid-column: 3;
    display: flex;
    align-items: center;
    justify-content: flex-end;
    gap: 0.75rem;
  }

  .tools {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: flex-end;
    gap: 0.5rem 0.75rem;
  }

  /* On a phone: the menu and the settings on top, and what belongs to the page below. */
  @media (max-width: 40rem) {
    header {
      grid-template-columns: 1fr auto;
    }

    .end {
      display: contents;
    }

    header :global(.settings) {
      grid-area: 1 / 2;
    }

    .heading {
      grid-area: 2 / 1;
    }

    .tools {
      grid-row: 2;
      grid-column: 2;
    }

    header:not(:has(.heading)) .tools {
      grid-column: 1 / -1;
      justify-content: flex-start;
    }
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
