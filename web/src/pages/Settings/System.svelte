<script lang="ts">
  import Meter from "../../components/Meter.svelte";
  import Toggle from "../../components/Toggle.svelte";
  import View from "../../components/View.svelte";
  import { every } from "../../lib/every";
  import { formatPercent, formatSize } from "../../lib/numbers";
  import { loadFrom } from "../../lib/recordings";
  import { dayOf, formatDay, formatLength, formatMoment, formatShortTime } from "../../lib/time";
  import type { Camera, Status, Switches } from "../../lib/types";

  let {
    cameras,
    canRecord,
    canDetect,
  }: {
    cameras: { camera: Camera; switches: Switches }[];
    canRecord: boolean;
    canDetect: boolean;
  } = $props();

  let status = $state.raw<Status>();
  /** The one before, to know how much was used since. */
  let before = $state.raw<Status>();
  let isFailing = $state(false);

  $effect(() => {
    let isFirst = true;
    async function load(signal: AbortSignal) {
      try {
        const next = await loadFrom<Status>("/api/status", signal);
        if (status) before = status;
        status = next;
        isFailing = false;
        // The second one soon, as only then it is known how much is used.
        if (isFirst) {
          isFirst = false;
          await new Promise((resolve) => setTimeout(resolve, 1000));
          if (!signal.aborted) await load(signal);
        }
      } catch (error) {
        if (!signal.aborted) isFailing = true;
        throw error;
      }
    }
    return every(3000, load);
  });

  const machine = $derived(status?.machine);
  /** How many processors the computer has. Without it, percents are of one. */
  const cores = $derived(
    machine && before?.machine && status!.now > before.now
      ? Math.max(1, Math.round((machine.cpu_ms - before.machine.cpu_ms) / (status!.now - before.now)))
      : 1,
  );
  const machineCpu = $derived(
    machine && before?.machine && machine.cpu_ms > before.machine.cpu_ms
      ? (100 * (machine.cpu_busy_ms - before.machine.cpu_busy_ms)) / (machine.cpu_ms - before.machine.cpu_ms)
      : undefined,
  );

  /** The processes with the same name together, and how much of the computer's processor they use, in percent. */
  const programs = $derived.by(() => {
    if (!status) return [];
    const programs = new Map<string, { count: number; memory: number; cpu?: number }>();
    for (const { id, name, cpu_ms, memory } of status.processes) {
      const program = programs.get(name) ?? { count: 0, memory: 0 };
      program.count += 1;
      program.memory += memory;
      if (before && status.now > before.now) {
        // One that is new used all of it since.
        const old = before.processes.find((p) => p.id === id)?.cpu_ms ?? 0;
        program.cpu = (program.cpu ?? 0) + (100 * Math.max(0, cpu_ms - old)) / (status.now - before.now) / cores;
      }
      programs.set(name, program);
    }
    return [...programs]
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([name, program]) => ({ name: program.count > 1 ? `${name} × ${program.count}` : name, ...program }));
  });
  const memory = $derived(programs.reduce((sum, p) => sum + p.memory, 0));
  const cpu = $derived(before && programs.reduce((sum, p) => sum + (p.cpu ?? 0), 0));

  const storage = $derived(status?.storage);
  const disk = $derived(storage?.disk);
  const recorded = $derived(storage?.cameras.reduce((sum, c) => sum + c.bytes, 0) ?? 0);

  const detector = $derived(status?.detector);
  /** Of the time, in percent. */
  const busy = $derived.by(() => {
    if (!status || !before || status.now <= before.now) return undefined;
    const pictures = Math.max(0, status.detector.pictures - before.detector.pictures);
    return Math.min(100, (100 * pictures * status.detector.picture_us) / 1000 / (status.now - before.now));
  });
  const STATES = { off: "Off", starting: "Starting", running: "Running", failed: "Not working" };

  const nameOf = (id: string) => cameras.find(({ camera }) => camera.id === id)?.camera.name ?? id;

  // svelte-ignore state_referenced_locally
  let switches = $state(Object.fromEntries(cameras.map((c) => [c.camera.id, { ...c.switches }])));
  let problem = $state("");

  const columns = $derived([
    { key: "on", name: "Enabled", isPossible: true },
    { key: "record", name: "Record", isPossible: canRecord },
    { key: "sound", name: "Sound", isPossible: true },
    { key: "detect", name: canDetect ? "Detect" : "Motion", isPossible: canRecord },
  ] as const);

  async function change(camera: Camera, key: keyof Switches, value: boolean) {
    const old = switches[camera.id]!;
    switches[camera.id] = { ...old, [key]: value };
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
      switches[camera.id] = old;
      problem = `${camera.name} couldn’t be changed.`;
    }
  }

  const rows = $derived(
    cameras.map(({ camera }) => {
      const now = status?.now ?? 0;
      const state = status?.cameras.find((c) => c.id === camera.id);
      const isOn = switches[camera.id]!.on;
      const last = state?.last_picture;
      let text = "";
      if (!isOn) text = "Off";
      else if (state?.is_connected) text = "Working";
      else if (last)
        text = `No picture since ${dayOf(last) === dayOf(now) ? formatShortTime(last) : formatMoment(last, now)}`;
      else if (state) text = "No picture";
      return {
        camera,
        text,
        isGone: isOn && state !== undefined && !state.is_connected,
        storage: storage?.cameras.find((c) => c.camera === camera.id),
      };
    }),
  );
