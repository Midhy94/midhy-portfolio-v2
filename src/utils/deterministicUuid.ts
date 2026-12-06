/**
 * Synchronous deterministic RFC-4122 v5-shaped UUID helper for stable CMS seeding.
 * Produces identical UUID strings in both browser bundles and Node CLI scripts
 * without external dependencies or non-deterministic randomness.
 */

function mix32(seed: number, input: string): number {
  let hash = seed >>> 0;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
    hash = ((hash << 13) | (hash >>> 19)) >>> 0;
  }
  // Murmur3 finalizer
  hash ^= hash >>> 16;
  hash = Math.imul(hash, 0x85ebca6b) >>> 0;
  hash ^= hash >>> 13;
  hash = Math.imul(hash, 0xc2b2ae35) >>> 0;
  hash ^= hash >>> 16;
  return hash >>> 0;
}

function toHex8(value: number): string {
  return (value >>> 0).toString(16).padStart(8, '0');
}

/**
 * Generates a deterministic lowercase UUID from a stable namespace + logical key
 * (e.g. `deterministicUuid('project', 'payment-platform')`).
 */
export function deterministicUuid(namespace: string, key: string): string {
  const canonical = `midhy-portfolio-v2:${namespace}:${key}`;
  const p0 = toHex8(mix32(0x811c9dc5, `a:${canonical}`));
  const p1 = toHex8(mix32(0x9e3779b9, `b:${canonical}`));
  const p2 = toHex8(mix32(0x243f6a88, `c:${canonical}`));
  const p3 = toHex8(mix32(0xb7e15162, `d:${canonical}`));

  const timeHiAndVersion = `5${p1.slice(5, 8)}`;
  const clockSeqHiByte = (parseInt(p2.slice(0, 2), 16) & 0x3f) | 0x80;
  const clockSeq = `${clockSeqHiByte.toString(16).padStart(2, '0')}${p2.slice(2, 4)}`;

  return `${p0}-${p1.slice(0, 4)}-${timeHiAndVersion}-${clockSeq}-${p2.slice(4, 8)}${p3}`;
}
