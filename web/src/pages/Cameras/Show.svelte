<script lang="ts">
  import { Link } from "@inertiajs/svelte";
  import Drag from "../../components/Drag.svelte";
  import Layout from "../../components/Layout.svelte";
  import Live from "../../components/Live.svelte";
  import SoundButton from "../../components/SoundButton.svelte";
  import type { Camera } from "../../lib/types";

  let { camera }: { camera: Camera } = $props();
</script>

<svelte:head><title>{camera.name} · Beacon</title></svelte:head>

<Layout>
  {#snippet heading()}
    <h1>{camera.name}</h1>
    <span>Live</span>
  {/snippet}
  {#snippet tools()}
    <nav>
      <Link class="button" href={`/cameras/${encodeURIComponent(camera.id)}/history`}>History</Link>
    </nav>
  {/snippet}

  <div class="picture">
    {#if camera.can_move}
      <Drag {camera}>
        {#snippet children(isTurning)}<Live {camera} isFrozen={isTurning} />{/snippet}
      </Drag>
    {:else}
      <Live {camera} />
    {/if}
    <div class="sound"><SoundButton /></div>
  </div>
</Layout>

<style>
  .picture {
    position: relative;
    /* As large as fits below the header. */
    max-width: calc((100dvh - var(--header) - 2 * var(--edge)) * 16 / 9);
    margin-inline: auto;
    overflow: hidden;
    border-radius: var(--radius);
  }

  .sound {
    position: absolute;
    right: 0.75rem;
    bottom: 0.75rem;
  }
</style>
