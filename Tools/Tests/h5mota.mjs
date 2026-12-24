// Run with node --test Tools/Tests/h5mota.mjs. The bridge only sees a simulated browser.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';

function browser() {
    const source = readFileSync(new URL('../../Engine/Standard/src/Bindings/H5Mota.js', import.meta.url), 'utf8');
    const entry = readFileSync(new URL('../../Scripts/Entry.lua', import.meta.url), 'utf8');
    const name = /local\s+APP_NAME\s*=\s*"([^"]+)"/.exec(entry)?.[1];
    assert.equal(name, '51_FUCK');
    const api = { name, difficulties: [] };
    const calls = [];
    const window = new EventTarget();
    const document = Object.assign(new EventTarget(), { hidden: false, hasFocus: () => true });
    let now = 0;
    let expire;
    runInNewContext(source, {
        Module: { ludorkH5Mota: api }, window, document, FormData, URLSearchParams,
        navigator: { userAgent: 'test' }, location: { origin: 'https://h5mota.com' },
        performance: { now: () => now },
        setInterval: () => 1, clearInterval() {},
        localStorage: { getItem: () => null, setItem() {} },
        AbortSignal: {
            timeout(ms) {
                assert.equal(ms, 15000);
                const controller = new AbortController();
                expire = () => controller.abort();
                return controller.signal;
            },
        },
        fetch(url, { body, signal }) {
            calls.push({ url, fields: Object.fromEntries(body) });
            if (body.get('type') === 'score') {
                return new Promise((_, reject) => signal.addEventListener('abort', () => reject(signal.reason)));
            }
            return Promise.resolve({ ok: true, json: () => ({ code: 0 }) });
        },
    });
    return { api, window, document, calls, advance(ms) { now += ms; }, expire() { expire(); } };
}

test('resuming a slot counts foreground time only, without another start or cumulative credit', () => {
    const { api, calls, window, document, advance } = browser();
    api.begin(true, '', 0);
    advance(1000);
    window.dispatchEvent(new Event('blur'));
    advance(5000);
    window.dispatchEvent(new Event('focus'));
    advance(2000);
    api.end();
    assert.equal(api.playTime(), 3000);

    api.begin(false, '', 1800000);
    advance(300000);
    document.hidden = true;
    document.dispatchEvent(new Event('visibilitychange'));
    advance(10000);
    api.end();
    assert.equal(api.playTime(), 2100000);
    assert.equal(calls.filter(call => call.fields.type === 'people').length, 1);
    assert.equal(calls[0].fields.name, '51_FUCK');
    const sync = calls.filter(call => call.url === '/user/totalTime.php');
    assert.deepEqual(JSON.parse(sync.at(-1).fields.data), { '51_FUCK': 303000 });
});

test('score timeout is reported as unknown and never retried', async () => {
    const { api, calls, advance, expire } = browser();
    api.begin(false, '', 74200);
    api.end();
    advance(10000);
    const id = api.submit({ ending: '被坑死次数最少榜', hp: '-3', steps: '127', username: '' });
    assert.equal(api.poll(id), 0);
    expire();
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(api.poll(id), 3);
    assert.equal(api.poll(id), 3);
    assert.equal(calls.length, 1);
    assert.equal(calls[0].fields.totalTime, '74');
    assert.equal(calls[0].fields.type, 'score');
    assert.equal(calls[0].fields.name, '51_FUCK');
});