</script>

{#if isFailing}<p class="note" role="status">Beacon doesn’t answer. Trying again…</p>{/if}

<section class="meters" aria-label="Computer">
  <Meter
    label="Disk"
    share={disk ? 1 - disk.free / disk.size : 0}
    text={disk ? `${formatSize(disk.size - disk.free)} of ${formatSize(disk.size)}` : "–"}
  >
    {#each storage?.cameras ?? [] as camera (camera.camera)}
      <dt>{nameOf(camera.camera)}</dt>
      <dd>{formatSize(camera.bytes)}</dd>
      <dt class="part">With events</dt>
      <dd>{formatSize(camera.event_bytes)}</dd>
    {/each}
    <dt class="sum">Recordings</dt>
    <dd class="sum">{formatSize(recorded)}</dd>
    {#if disk}
      <dt>Free</dt>
      <dd>{formatSize(disk.free)}</dd>
    {/if}
  </Meter>
  <Meter label="Processor" share={(cpu ?? 0) / 100} text={formatPercent(cpu)}>
    {#each programs as program (program.name)}
      <dt>{program.name}</dt>
      <dd>{formatPercent(program.cpu)}</dd>
    {/each}
    <dt class="sum">Together</dt>
    <dd class="sum">{formatPercent(cpu)}</dd>
    {#if machine}
      <dt>Whole computer</dt>
      <dd>{formatPercent(machineCpu)}</dd>
      <dt>Cores</dt>
      <dd>{before ? cores : "–"}</dd>
    {/if}
    {#if status}
      <dt>Running for</dt>
      <dd>{formatLength(status.now - status.started)}</dd>
    {/if}
  </Meter>
  <Meter label="Memory" share={machine ? memory / machine.memory : 0} text={status ? formatSize(memory) : "–"}>
    {#each programs as program (program.name)}
      <dt>{program.name}</dt>
      <dd>{formatSize(program.memory)}</dd>
    {/each}
    <dt class="sum">Together</dt>
    <dd class="sum">{formatSize(memory)}</dd>
    {#if machine}
      <dt>Whole computer</dt>
      <dd>{formatSize(machine.memory - machine.memory_free)} of {formatSize(machine.memory)}</dd>
    {/if}
  </Meter>
  <Meter
    label="Detector"
    share={(busy ?? 0) / 100}
    text={!detector ? "–" : detector.state === "running" ? `${formatPercent(busy)} busy` : STATES[detector.state]}
  >
    {#if detector}
      <dt>State</dt>
      <dd>{STATES[detector.state]}</dd>
      {#if detector.state !== "off"}
        <dt>Runs on</dt>
        <dd>{detector.device === "coral" ? "Coral" : "Processor"}</dd>
        <dt>Time for a picture</dt>
        <dd>{detector.pictures ? `${(detector.picture_us / 1000).toFixed(1)} ms` : "–"}</dd>
        <dt>Pictures</dt>
        <dd>{detector.pictures.toLocaleString()}</dd>
      {/if}
    {/if}
  </Meter>
</section>

<p class="problem" role="alert">{problem}</p>
<div class="scroll">
  <table>
    <thead>
      <tr>
        <th scope="col">Camera</th>
        <th scope="col">Recorded since</th>
        <th scope="col">Uses</th>
        {#each columns as { key, name } (key)}<th scope="col" class="switch">{name}</th>{/each}
      </tr>
    </thead>
    <tbody>
      {#each rows as { camera, text, isGone, storage } (camera.id)}
        <tr>
          <th scope="row">
            <div class="camera">
              <div class="picture"><View {camera} quiet /></div>
              <div>
                <strong>{camera.name}</strong>
                <span class={{ problem: isGone }}>{text}</span>
              </div>
            </div>
          </th>
          <td class="fact">{storage ? formatDay(storage.oldest) : "–"}</td>
          <td class="fact">{storage ? formatSize(storage.bytes) : "–"}</td>
          {#each columns as { key, name, isPossible } (key)}
            <td class="switch" data-name={name}>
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
</div>

<style>
  .meters {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(min(12.5rem, 100%), 1fr));
    gap: 0.5rem 0.75rem;
    /* Their text is in line with the table, the space around it isn't. */
    margin: 0 -0.6rem 1.75rem;
  }

  .part {
    padding-left: 0.75rem;
  }

  .problem {
    margin-bottom: 0.5rem;
    font-size: 0.875rem;
    font-weight: 560;
  }

  .problem:empty {
    display: none;
  }

  .scroll {
    overflow-x: auto;
  }

  table {
    width: 100%;
    min-width: 42rem;
    border-collapse: collapse;
    font-size: 0.875rem;
    font-variant-numeric: tabular-nums;
  }

  th,
  td {
    padding: 0.5rem 0.75rem 0.5rem 0;
    border-bottom: 1px solid var(--line);
    text-align: left;
    font-weight: 400;
  }

  thead th {
    padding-top: 0;
    color: var(--muted);
    font-size: 0.8125rem;
  }

  .switch {
    width: 5.5rem;
    padding-right: 0;
    text-align: center;
  }

  .camera {
    display: flex;
    align-items: center;
    gap: 0.75rem;
  }

  .camera > :last-child {
    display: grid;
  }

  .picture {
    flex: none;
    overflow: hidden;
    width: 5rem;
    border-radius: 4px;
  }

  strong {
    font-weight: 640;
  }

  .camera span {
    color: var(--muted);
    font-size: 0.8125rem;
  }

  .camera .problem {
    margin: 0;
    color: var(--accent-line);
  }

  /* On phones the switches are below the camera, and how much it uses is with the disk. */
  @media (max-width: 52rem) {
    table {
      min-width: 0;
    }

    thead,
    .fact {
      display: none;
    }

    tr {
      display: grid;
      grid-template-columns: repeat(4, 1fr);
      padding: 0.75rem 0;
      border-bottom: 1px solid var(--line);
    }

    th,
    td {
      border: 0;
    }

    tbody th {
      grid-column: 1 / -1;
    }

    .switch {
      width: auto;
    }

    .switch::before {
      content: attr(data-name);
      display: block;
      margin-bottom: 0.25rem;
      color: var(--muted);
      font-size: 0.8125rem;
    }
  }
</style>
