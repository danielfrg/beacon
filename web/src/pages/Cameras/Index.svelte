<script lang="ts">
  import { Link } from "@inertiajs/svelte";
  import Choice from "../../components/Choice.svelte";
  import Layout from "../../components/Layout.svelte";
  import View from "../../components/View.svelte";
  import { size, sizes } from "../../lib/size.svelte";
  import type { Camera } from "../../lib/types";

  let { cameras }: { cameras: Camera[] } = $props();
</script>

<svelte:head><title>Beacon</title></svelte:head>

<Layout>
  {#snippet heading()}
    <h1>Beacon</h1>
  {/snippet}
  {#snippet tools()}
    <Choice label="Picture size" options={sizes} bind:value={size.value} />
  {/snippet}

  {#if cameras.length === 0}
    <p class="empty">There are no cameras yet.</p>
  {:else}
    <ul data-size={size.value}>
      {#each cameras as camera (camera.id)}
        <li>
          <Link href={`/cameras/${encodeURIComponent(camera.id)}`}>
            <View {camera} />
            <h2>{camera.name}</h2>
          </Link>
        </li>
      {/each}
    </ul>
  {/if}
</Layout>

<style>
  ul {
    --width: 26rem;
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(var(--width), 100%), 1fr));
    gap: 0.5rem;
  }

  ul[data-size="Small"] {
    --width: 17rem;
  }

  ul[data-size="Large"] {
    --width: 100%;
  }

  li :global(a) {
    position: relative;
    display: block;
    overflow: hidden;
    border-radius: var(--radius);
  }

  li :global(a:hover) {
    outline: 1px solid var(--muted);
  }

  /* On the picture, so it is the same in light and dark. */
  h2 {
    position: absolute;
    top: 0.5rem;
    left: 0.5rem;
    padding: 0.2rem 0.55rem;
    border-radius: 4px;
    background: rgb(20 20 20 / 75%);
    color: #f5f5f5;
    font-size: 0.8125rem;
    font-weight: 560;
  }

  .empty {
    color: var(--muted);
  }
</style>
