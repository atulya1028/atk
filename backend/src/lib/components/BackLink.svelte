<script lang="ts">
	import backIcon from '../../../../app/assets/icons/back.png';

	let { href, label }: { href: string; label: string } = $props();
</script>

<a
	{href}
	aria-label={label}
	title={label}
	class="inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-slate-100 hover:bg-slate-200 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-indigo-600"
>
	<img src={backIcon} alt="" width="24" height="24" />
</a>
