<script lang="ts">
  import { Tabs, TabsList, TabsPanel, TabsTab } from "@ui-sdk/svelte/tabs";
  import Layout from "../../components/Layout.svelte";
  import type { Camera, Switches } from "../../lib/types";
  import Configuration from "./Configuration.svelte";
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
</script>

<svelte:head><title>Settings · Beacon</title></svelte:head>

<Layout>
  <div class="settings">
    <Tabs defaultValue="system">
      <TabsList aria-label="Settings">
        <TabsTab value="system">System</TabsTab>
        <TabsTab value="logs">Logs</TabsTab>
        <TabsTab value="configuration">Configuration</TabsTab>
      </TabsList>
      <TabsPanel value="system"><System cameras={cameras.map((c) => c.camera)} /></TabsPanel>
      <TabsPanel value="logs"><Logs /></TabsPanel>
      <TabsPanel value="configuration">
        <Configuration {cameras} {config} canRecord={can_record} canDetect={can_detect} />
      </TabsPanel>
    </Tabs>
  </div>
</Layout>

<style>
  .settings {
    max-width: 60rem;
    margin-inline: auto;
  }

  .settings :global([data-slot="tabs-list"]) {
    display: flex;
    gap: 1.25rem;
    margin-bottom: 1rem;
    border-bottom: 1px solid var(--line);
  }

  .settings :global([data-slot="tabs-tab"]) {
    margin-bottom: -1px;
    padding: 0.5rem 0;
    border: 0;
    border-bottom: 2px solid transparent;
    background: none;
    color: var(--muted);
    font: inherit;
    font-size: 0.875rem;
    font-weight: 560;
    cursor: pointer;
  }

  .settings :global([data-slot="tabs-tab"]:hover) {
    color: var(--text);
  }

  .settings :global([data-slot="tabs-tab"][aria-selected="true"]) {
    border-color: var(--accent-line);
    color: var(--text);
  }

  .settings :global(section) {
    margin-bottom: 1.75rem;
  }

  .settings :global(h2) {
    margin-bottom: 0.5rem;
    font-size: 0.875rem;
    font-weight: 640;
  }

  .settings :global(.note) {
    max-width: 40rem;
    margin-bottom: 0.75rem;
    color: var(--muted);
    font-size: 0.8125rem;
  }

  .settings :global(table) {
    width: 100%;
    border-collapse: collapse;
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  .settings :global(:is(th, td)) {
    padding: 0.45rem 0.75rem 0.45rem 0;
    border-bottom: 1px solid var(--line);
    text-align: left;
    font-weight: inherit;
  }

  .settings :global(thead th) {
    color: var(--muted);
  }

  .settings :global(tbody th) {
    font-weight: 560;
  }

  .settings :global(tfoot :is(th, td)) {
    border-bottom: 0;
  }

  .settings :global(tfoot :is(th, .number)) {
    font-weight: 640;
  }

  .settings :global(:is(th, td).number) {
    padding-right: 0;
    text-align: right;
  }
</style>
