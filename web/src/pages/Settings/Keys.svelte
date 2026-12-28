<script lang="ts">
  import { keys as list } from "../../lib/keys";
</script>

<table>
  <tbody>
    {#each list as { keys, what } (what)}
      <tr>
        <th scope="row">{#each keys as key (key)}{#if key === "–"}–{:else}<kbd>{key}</kbd>{/if}{/each}</th>
        <td>{what}</td>
      </tr>
    {/each}
  </tbody>
</table>

<style>
  table {
    border-collapse: collapse;
    font-size: 0.875rem;
  }

  th {
    padding: 0.4rem 2rem 0.4rem 0;
    text-align: left;
    white-space: nowrap;
    color: var(--muted);
  }

  kbd {
    display: inline-block;
    min-width: 1.75rem;
    margin-right: 0.3rem;
    padding: 0.15rem 0.5rem;
    border-radius: 4px;
    background: var(--raised);
    color: var(--text);
    font: inherit;
    font-size: 0.8125rem;
    font-weight: 560;
    text-align: center;
  }

  kbd:not(:first-child) {
    margin-left: 0.3rem;
  }
</style>
