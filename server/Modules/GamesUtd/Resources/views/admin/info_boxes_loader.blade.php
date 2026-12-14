<div id="{{ $target }}"></div>
<script>
    (function () {
        const box = document.getElementById(@json($target));
        if (!box) return;
        fetch(@json($url) + window.location.search, { headers: { 'X-Requested-With': 'XMLHttpRequest', 'Accept': 'application/json' }, credentials: 'same-origin' })
            .then((response) => {
                if (!response.ok) throw new Error(String(response.status));
                return response.json();
            })
            .then((res) => { box.innerHTML = res.html; })
            .catch(() => { box.textContent = @json(__('Failed to load totals')); });
    })();
</script>
