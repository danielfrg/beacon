<script lang="ts">
  import { page, router } from "@inertiajs/svelte";
  import { Tabs, TabsList, TabsPanel, TabsTab } from "@ui-sdk/svelte/tabs";
  import Choice from "../../components/Choice.svelte";
  import Layout from "../../components/Layout.svelte";
  import { theme, themes } from "../../lib/theme.svelte";
  import type { Camera, Switches } from "../../lib/types";
  import Keys from "./Keys.svelte";
  import Logs from "./Logs.svelte";
  import System from "./System.svelte";

  let {
    cameras,
    config,
    can_record,
    can_detect,
  }: {
    cameras: { camera: Camera; switches: Switches }[];
    config: string;
    can_record: boolean;
    can_detect: boolean;
  } = $props();

  const tabs = [
    ["system", "System"],
    ["logs", "Logs"],
    ["configuration", "Configuration file"],
    ["appearance", "Appearance"],
    ["keys", "Keys"],
  ] as const;

  /** It is in the address, so that there can be links to it. */
  const tab = $derived.by(() => {
    const hash = page.url.split("#")[1];
    return tabs.find(([id]) => id === hash)?.[0] ?? "system";
  });

  function choose(id: unknown) {
    router.replace({ url: id === "system" ? "/settings" : `/settings#${id}`, preserveState: true, preserveScroll: true });
  }
</script>

<svelte:head><title>Settings · Beacon</title></svelte:head>

<Layout>
  <div class="settings">
    <Tabs value={tab} onValueChange={choose}>
      <TabsList aria-label="Settings">
        {#each tabs as [id, name] (id)}<TabsTab value={id}>{name}</TabsTab>{/each}
      </TabsList>
      <TabsPanel value="system"><System {cameras} canRecord={can_record} canDetect={can_detect} /></TabsPanel>
      <TabsPanel value="logs"><Logs /></TabsPanel>
      <TabsPanel value="configuration"><pre>{config}</pre></TabsPanel>
      <TabsPanel value="appearance">
        <Choice label="Appearance" options={themes} bind:value={theme.value} />
      </TabsPanel>
      <TabsPanel value="keys"><Keys /></TabsPanel>
    </Tabs>
  </div>
</Layout>

<style>
  .settings {
    max-width: 62.5rem;
    margin: 0.75rem auto 2rem;
  }

  .settings :global([data-slot="tabs-list"]) {
    display: flex;
    flex-wrap: wrap;
    gap: 0.4rem;
    margin-bottom: 1.5rem;
  }

  .settings :global([data-slot="tabs-tab"]) {
    min-height: 2rem;
    padding: 0 0.75rem;
    border: 0;
    border-radius: var(--radius);
    background: var(--raised);
    color: inherit;
    font: inherit;
    font-size: 0.8125rem;
    font-weight: 560;
    cursor: pointer;
  }

  .settings :global([data-slot="tabs-tab"]:hover) {
    background: color-mix(in oklab, var(--raised), var(--text) 10%);
  }

  .settings :global([data-slot="tabs-tab"][aria-selected="true"]) {
    background: var(--accent-tint);
    box-shadow: inset 0 0 0 1px var(--accent-line);
  }

  .settings :global(.note) {
    margin-bottom: 0.75rem;
    color: var(--muted);
    font-size: 0.8125rem;
  }

  pre {
    overflow-x: auto;
    margin: 0;
    padding: 0.75rem;
    border-radius: var(--radius);
    background: var(--panel);
    font-family: var(--mono);
    font-size: 0.6875rem;
    line-height: 1.8;
  }

  @media (max-width: 52rem) {
    .settings :global([data-slot="tabs-tab"]) {
      min-height: 2.5rem;
    }
  }
</style>
