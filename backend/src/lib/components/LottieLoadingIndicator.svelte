<script lang="ts">
	import { onMount } from 'svelte';
	import animationData from '../../../../app/assets/lottie/loading_spinner.json';

	let container: HTMLDivElement;
	let isReady = $state(false);

	onMount(() => {
		let disposed = false;
		let animation: import('lottie-web').AnimationItem | undefined;
		const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

		import('lottie-web')
			.then(({ default: lottie }) => {
				if (disposed) return;
				animation = lottie.loadAnimation({
					container,
					renderer: 'svg',
					loop: !reduceMotion,
					autoplay: !reduceMotion,
					animationData: structuredClone(animationData)
				});
				animation.addEventListener('DOMLoaded', () => {
					if (reduceMotion) animation?.goToAndStop(20, true);
					isReady = true;
				});
			})
			.catch(() => {});

		return () => {
			disposed = true;
			animation?.destroy();
		};
	});
</script>

<div class="relative h-8 w-8 shrink-0" aria-hidden="true">
	{#if !isReady}
		<div class="absolute inset-0 rounded-full border-3 border-indigo-600 border-t-transparent motion-safe:animate-spin"></div>
	{/if}
	<div class="absolute inset-0" bind:this={container}></div>
</div>
