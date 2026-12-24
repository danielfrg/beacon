<script lang="ts">
  import Meter from "../../components/Meter.svelte";
  import { formatPercent, formatSize } from "../../lib/numbers";
  import { loadFrom } from "../../lib/recordings";
  import { formatDay, formatLength, formatShortTime } from "../../lib/time";
  import type { Camera, Status } from "../../lib/types";

  let { cameras }: { cameras: Camera[] } = $props();

  let status = $state.raw<Status>();
  /** The one before, to know how much was used since. */
  let before = $state.raw<Status>();
  let isFailing = $state(false);

  $effect(() => {
    const stop = new AbortController();
    let timer: ReturnType<typeof setTimeout>;
    async function refresh() {
      try {
        const next = await loadFrom<Status>("/api/status", stop.signal);
        before = status;
        status = next;
        isFailing = false;
      } catch {
        if (stop.signal.aborted) return;
        isFailing = true;
      }
      timer = setTimeout(refresh, before ? 3000 : 1000);
    }
    refresh();
    return () => {
      stop.abort();
      clearTimeout(timer);
    };
  });

  const PURPOSE: Record<string, string> = {
    beacon: "The server",
    ffmpeg: "Reads the cameras' video",
    detector: "Finds out what moves",
  };

  /** The processes with the same name together, and how much of a processor they use, in percent. */
  const programs = $derived.by(() => {
    if (!status) return [];
    const programs = new Map<string, { count: number; memory: number; cpu?: number }>();
    for (const { id, name, cpu_ms, memory } of status.processes) {
      const program = programs.get(name) ?? { count: 0, memory: 0 };
      program.count += 1;
      program.memory += memory;
      if (before) {
        // One that is new used all of it since.
        const old = before.processes.find((p) => p.id === id)?.cpu_ms ?? 0;
        const share = (100 * Math.max(0, cpu_ms - old)) / (status.now - before.now);
        program.cpu = (program.cpu ?? 0) + share;
      }
      programs.set(name, program);
    }
    return [...programs].sort(([a], [b]) => a.localeCompare(b));
  });
  const memory = $derived(programs.reduce((sum, [, p]) => sum + p.memory, 0));
  const cpu = $derived(before && programs.reduce((sum, [, p]) => sum + (p.cpu ?? 0), 0));

  const machine = $derived(status?.machine);
  const machineCpu = $derived(
    machine && before?.machine && machine.cpu_ms > before.machine.cpu_ms
      ? (100 * (machine.cpu_busy_ms - before.machine.cpu_busy_ms)) /
          (machine.cpu_ms - before.machine.cpu_ms)
      : undefined,
  );

  const STATES = {
    off: "Off. There is no [detector] in the configuration file.",
    starting: "Starting",
    running: "Running",
    failed: "Not working. The log says why. Trying again…",
  };

  const nameOf = (id: string) => cameras.find((camera) => camera.id === id)?.name ?? id;
  const disk = $derived(status?.storage?.disk);
  const recorded = $derived(status?.storage?.cameras.reduce((sum, c) => sum + c.bytes, 0) ?? 0);
</script>

{#if isFailing}<p class="note" role="status">Beacon doesn't answer. Trying again…</p>{/if}

{#if status}
  <section>
    <h2>Beacon</h2>
    <p class="note">Running for {formatLength(status.now - status.started)}.</p>
    <table>
      <thead>
        <tr><th>Program</th><th class="purpose"></th><th class="number">Processor</th><th class="number">Memory</th></tr>
      </thead>
      <tbody>
        {#each programs as [name, program] (name)}
          <tr>
            <th scope="row">{name}{program.count > 1 ? ` × ${program.count}` : ""}</th>
            <td class="purpose">{PURPOSE[name] ?? ""}</td>
            <td class="number">{formatPercent(program.cpu)}</td>
            <td class="number">{formatSize(program.memory)}</td>
          </tr>
        {/each}
      </tbody>
      <tfoot>
        <tr>
          <th scope="row">Together</th>
          <td class="purpose">100% is one processor core</td>
          <td class="number">{formatPercent(cpu)}</td>
          <td class="number">{formatSize(memory)}</td>
        </tr>
      </tfoot>
    </table>
  </section>

  {#if machine}
    <section>
      <h2>Computer</h2>
      <div class="meters">
        <Meter label="Processor" share={(machineCpu ?? 0) / 100} text={formatPercent(machineCpu)} />
        <Meter
          label="Memory"
          share={1 - machine.memory_free / machine.memory}
          text={`${formatSize(machine.memory - machine.memory_free)} of ${formatSize(machine.memory)}`}
        />
      </div>
    </section>
  {/if}

  <section>
    <h2>Cameras</h2>
    <table>
      <tbody>
        {#each status.cameras as camera (camera.id)}
          <tr>
            <th scope="row">{nameOf(camera.id)}</th>
            <td class="number">{camera.is_connected ? "Connected" : "No picture"}</td>
          </tr>
        {/each}
      </tbody>
    </table>
  </section>

  <section>
    <h2>Detector</h2>
    <table>
      <tbody>
        <tr><th scope="row">State</th><td class="number">{STATES[status.detector.state]}</td></tr>
        {#if status.detector.state !== "off"}
          <tr>
            <th scope="row">Runs on</th>
            <td class="number">{status.detector.device === "coral" ? "Coral" : "Processor"}</td>
          </tr>
          <tr>
            <th scope="row">Time for a picture</th>
            <td class="number">
              {status.detector.pictures ? `${(status.detector.picture_us / 1000).toFixed(1)} ms` : "–"}
            </td>
          </tr>
          <tr>
            <th scope="row">Pictures looked at</th>
            <td class="number">{status.detector.pictures.toLocaleString()}</td>
          </tr>
        {/if}
      </tbody>
    </table>
  </section>

  {#if status.storage}
    <section>
      <h2>Recordings</h2>
      {#if disk}
        <div class="meters">
          <Meter
            label="Disk"
            share={1 - disk.free / disk.size}
            text={`${formatSize(disk.free)} free of ${formatSize(disk.size)}`}
          />
        </div>
      {/if}
      <table>
        <thead>
          <tr>
            <th>Camera</th><th>Since</th><th class="number">With events</th><th class="number">All</th>
          </tr>
        </thead>
        <tbody>
          {#each status.storage.cameras as camera (camera.camera)}
            <tr>
              <th scope="row">{nameOf(camera.camera)}</th>
              <td>{formatDay(camera.oldest)}, {formatShortTime(camera.oldest)}</td>
              <td class="number">{formatSize(camera.event_bytes)}</td>
              <td class="number">{formatSize(camera.bytes)}</td>
            </tr>
          {/each}
        </tbody>
        <tfoot>
          <tr>
            <th scope="row">Together</th><td></td><td></td>
            <td class="number">{formatSize(recorded)}</td>
          </tr>
        </tfoot>
      </table>
    </section>
  {/if}
{:else if !isFailing}
  <p class="note">Asking Beacon…</p>
{/if}

<style>
  .purpose {
    color: var(--muted);
  }

  .meters {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(min(16rem, 100%), 1fr));
    gap: 0.75rem 1.5rem;
    margin-bottom: 0.75rem;
  }

  @media (max-width: 40rem) {
    .purpose {
      display: none;
    }
  }
</style>
