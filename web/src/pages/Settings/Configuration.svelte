<script lang="ts">
  import Choice from "../../components/Choice.svelte";
  import Toggle from "../../components/Toggle.svelte";
  import { theme, themes } from "../../lib/theme.svelte";
  import type { Camera, Switches } from "../../lib/types";

  let {
    cameras,
    config,
    canRecord,
    canDetect,
  }: {
    cameras: { camera: Camera; switches: Switches }[];
    config: string;
    canRecord: boolean;
    canDetect: boolean;
  } = $props();

  // svelte-ignore state_referenced_locally
  let switches = $state(Object.fromEntries(cameras.map((c) => [c.camera.id, { ...c.switches }])));
  let problem = $state("");

  const columns = $derived([
    { key: "on", name: "On", isPossible: true },
    { key: "record", name: "Record", isPossible: canRecord },
    { key: "sound", name: "Sound", isPossible: true },
    { key: "detect", name: canDetect ? "Detect" : "Motion", isPossible: canRecord },
  ] as const);

  async function change(camera: Camera, key: keyof Switches, value: boolean) {
    const before = switches[camera.id]!;
    switches[camera.id] = { ...before, [key]: value };
    problem = "";
    try {
      const response = await fetch(`/api/cameras/${encodeURIComponent(camera.id)}/switches`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(switches[camera.id]),
      });
      if (!response.ok) throw new Error(String(response.status));
      switches[camera.id] = await response.json();
    } catch {
      switches[camera.id] = before;
      problem = `${camera.name} couldn't be changed.`;
    }
  }
</script>

<section>
  <h2>Appearance</h2>
  <p class="note">Only for this browser. System is light or dark like the rest of your device.</p>
  <Choice label="Appearance" options={themes} bind:value={theme.value} />
</section>

<section>
  <h2>Cameras</h2>
  <p class="note">
    Changes work right away, and last until Beacon starts again. Then the configuration file counts.
    {#if !canRecord}
      Nothing is recorded or detected, as there is no [recordings] in it.
    {/if}
  </p>
  <p class="problem" role="alert">{problem}</p>
  <table>
    <thead>
      <tr>
        <th>Camera</th>
        {#each columns as { key, name } (key)}<th class="switch">{name}</th>{/each}
      </tr>
    </thead>
    <tbody>
      {#each cameras as { camera } (camera.id)}
        <tr>
          <th scope="row">{camera.name}</th>
          {#each columns as { key, name, isPossible } (key)}
            <td class="switch">
              <Toggle
                label={`${camera.name}: ${name}`}
                checked={switches[camera.id]![key]}
                disabled={!isPossible || (key !== "on" && !switches[camera.id]!.on)}
                onchange={(value) => change(camera, key, value)}
              />
            </td>
          {/each}
        </tr>
      {/each}
    </tbody>
  </table>
</section>

<section>
  <h2>Configuration file</h2>
  <p class="note">
    Beacon reads it when it starts, and never changes it. Passwords are left out here.
  </p>
  <pre>{config}</pre>
</section>

<style>
  .switch {
    width: 5rem;
    text-align: center;
  }

  td.switch {
    padding-block: 0.3rem;
  }

  .problem:empty {
    display: none;
  }

  .problem {
    margin-bottom: 0.5rem;
    font-size: 0.8125rem;
    font-weight: 560;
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

  @media (max-width: 40rem) {
    .switch {
      width: auto;
    }
  }
</style>
