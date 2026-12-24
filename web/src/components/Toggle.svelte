<script lang="ts">
  import { Switch, SwitchThumb } from "@ui-sdk/svelte/switch";

  let {
    label,
    checked,
    disabled = false,
    onchange,
  }: {
    label: string;
    checked: boolean;
    disabled?: boolean;
    onchange: (checked: boolean) => void;
  } = $props();
</script>

<span class="toggle">
  <Switch aria-label={label} {checked} {disabled} onCheckedChange={onchange}><SwitchThumb /></Switch>
</span>

<style>
  .toggle :global([data-slot="switch"]) {
    display: inline-flex;
    align-items: center;
    width: 2.25rem;
    height: 1.25rem;
    padding: 0.15rem;
    border: 0;
    border-radius: 1rem;
    background: color-mix(in oklab, var(--raised), var(--text) 18%);
    vertical-align: middle;
    cursor: pointer;
    transition: background 150ms;
  }

  .toggle :global([data-slot="switch"][aria-checked="true"]) {
    background: var(--accent);
  }

  .toggle :global([data-slot="switch"]:disabled) {
    opacity: 0.4;
    cursor: default;
  }

  .toggle :global([data-slot="switch-thumb"]) {
    width: 0.95rem;
    height: 0.95rem;
    border-radius: 50%;
    background: #fff;
    transition: translate 150ms;
  }

  .toggle :global([aria-checked="true"] [data-slot="switch-thumb"]) {
    translate: 1rem 0;
    background: var(--on-accent);
  }
</style>
