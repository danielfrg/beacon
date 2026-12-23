<script lang="ts">
  import { Link } from "@inertiajs/svelte";
  import Layout from "../../components/Layout.svelte";
  import SizePicker from "../../components/SizePicker.svelte";
  import View from "../../components/View.svelte";
  import { size } from "../../lib/size.svelte";
  import type { Camera } from "../../lib/types";

  let { cameras }: { cameras: Camera[] } = $props();
</script>

<svelte:head><title>Beacon</title></svelte:head>

<Layout>
  {#snippet heading()}
    <h1>Beacon</h1>
  {/snippet}
  {#snippet tools()}
    <SizePicker bind:value={size.value} />
  {/snippet}

  {#if cameras.length === 0}
    <p class="empty">There are no cameras yet.</p>
  {:else}
    <ul data-size={size.value}>
      {#each cameras as camera (camera.id)}
        <li>
          <Link href={`/cameras/${encodeURIComponent(camera.id)}`}>
            <div class="picture"><View {camera} /></div>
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
    gap: 1.5rem 1rem;
  }

  ul[data-size="Small"] {
    --width: 17rem;
  }

  ul[data-size="Large"] {
    --width: 100%;
  }

  li :global(a) {
    display: block;
    border-radius: var(--radius);
  }

  .picture {
    overflow: hidden;
    border-radius: var(--radius);
    outline: 1px solid transparent;
    transition: outline-color 150ms;
  }

  li:hover .picture {
    outline-color: var(--mist);
  }

  h2 {
    margin-top: 0.6rem;
    font-size: 1rem;
    font-weight: 560;
  }

  .empty {
    color: var(--mist);
  }
</style>
