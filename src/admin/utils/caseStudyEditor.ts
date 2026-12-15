import { z } from 'zod';
import { caseStudyDataSchema, slugSchema, type CaseStudyData } from '@/schemas/portfolioSchemas';
import type { CmsRecord } from '@/admin/services/adminContentService';

export const sections = caseStudyDataSchema.shape;
export const minimumOne = new Set(['outcomes', 'chapters', 'paragraphs', 'points', 'stages']);

export function eligibleProject(project: CmsRecord, studies: CmsRecord[]) {
  return (
    project.status === 'published' &&
    project.publishedIsVisible === true &&
    /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(project.id) &&
    slugSchema.safeParse(project.publishedSlug).success &&
    !studies.some(
      (s) =>
        s.projectId === project.id ||
        s.slug === project.publishedSlug ||
        s.publishedSlug === project.publishedSlug,
    )
  );
}

// The guarded creation service validates complete payloads even for invisible drafts.
export function initialStudy(): CaseStudyData {
  const panel = () => ({
    badge: 'Draft',
    title: 'Panel title',
    subtitle: 'Panel subtitle',
    highlight: 'Highlight',
    items: [],
  });
  return {
    facts: {
      role: 'Your role',
      methods: 'Design methods',
      platform: 'Target platform',
      timeline: 'Project dates',
    },
    cover: {
      caption: 'Describe the cover',
      leftPanel: panel(),
      centerPanel: panel(),
      rightPanel: panel(),
    },
    outcomes: [{ value: 'Result', label: 'Describe the outcome' }],
    chapters: [
      {
        id: 'overview',
        navLabel: 'Overview',
        eyebrow: 'Introduction',
        title: 'The challenge',
        paragraphs: ['Describe the challenge.'],
      },
    ],
    reflection: { quote: 'Share a reflection.', closingNote: 'Add a closing note.' },
  };
}

// Only explicitly added fields receive defaults. Never parse or reshape loaded JSON.
export function newField(schema: z.ZodType, name: string): unknown {
  if (schema instanceof z.ZodOptional) return newField(schema.unwrap() as z.ZodType, name);
  if (schema instanceof z.ZodObject) {
    return Object.fromEntries(
      Object.entries(schema.shape as Record<string, z.ZodType>)
        .filter(([, child]) => !(child instanceof z.ZodOptional))
        .map(([key, child]) => [key, newField(child, key)]),
    );
  }
  if (schema instanceof z.ZodTuple)
    return schema.def.items.map((item) => newField(item as z.ZodType, name));
  if (schema instanceof z.ZodArray) return [newField(schema.element as z.ZodType, name)];
  if (schema instanceof z.ZodEnum) return schema.options[0];
  if (schema instanceof z.ZodBoolean) return false;
  if (schema instanceof z.ZodNumber) return 0;
  return '';
}

type Chapter = CaseStudyData['chapters'][number];
export function insertChapter(chapters: Chapter[], after?: number) {
  const copy =
    after === undefined
      ? newField(sections.chapters.element, 'chapter')
      : JSON.parse(JSON.stringify(chapters[after]));
  let n = chapters.length + 1;
  while (chapters.some((c) => c.id === 'chapter-' + n)) n++;
  chapters.splice(after === undefined ? chapters.length : after + 1, 0, { ...copy, id: 'chapter-' + n });
}

export function moveItem<T>(list: T[], from: number, to: number) {
  if (Math.min(from, to) < 0 || Math.max(from, to) >= list.length) return;
  list.splice(to, 0, ...list.splice(from, 1));
}

export { safeStudyImage } from '@/schemas/studyImage';

export function studyErrors(data: CaseStudyData) {
  const errors: Record<string, string> = {};
  // These two public anchors are owned by CaseStudyPage outside the chapter loop.
  const ids = new Set(['outcomes', 'reflection']);
  data.chapters.forEach((chapter, i) => {
    if (ids.has(chapter.id)) errors[`chapters.${i}.id`] = 'Use a unique anchor. Outcomes and reflection are reserved.';
    ids.add(chapter.id);
  });
  return errors;
}

interface RemovalContext {
  parent: unknown;
  value: any;
  keys: string[];
  epoch: number;
}

// Capture before opening the dialog. A keyed move is safe, a replacement is not.
export async function removeStudyField(
  read: () => RemovalContext,
  index: number | undefined,
  name: string,
  approve: () => Promise<boolean>,
  unset: () => void,
) {
  const before = read();
  const key = index === undefined ? undefined : before.keys[index];
  const item = index === undefined ? undefined : before.value[index];
  if (!(await approve())) return;
  const now = read();
  if (now.epoch !== before.epoch || now.parent !== before.parent || now.value !== before.value) return;
  if (index === undefined) {
    unset();
    return 0;
  }
  if (!key || now.keys.length !== now.value.length) return;
  const position = now.keys.indexOf(key);
  if (position < 0 || now.value[position] !== item || (minimumOne.has(name) && now.value.length <= 1)) return;
  now.value.splice(position, 1);
  now.keys.splice(position, 1);
  return Math.min(position, now.keys.length - 1);
}
