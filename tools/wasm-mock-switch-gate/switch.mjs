// Host-side mock -> real LLM endpoint switch (muse 114451 prep).
// The guest wasm never changes: switching is host config only.
// Real mode follows the komodo host-proxy shape: baseUrl becomes the
// fetchTransport proxyBase (origin rewrite, Authorization stripped by
// glue, key injected by the host proxy), so no key enters guest memory
// and browser CORS is the proxy's problem, not the guest's.
// Without a key (or a key-injecting proxy) real mode refuses loudly
// before any network call. This module never performs a request.
function fail(code, msg) { const e = new Error(msg); e.code = code; return e; }

export function resolveLlmTransport(cfg, fetchImpl) {
  if (!cfg || (cfg.mode !== 'mock' && cfg.mode !== 'real'))
    throw fail('SA_LLM_BAD_CONFIG', 'mode must be mock|real');
  if (cfg.mode === 'mock') {
    return { mode: 'mock', endpoint: 'https://api.example.test/v1/chat/completions',
             fetchTransport: { apiKey: cfg.apiKey || 'mock-host-key', fetchImpl } };
  }
  // real
  let base;
  try { base = new URL(cfg.baseUrl); } catch { base = null; }
  if (!base || base.protocol !== 'https:')
    throw fail('SA_LLM_BAD_CONFIG', 'real baseUrl must be a valid https URL');
  if (!cfg.model || typeof cfg.model !== 'string')
    throw fail('SA_LLM_BAD_CONFIG', 'real model is required (host config, never relay)');
  if (!cfg.apiKey && !cfg.proxyInjectsKey)
    throw fail('SA_LLM_NO_KEY', 'real mode needs a host-side apiKey or a key-injecting proxy; refusing before any network call');
  return { mode: 'real', model: cfg.model,
           endpoint: base.origin + '/v1/chat/completions',
           fetchTransport: { apiKey: cfg.apiKey, proxyBase: base.origin, fetchImpl } };
}
