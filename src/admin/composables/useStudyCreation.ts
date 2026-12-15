import { shallowRef, ref } from 'vue';
import { initialStudy } from '@/admin/utils/caseStudyEditor';
import { classifyCmsError, createCmsDraft, type CmsRecord } from '@/admin/services/adminContentService';

type Intent = Readonly<{ projectId: string; slug: string }>;

export function useStudyCreation() {
  const creating = ref(false);
  const pending = shallowRef<Intent | null>(null);
  const notice = ref('');

  async function create(project: CmsRecord, select: (row: CmsRecord) => Promise<void>) {
    if (creating.value || pending.value || !project.publishedSlug) return;
    const intent = Object.freeze({ projectId: project.id, slug: project.publishedSlug });
    creating.value = true;
    notice.value = '';
    let received = false;
    try {
      const row = await createCmsDraft('case_studies', {
        ...intent, draftData: initialStudy(), isVisible: false,
      });
      received = true;
      if (row.projectId !== intent.projectId || row.slug !== intent.slug || row.status !== 'draft' || row.isVisible)
        throw new Error('Unexpected creation response.');
      await select(row);
    } catch (error) {
      const failure = classifyCmsError(error);
      if (!received && failure.code !== 'CREATE_UNCERTAIN' && ['validation', 'release_gate', 'auth', 'conflict'].includes(failure.category))
        throw failure;
      pending.value = intent;
    } finally {
      creating.value = false;
    }
  }

  // Only called after both authoritative inventories have loaded completely.
  async function reconcile(studies: CmsRecord[], projects: CmsRecord[], select: (id: string) => Promise<void>) {
    const intent = pending.value;
    if (!intent) return;
    const matches = studies.filter(row => row.projectId === intent.projectId);
    if (!projects.some(p => p.id === intent.projectId) || matches.length > 1)
      throw new Error('Cannot verify the project inventory.');
    const match = matches[0];
    if (match) await select(match.id);
    notice.value = match
      ? `Found the study for ${intent.slug}. Check the selected record before editing.`
      : `No study found for ${intent.slug}. Check eligibility before creating a draft.`;
    pending.value = null;
  }

  return { creating, pending, notice, create, reconcile };
}
