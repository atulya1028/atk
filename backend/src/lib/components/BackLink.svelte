<script lang="ts">
	let { href, label }: { href: string; label: string } = $props();
</script>

<a
	{href}
	aria-label={label}
	title={label}
	class="inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-slate-100 hover:bg-slate-200 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-indigo-600"
>
	<span aria-hidden="true" class="h-2.5 w-2.5 translate-x-0.5 rotate-45 border-b-2 border-l-2 border-slate-700"></span>
</a>
