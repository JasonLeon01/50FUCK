// Keep this URL stable for H5 Mota. The page selects the matching JS, WASM and data.
(() => {
    const entry = document.currentScript;
    const game = document.createElement('script');
    game.src = entry.dataset.runtime;
    game.onerror = entry.onerror;
    document.body.appendChild(game);
})();
