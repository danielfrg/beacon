<script lang="ts">
  import type { Snippet } from "svelte";

  let { heading, tools, children }: { heading: Snippet; tools?: Snippet; children: Snippet } =
    $props();
</script>

<header>
  <div class="heading">{@render heading()}</div>
  {@render tools?.()}
</header>

<main>{@render children()}</main>

<style>
  header {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 0.75rem 1.5rem;
    min-height: 4.75rem;
    padding: 1rem var(--edge);
  }

  .heading {
    display: flex;
    align-items: baseline;
    gap: 0.75rem;
  }

  .heading :global(h1) {
    font-size: 1.375rem;
    font-weight: 680;
    font-stretch: 112%;
    letter-spacing: -0.01em;
  }

  main {
    padding: 0 var(--edge) var(--edge);
  }
</style>
