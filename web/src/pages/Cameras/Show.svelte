<script lang="ts">
  import { Link } from "@inertiajs/svelte";
  import Layout from "../../components/Layout.svelte";
  import View from "../../components/View.svelte";
  import type { Camera } from "../../lib/types";

  let { camera }: { camera: Camera } = $props();
</script>

<svelte:head><title>{camera.name} · Beacon</title></svelte:head>

<Layout>
  {#snippet heading()}
    <h1>{camera.name}</h1>
  {/snippet}
  {#snippet tools()}
    <Link class="back" href="/">All cameras</Link>
  {/snippet}

  <div class="picture"><View {camera} /></div>
</Layout>

<style>
  .picture {
    /* As large as fits below the header. */
    max-width: calc((100dvh - 4.75rem - var(--edge)) * 16 / 9);
    margin-inline: auto;
    overflow: hidden;
    border-radius: var(--radius);
  }

  :global(a.back) {
    padding: 0.4rem 0.9rem;
    border-radius: 999px;
    background: var(--deep);
    font-size: 0.875rem;
  }

  :global(a.back:hover) {
    background: var(--swell);
  }
</style>
