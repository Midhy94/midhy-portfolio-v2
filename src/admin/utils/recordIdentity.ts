export function stableSerialize(val: unknown): string {
  if (Array.isArray(val)) {
    return `[${val.map((item) => stableSerialize(item)).join(',')}]`;
  }
  if (val !== null && typeof val === 'object') {
    const entries = Object.entries(val as Record<string, unknown>)
      .filter(([, v]) => v !== undefined)
      .sort(([a], [b]) => a.localeCompare(b));
    return `{${entries.map(([k, v]) => `${JSON.stringify(k)}:${stableSerialize(v)}`).join(',')}}`;
  }
  return JSON.stringify(val);
}

export function formatShortRecordId(id: string | number | null | undefined): string {
  if (id === null || id === undefined) return '—';
  const s = String(id).trim();
  if (!s) return '—';
  if (s.length <= 14) return s;
  return `${s.slice(0, 8)}…${s.slice(-6)}`;
}

export const PERSONAL_SECTION_LABELS: Record<string, string> = {
  hero: 'Home Hero',
  statement: 'Vision Statement',
  identity: 'Identity & Portraits',
  philosophy: 'Design Philosophy',
  legacy: 'Legacy & Outcomes',
  career_bridge: 'Career Bridge CTA',
  about_hero: 'About Hero',
  about_story: 'About Story & Headings',
  works_hero: 'Works Portal Hero',
  works_bridge: 'Works Bridge CTA',
  archive_hero: 'Archive Masonry Hero',
};

export function extractEntityLabel(
  entityType: string,
  payload: Record<string, unknown> | null | undefined,
  meta?: { sectionKey?: string | null; routeKey?: string | null; slug?: string | null; kind?: string | null }
): string | null {
  const data = payload && typeof payload === 'object' ? payload : {};
  switch (entityType) {
    case 'site_settings':
      return typeof data.brandName === 'string' && data.brandName.trim()
        ? data.brandName.trim()
        : 'Global Site Settings';
    case 'personal_sections': {
      const key = meta?.sectionKey;
      if (key && key in PERSONAL_SECTION_LABELS) return PERSONAL_SECTION_LABELS[key];
      if (typeof key === 'string' && key.trim()) return key.trim();
      return null;
    }
    case 'experience_items':
      return typeof data.company === 'string' && data.company.trim() ? data.company.trim() : null;
    case 'capability_groups':
      return typeof data.category === 'string' && data.category.trim() ? data.category.trim() : null;
    case 'tool_categories':
      return typeof data.title === 'string' && data.title.trim() ? data.title.trim() : null;
    case 'impact_metrics': {
      const val = typeof data.value === 'string' ? data.value.trim() : '';
      const lbl = typeof data.label === 'string' ? data.label.trim() : '';
      if (val && lbl) return `${val} · ${lbl}`;
      return lbl || val || null;
    }
    case 'credential_items': {
      const candidate = data.title ?? data.degree ?? data.name;
      return typeof candidate === 'string' && candidate.trim() ? candidate.trim() : null;
    }
    case 'seo_metadata':
      return meta?.routeKey && meta.routeKey.trim() ? meta.routeKey.trim() : null;
    case 'social_links':
      return typeof data.label === 'string' && data.label.trim() ? data.label.trim() : null;
    case 'projects':
    case 'case_studies':
    case 'archive_pins': {
      const candidate = data.title ?? data.name ?? meta?.slug;
      return typeof candidate === 'string' && candidate.trim() ? candidate.trim() : null;
    }
    case 'project_categories':
      return typeof data.label === 'string' && data.label.trim()
        ? data.label.trim()
        : meta?.slug ?? null;
    default:
      return null;
  }
}
