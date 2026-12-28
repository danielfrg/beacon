<script lang="ts">
  import { sound } from "../lib/sound.svelte";
  import Button from "./Button.svelte";
</script>

<Button
  icon={sound.on ? "sound" : "silent"}
  label={sound.on ? "Turn sound off" : "Turn sound on"}
  onclick={() => (sound.on = !sound.on)}
/>
