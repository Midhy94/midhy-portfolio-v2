// M008 _jsonb_is_safe_url and _jsonb_is_https_url, with additional browser checks.
const authority = /^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+(?::([0-9]{1,5}))?$/;

export function safeStudyImage(value: string): boolean {
  if (!value || value.length > 600 || /[\s\\<>"{}|^`\x00-\x1f\x7f]/.test(value)) return false;
  if (value.startsWith('https://')) {
    const host = value.slice(8).split(/[/?#]/)[0]!;
    const match = authority.exec(host);
    if (!match || (match[1] && (+match[1] < 1 || +match[1] > 65535))) return false;
    if (host.split(':')[0]!.split('.').some(label => label.length > 63)) return false;
  } else if (!value.startsWith('/') || value.startsWith('//') || /^\/[^/]*:/.test(value)) return false;
  try {
    new URL(value, 'https://local.invalid');
    let decoded = value;
    // Each decoding pass shortens the bounded input. Check nested bucket escapes too.
    do {
      decoded = decodeURIComponent(decoded);
      if (/portfolio-(media|resumes)-drafts|[\\\x00-\x1f\x7f]/i.test(decoded)) return false;
    } while (/%[\da-f]{2}/i.test(decoded));
    return !/^\/(?:\/|[^/]*:)/.test(decoded);
  } catch {
    return false;
  }
}
