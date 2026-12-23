<script lang="ts">
  import type { Snippet } from "svelte";
  import ThemeChoice from "./ThemeChoice.svelte";

  let {
    heading,
    tools,
    fill = false,
    children,
  }: {
    heading: Snippet;
    tools?: Snippet;
    /** The page is as high as the window, and goes up to its edges. */
    fill?: boolean;
    children: Snippet;
  } = $props();
</script>

<div class={{ fill }}>
  <header>
    <div class="heading">{@render heading()}</div>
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
