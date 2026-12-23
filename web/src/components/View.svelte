<script lang="ts">
  // What a camera sees. There is no video yet, so this draws the rings of a lighthouse lens.
</script>

<div class="view">
  <p>No video yet</p>
</div>

<style>
  .view {
    display: grid;
    place-items: center;
    aspect-ratio: 16 / 9;
    background:
      radial-gradient(circle, var(--deep) 0 3.75rem, transparent 3.8rem),
      repeating-radial-gradient(circle, var(--swell) 0 1px, var(--deep) 1.5px 9%);
  }

  p {
    font-size: 0.875rem;
    color: var(--mist);
  }
</style>
