const list = document.querySelector('#list');
const text = document.querySelector('#text');

async function show() {
  const memos = await (await fetch('/api/memos')).json();
  list.replaceChildren(...memos.map((memo) => Object.assign(document.createElement('li'), { textContent: memo })));
}

document.querySelector('#add').addEventListener('submit', async (event) => {
  event.preventDefault();
  await fetch('/api/memos', { method: 'POST', body: JSON.stringify({ text: text.value }) });
  text.value = '';
  await show();
});

await show();
