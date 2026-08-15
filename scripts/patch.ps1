param(
  [string]$Profile = 'web'
)
# Re-apply the modlens Gemini key-rotation patch after a modlens update.
# Run this whenever you update @liustack/modlens (dsh plugin add/update),
# because a new version rewrites the installed package and drops the patch.
# Usage:  powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.modlens\patch.ps1"
$ErrorActionPreference = 'Stop'

$target = "$env:USERPROFILE\.dsh\profiles\$Profile\node_modules\@liustack\modlens\dist\main.js"
if (-not (Test-Path $target)) {
  Write-Error "modlens package not found at $target (wrong profile?)"
  exit 1
}
$content = [System.IO.File]::ReadAllText($target)

if ($content.Contains('[patch:rotate]')) {
  Write-Host "patch already applied - nothing to do ($target)"
  exit 0
}

$old1 = @'
  const startedAt = Date.now();
  const response = await apiFetch(
    `${baseUrl}/v1beta/models/${model}:generateContent`,
    {
      method: "POST",
      headers: {
        "x-goog-api-key": apiKey,
        "Content-Type": "application/json"
      },
'@
$new1 = @'
  const startedAt = Date.now();
  // [patch:rotate] automatic Gemini key rotation on quota (HTTP 429).
  // On 429, reads the key pool (api-keys.json) and switches to the next key,
  // persisting it via setConfigValue so rotation survives across sessions.
  const rotationPoolPath = path.join(CONFIG_DIR, "api-keys.json");
  let activeKey = apiKey;
  let rotationCount = 0;
  const rotationMax = 8;
  for (;;) {
  const response = await apiFetch(
    `${baseUrl}/v1beta/models/${model}:generateContent`,
    {
      method: "POST",
      headers: {
        "x-goog-api-key": activeKey,
        "Content-Type": "application/json"
      },
'@

$old2 = @'
  if (!response.ok) {
    const body = await response.text();
    throw new Error(
      `Gemini API error ${response.status}: ${truncate(redactSecrets(body, [apiKey]))}`
    );
  }
  const payload = await response.json();
  const text = payload.candidates?.[0]?.content?.parts?.map((part) => part.text ?? "").join("");
  if (!text) {
    throw new Error("Gemini API returned no text candidate.");
  }
  let result;
  try {
    result = JSON.parse(text);
  } catch {
    throw new Error(`Gemini API returned non-JSON output: ${truncate(text)}`);
  }
  return {
    result,
    meta: {
      conversationId: null,
      durationSeconds: (Date.now() - startedAt) / 1e3,
      usage: payload.usageMetadata ?? null
    }
  };
}
'@
$new2 = @'
  const body = await response.text();
  if (response.ok) {
    let payload;
    try {
      payload = JSON.parse(body);
    } catch {
      throw new Error(`Gemini API returned non-JSON output: ${truncate(body)}`);
    }
    const text = payload.candidates?.[0]?.content?.parts?.map((part) => part.text ?? "").join("");
    if (!text) {
      throw new Error("Gemini API returned no text candidate.");
    }
    let result;
    try {
      result = JSON.parse(text);
    } catch {
      throw new Error(`Gemini API returned non-JSON output: ${truncate(text)}`);
    }
    return {
      result,
      meta: {
        conversationId: null,
        durationSeconds: (Date.now() - startedAt) / 1e3,
        usage: payload.usageMetadata ?? null
      }
    };
  }
  if (response.status === 429 && rotationCount < rotationMax) {
    let rotated = false;
    try {
      const pool = JSON.parse(fs.readFileSync(rotationPoolPath, "utf-8").replace(/^\uFEFF/, ""));
      const idx = pool.indexOf(activeKey);
      const next = pool[(idx + 1) % pool.length];
      if (next && next !== activeKey) {
        setConfigValue("gemini-api.apiKey", next);
        activeKey = next;
        rotationCount++;
        rotated = true;
      }
    } catch {}
    if (rotated) continue;
  }
  throw new Error(
    `Gemini API error ${response.status}: ${truncate(redactSecrets(body, [activeKey]))}`
  );
  }
}
'@

$failures = @()
if (-not $content.Contains($old1)) { $failures += 'hunk 1 (request open)' }
if (-not $content.Contains($old2)) { $failures += 'hunk 2 (response handling)' }

if ($failures.Count -gt 0) {
  Write-Host "could not re-apply patch: this modlens version changed the code, no match for: $($failures -join ', ')" -ForegroundColor Red
  Write-Host "send this output to the assistant to derive a new patch."
  exit 2
}

$content = $content.Replace($old1, $new1).Replace($old2, $new2)
[System.IO.File]::WriteAllText($target, $content, (New-Object System.Text.UTF8Encoding($false)))

& node --check $target
if ($LASTEXITCODE -ne 0) {
  Write-Host "PATCH FAILED SYNTAX CHECK - restoring is not automatic; run: dsh plugin --profile $Profile add @liustack/modlens@<version>" -ForegroundColor Red
  exit 3
}
Write-Host "patch applied and syntax-checked OK ($target)" -ForegroundColor Green
