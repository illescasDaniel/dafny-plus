<!-- Follows frameworks/keyed/svelte of js-framework-benchmark. -->
<script>
	import { nextLabel, rowsAtStart } from '../data.js';

	let rowId = 1;

	class Item {
		id = rowId++;
		label = $state.raw(nextLabel());
	}

	function buildData(count) {
		const data = new Array(count);
		for (let i = 0; i < count; i++) data[i] = new Item();
		return data;
	}

	let data = $state.raw(buildData(rowsAtStart));
	let selected = $state.raw();

	const run = () => (data = buildData(1000));
	const runLots = () => (data = buildData(10000));
	const add = () => (data = [...data, ...buildData(1000)]);
	const clear = () => (data = []);
	const update = () => {
		for (let i = 0; i < data.length; i += 10) data[i].label += ' !!!';
	};
	const remove = (row) => {
		const clone = data.slice();
		clone.splice(clone.indexOf(row), 1);
		data = clone;
	};
	const swapRows = () => {
		if (data.length > 998) {
			const clone = data.slice();
			const tmp = clone[1];
			clone[1] = clone[998];
			clone[998] = tmp;
			data = clone;
		}
	};
</script>

{#snippet button(id, text, action)}
	<div class="col-sm-6 smallpad">
		<button type="button" class="btn btn-primary btn-block" {id} onclick={action}>{text}</button>
	</div>
{/snippet}

<div class="container">
	<div class="jumbotron">
		<div class="row">
			<div class="col-md-6"><h1>Rows</h1></div>
			<div class="col-md-6">
				<div class="row">
					{@render button('run', 'Create 1,000 rows', run)}
					{@render button('runlots', 'Create 10,000 rows', runLots)}
					{@render button('add', 'Append 1,000 rows', add)}
					{@render button('update', 'Update every 10th row', update)}
					{@render button('clear', 'Clear', clear)}
					{@render button('swaprows', 'Swap Rows', swapRows)}
				</div>
			</div>
		</div>
	</div>
	<table class="table table-hover table-striped test-data">
		<tbody>
			{#each data as row (row)}
				<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions, a11y_missing_attribute, a11y_consider_explicit_label -->
				<tr class={selected === row.id ? 'danger' : ''}
					><td class="col-md-1">{row.id}</td><td class="col-md-4"><a onclick={() => (selected = row.id)}>{row.label}</a></td><td class="col-md-1"
						><a onclick={() => remove(row)}><span class="glyphicon glyphicon-remove" aria-hidden="true"></span></a></td
					><td class="col-md-6"></td></tr
				>
			{/each}
		</tbody>
	</table>
	<span class="preloadicon glyphicon glyphicon-remove" aria-hidden="true"></span>
</div>
