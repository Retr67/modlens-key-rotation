# The engine patch

> **License note:** the patched code is modlens source
> (Copyright © 2026 Leon Liu / liustack, MIT). These hunks are a derivative
> modification of it and are distributed under modlens's MIT license with its
> notice retained — see [`LICENSE.modlens`](LICENSE.modlens) and
> [`ACKNOWLEDGMENTS.md`](ACKNOWLEDGMENTS.md).

Target file (inside the installed modlens package):

```
~/.dsh/profiles/<profile>/node_modules/@liustack/modlens/dist/main.js
```

Function: `executeGeminiApi` — the Gemini API read path used by **every**
entry point (CLI, `modlens_read_image` tool, dsh paste-to-path), because the
dsh plugin shell (`dsh/index.js`) spawns this CLI as a child process.

## What changes

Before: one request, any failure throws.

```js
const apiKey = options.settings?.apiKey;        // read once
const response = await apiFetch(url, { headers: { "x-goog-api-key": apiKey } });
if (!response.ok) {
  throw new Error(`Gemini API error ${response.status}: ...`);   // 429 = dead end
}
const payload = await response.json();
// parse + return
```

After: a loop; only HTTP 429 rotates the key and retries.

```js
const rotationPoolPath = path.join(CONFIG_DIR, "api-keys.json"); // ~/.modlens/api-keys.json
let activeKey = apiKey;
let rotationCount = 0;
const rotationMax = 8;
for (;;) {
  const response = await apiFetch(url, { headers: { "x-goog-api-key": activeKey } });
  const body = await response.text();
  if (response.ok) { /* parse + return (unchanged) */ }

  if (response.status === 429 && rotationCount < rotationMax) {
    const pool = JSON.parse(fs.readFileSync(rotationPoolPath, "utf-8").replace(/^\uFEFF/, ""));
    const idx = pool.indexOf(activeKey);
    const next = pool[(idx + 1) % pool.length];
    if (next && next !== activeKey) {
      setConfigValue("gemini-api.apiKey", next);  // persist: next session starts on the new key
      activeKey = next;
      rotationCount++;
      continue;                                    // retry the same request
    }
  }
  throw new Error(`Gemini API error ${response.status}: ...`);
}
```

## Design decisions

| Decision | Rationale |
| --- | --- |
| Rotate only on 429 | Quota is per-key; a fresh key is a fresh quota. 4xx/5xx affect all keys equally — retrying them is pointless |
| `(idx + 1) % pool.length` | Circular: the last key wraps back to the first |
| `setConfigValue` before retry | Reuses modlens's own config writer; makes the new key durable across sessions and restarts |
| `rotationMax = 8` + `next !== activeKey` | Dead-loop guard; single-key pools fail fast instead of spinning |
| Request body untouched | Only the `x-goog-api-key` header value changes — the API contract is preserved |

## How `patch.ps1` re-applies it

`patch.ps1` embeds the exact original text (hunks) and the replacement.
It checks for the `[patch:rotate]` marker; if absent (e.g. after an upgrade
re-extracted the package), it applies both hunks and runs `node --check`.
If a future modlens version rewrites the function so a hunk no longer
matches, the script exits with a clear "no match" message instead of
corrupting the file.
