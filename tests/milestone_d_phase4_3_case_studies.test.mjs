import { imageCases } from './studyImageCases.mjs';
import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { CASE_STUDIES_BY_SLUG } from '../src/data/caseStudies.ts';
import { loadPortfolioHarness } from './portfolioHarness.mjs';

const { mod, cleanup } = await loadPortfolioHarness();
after(cleanup);
const { contentService: service, editor, ref, nextTick, useConfirmDialog } = mod;
const id = '22222222-2222-5222-8222-222222222201';
const parent = '33333333-3333-5333-8333-333333333301';
const table = 'case_studies';
function row({ slug, ...data } = CASE_STUDIES_BY_SLUG['payment-platform']) {
  return {
    id,
    project_id: parent,
    slug,
    published_slug: slug,
    status: 'published',
    version: 5,
    updated_at: '2026-04-05T00:00:00Z',
    is_visible: true,
    published_is_visible: true,
    draft_data: structuredClone(data),
    published_data: structuredClone(data),
  };
}
async function setup(t, raw = row(), api = mod) {
  const calls = [];
  const client = {
    from(name) {
      assert.equal(name, table);
      return {
        select() {
          return this;
        },
        eq() {
          return this;
        },
        single() {
          return { data: structuredClone(raw) };
        },
      };
    },
    async rpc(name, args) {
      calls.push({ name, args });
      assert.equal(args.p_table, table);
      if (name === 'create_content_draft_guarded') return { data: { id } };
      assert.equal(args.p_id, id);
      assert.equal(args.p_expected_version, raw.version);
      assert.equal(args.p_expected_updated_at, raw.updated_at);
      if (name === 'save_draft_guarded') {
        raw.draft_data = args.p_draft_data;
        raw.has_unpublished_changes = true;
      } else if (name === 'publish_content_guarded') {
        raw.published_data = raw.draft_data;
        raw.version++;
        raw.has_unpublished_changes = false;
      }
      return { error: null };
    },
  };
  api.setMockClient(client);
  const record = await api.contentService.fetchCmsRecordById(table, id);
  const selected = api.ref(record);
  const scope = api.effectScope();
  const ctrl = scope.run(() =>
    api.useCmsRecordController({
      table,
      selectedRecord: selected,
      onRecordUpdated(next) {
        if (selected.value?.id === next.id) selected.value = next;
      },
    }),
  );
  ctrl.syncFromRecord(record);
  t.after(() => {
    scope.stop();
    api.useConfirmDialog().resetConfirmDialog();
  });
  return { ctrl, record, calls, client, selected, scope };
}
for (const study of Object.values(CASE_STUDIES_BY_SLUG)) {
  test('Lossless controller round trip and no-op protection: ' + study.slug, async (t) => {
    const { ctrl, calls } = await setup(t, row(study));
    assert.deepEqual(
      { slug: ctrl.localSlug.value, ...JSON.parse(JSON.stringify(ctrl.localDraft.value)) },
      study,
    );
    assert.equal(ctrl.validation.value.valid, true, ctrl.validation.value.issueList.join(','));
    assert.equal(ctrl.isDirty.value, false);
    assert.equal(ctrl.canPublish.value, false);
    assert.equal(await ctrl.publishCurrent(), null);
    assert.deepEqual(calls, []);
  });
}
test('New sections cover all required fields and omit optional blocks', () => {
  const data = editor.initialStudy();
  assert.equal(service.validateCmsPayload(table, data).valid, true);
  assert.deepEqual(Object.keys(data), Object.keys(editor.sections));
  const chapter = editor.sections.chapters.element.shape;
  assert.deepEqual(
    Object.keys(chapter).sort(),
    [
      'id',
      'navLabel',
      'eyebrow',
      'title',
      'paragraphs',
      'turnCallout',
      'statsHighlight',
      'insights',
      'comparison',
      'journey',
      'decisions',
      'media',
      'deliverables',
    ].sort(),
  );
  for (const name of Object.keys(chapter).slice(5)) {
    assert(!Object.hasOwn(data.chapters[0], name));
    assert.notEqual(editor.newField(chapter[name], name), undefined);
  }
  for (const key of ['chapters', 'outcomes'])
    assert(!service.validateCmsPayload(table, { ...data, [key]: [] }).valid);
});
test('Chapter insertion, deep duplication, removal, order and unique anchors', () => {
  const data = row().draft_data;
  const chapters = data.chapters;
  const original = structuredClone(chapters);
  editor.insertChapter(chapters, 2);
  assert.notEqual(chapters[2].id, chapters[3].id);
  assert.deepEqual(chapters[2].journey, chapters[3].journey);
  chapters[3].journey.stages.reverse();
  editor.moveItem(chapters, 3, 0);
  assert.deepEqual(chapters[3], original[2]);
  chapters[0].id = chapters[1].id;
  assert(service.validateCmsPayload(table, data).fieldErrors['chapters.1.id']);
  for (const reserved of ['outcomes', 'reflection']) {
    chapters[0].id = reserved;
    assert(service.validateCmsPayload(table, data).fieldErrors['chapters.0.id']);
  }
  chapters.splice(0, 1);
  assert.deepEqual(chapters, original);
  editor.insertChapter(chapters);
  assert.deepEqual(chapters.at(-1).paragraphs, ['']);
});
test('Tuple, sentiment, media layout and URL constraints', () => {
  const data = row().draft_data,
    chapter = data.chapters[0];
  const valid = () => service.validateCmsPayload(table, data).valid;
  const comparison = data.chapters.find((c) => c.comparison).comparison;
  const second = comparison.pop();
  assert(!valid());
  comparison.push(second);
  const stage = data.chapters.find((c) => c.journey).journey.stages[0];
  stage.sentiment = -1.01;
  assert(!valid());
  stage.sentiment = 1.01;
  assert(!valid());
  stage.sentiment = 0.1234567;
  chapter.media = {
    layout: 'two-up',
    items: [{ src: '/images/example.png', alt: 'Image', aspect: 'auto', tag: 'Final UI' }],
  };
  assert(valid());
  for (const url of [
    'javascript:alert(1)',
    '//private',
    'https://x/portfolio-media-drafts/x',
    'https://x/portfolio-media-%64rafts/x',
    'https://x@y/z',
  ]) {
    data.cover.heroImage = url;
    assert(!valid(), url);
    delete data.cover.heroImage;
    chapter.media.items[0].src = url;
    assert(!valid(), url);
  }
});
test('Unique published parent, archived reservations and guarded creation', async (t) => {
  const p = { id: parent, status: 'published', publishedSlug: 'new-study', publishedIsVisible: true };
  assert(editor.eligibleProject(p, []));
  for (const override of [
    { status: 'draft' },
    { publishedIsVisible: false },
    { id: 'invalid' },
    { publishedSlug: null },
  ])
    assert(!editor.eligibleProject({ ...p, ...override }, []));
  assert(!editor.eligibleProject(p, [{ projectId: parent, status: 'archived' }]));
  assert(!editor.eligibleProject(p, [{ slug: p.publishedSlug }]));
  const { calls } = await setup(t, { ...row(), status: 'draft', slug: p.publishedSlug });
  const input = {
    draftData: editor.initialStudy(),
    projectId: parent,
    slug: p.publishedSlug,
    isVisible: false,
  };
  await assert.rejects(service.createCmsDraft(table, { ...input, projectId: 'bad' }));
  await service.createCmsDraft(table, input);
  assert.deepEqual(
    calls.map((c) => c.name),
    ['create_content_draft_guarded'],
  );
  assert.deepEqual(calls[0].args.p_extra, {
    slug: p.publishedSlug,
    project_id: parent,
    is_visible: false,
  });
});
test('Save before publish, captured tokens, confirmation and preserved extensions', async (t) => {
  const raw = row();
  raw.draft_data.cover.extra = { keep: false };
  const { ctrl, calls } = await setup(t, raw);
  ctrl.localDraft.value.facts.role = 'New role';
  assert.equal(await ctrl.publishCurrent(), null);
  assert.equal(calls.length, 0);
  assert(await ctrl.saveDraft());
  assert.deepEqual(calls[0].args.p_draft_data.cover.extra, { keep: false });
  assert.deepEqual(calls[0].args.p_extra, { slug: raw.slug });
  const pub = ctrl.publishCurrent();
  await nextTick();
  const dialog = useConfirmDialog();
  const meta = dialog.pendingConfirm.value.metaRows.map((r) => r.value);
  for (const expected of [id, parent, raw.slug, '5']) assert(meta.includes(expected));
  assert(dialog.pendingConfirm.value.diffs.length);
  dialog.resolveConfirm(true);
  assert(await pub);
  assert.deepEqual(
    calls.map((c) => c.name),
    ['save_draft_guarded', 'publish_content_guarded'],
  );
  assert(!ctrl.canPublish.value);
});
test('Selection, refresh, dirty cancellation, operation lock and late result', async (t) => {
  const { ctrl, record, selected, client, scope } = await setup(t);
  const second = { ...record, id: parent, slug: 'other' };
  const records = ref([record, second]);
  const select = () =>
    scope.run(() =>
      mod.useAdminRecordSelection({
        records,
        isBusy: () => ctrl.isBusy.value,
        isDirty: () => ctrl.isDirty.value,
      }),
    );
  mod.__mockRoute.query = { record: 'bad', keep: 'yes' };
  const rail = select();
  await rail.syncSelectionWithRecords(records.value);
  assert.equal(rail.selectedId.value, null);
  assert.equal(rail.requestedMissingId.value, 'bad');
  await rail.selectRecord(id);
  const refresh = select();
  await refresh.syncSelectionWithRecords(records.value);
  assert.equal(refresh.selectedId.value, id);
  assert.equal(mod.__mockRoute.query.keep, 'yes');
  ctrl.localDraft.value.facts.role = 'Unsaved';
  const switchRecord = rail.selectRecord(parent);
  useConfirmDialog().resolveConfirm(false);
  assert(!(await switchRecord));
  let finish;
  client.rpc = () =>
    new Promise((resolve) => {
      finish = resolve;
    });
  const saving = ctrl.saveDraft();
  assert(!(await rail.selectRecord(parent)));
  assert.equal(await ctrl.saveDraft(), null);
  selected.value = second;
  ctrl.syncFromRecord(second);
  await nextTick();
  finish({ error: null });
  await saving;
  assert.equal(ctrl.localSlug.value, 'other');
});
test('Conflict blocks subsequent writes until reload', async (t) => {
  const { client, ctrl } = await setup(t);
  client.rpc = async () => ({ error: { code: '40001', message: 'stale' } });
  ctrl.localDraft.value.facts.role = 'Changed';
  await ctrl.saveDraft();
  assert(ctrl.hasConflict.value);
  assert(!ctrl.canSaveDraft.value && !ctrl.canPublish.value);
});
test('Read-only gate blocks saves, creates and publication', async (t) => {
  const locked = await loadPortfolioHarness({ gateEnabled: false });
  t.after(locked.cleanup);
  const { ctrl, calls } = await setup(t, row(), locked.mod);
  ctrl.localDraft.value.facts.role = 'Local only';
  assert.equal(await ctrl.saveDraft(), null);
  assert.equal(await ctrl.publishCurrent(), null);
  await assert.rejects(
    locked.mod.contentService.createCmsDraft(table, { draftData: editor.initialStudy() }),
  );
  assert.deepEqual(calls, []);
});
test('Empty or repeated record parameter never selects a default', async (t) => {
  const { scope, record } = await setup(t);
  const rail = scope.run(() =>
    mod.useAdminRecordSelection({
      strictRecordParam: true,
      records: ref([record]),
      isBusy: () => false,
      isDirty: () => false,
    }),
  );
  for (const raw of [null, '', [id, id]]) {
    mod.__mockRoute.query = { record: raw };
    await rail.syncSelectionWithRecords([record]);
    assert(rail.requestedMissingId.value);
    assert.equal(rail.selectedRecord.value, null);
  }
});
test('Discard, unpublish, archive and delete use guarded UUID and version contracts', async (t) => {
  const { calls, record } = await setup(t);
  await service.discardCmsDraft(table, { ...record, hasUnpublishedChanges: true });
  await service.unpublishCmsRecord(table, record);
  await service.archiveCmsRecord(table, record);
  await service.deleteCmsRecord(table, { ...record, status: 'archived' });
  assert.deepEqual(
    calls.map((c) => c.name),
    [
      'discard_draft_guarded',
      'unpublish_content_guarded',
      'archive_content_guarded',
      'delete_content_guarded',
    ],
  );
});
test('Network uncertainty locks writes without automatic retry', async (t) => {
  const { ctrl, client } = await setup(t);
  let requests = 0;
  client.rpc = async () => {
    requests++;
    throw new TypeError('Failed to fetch');
  };
  ctrl.localDraft.value.facts.role = 'Not verified';
  await ctrl.saveDraft();
  assert(ctrl.hasUncertainOutcome.value);
  await ctrl.saveDraft();
  assert.equal(requests, 1);
});


function creationFixture(response = async () => { throw new Error('Network timeout'); }) {
  const flow = mod.useStudyCreation();
  const project = { id: parent, publishedSlug: 'payment-platform' };
  const calls = [];
  const selected = [];
  mod.setMockClient({
    rpc(name, args) {
      calls.push(args.p_extra);
      return response();
    },
    from() {
      return {
        select() { return this; },
        eq() { return this; },
        single() { return { data: null }; },
      };
    },
  });
  const select = async value => { selected.push(value); };
  const attempt = () => flow.create(project, select);
  return { flow, calls, project, selected, attempt, select };
}
test('A1 lost response preserves immutable intent and blocks conflicting writes', async t => {
  const { ctrl, record, scope } = await setup(t);
  const { flow, attempt, project } = creationFixture();
  const request = attempt();
  project.publishedSlug = 'changed';
  await request;
  assert.deepEqual(flow.pending.value, { projectId: parent, slug: 'payment-platform' });
  const locked = scope.run(() => mod.useCmsRecordController({
    table, selectedRecord: ref(record), writesLocked: () => !!flow.pending.value,
    onRecordUpdated: assert.fail,
  }));
  locked.syncFromRecord(record);
  locked.localDraft.value.facts.role = 'Updated role';
  assert(!locked.canSaveDraft.value);
  assert.equal(await locked.saveDraft(), null);
  assert(!ctrl.isBusy.value);
});
test('A2 retry blocked until inventory reconciliation', async () => {
  const { attempt, calls } = creationFixture();
  await attempt();
  await attempt();
  assert.equal(calls.length, 1);
});
test('A3 failed and truncated inventories keep the lock', async () => {
  const { flow, attempt, select } = creationFixture();
  await attempt();
  const client = { from: () => ({ select: () => ({ order: () => ({ data: [], count: 1 }) }) }) };
  await assert.rejects(service.fetchCmsRecords(table, client, true));
  await assert.rejects(flow.reconcile([], [], select));
  assert(flow.pending.value);
});
test('A4 reconcile by immutable project even if slug changed', async () => {
  const { flow, attempt, project, selected, select } = creationFixture();
  await attempt();
  await flow.reconcile([{ id: 'other', slug: project.publishedSlug }, { projectId: parent, id, slug: 'changed' }], [project], select);
  assert.deepEqual(selected, [id]);
  assert.equal(flow.pending.value, null);
});
test('A5 verified absence unlocks without selecting or retrying', async () => {
  const { flow, attempt, project, selected, select, calls } = creationFixture();
  await attempt();
  await flow.reconcile([], [project], select);
  assert.deepEqual(selected, []);
  assert.equal(calls.length, 1);
  assert.equal(flow.pending.value, null);
});
test('A6 explicit validation rejection allows manual correction', async () => {
  const { flow, calls, attempt, project } = creationFixture(async () => ({ error: { code: '22023' } }));
  await assert.rejects(attempt());
  project.publishedSlug = 'corrected';
  await assert.rejects(attempt());
  assert.equal(flow.pending.value, null);
  assert.equal(calls[1].slug, 'corrected');
});
test('A7 missing RPC identity and failed post-write lookup are ambiguous', async () => {
  for (const data of [null, { id: 'invalid' }, { id, table: 'projects' }, { id }]) {
    const { flow, attempt, selected } = creationFixture(async () => ({ data }));
    await attempt();
    assert(flow.pending.value);
    assert.deepEqual(selected, []);
  }
});
test('A8 synchronous double click sends only one request', async () => {
  const { calls, attempt } = creationFixture();
  await Promise.all([attempt(), attempt()]);
  assert.equal(calls.length, 1);
});

function removal(value = ['one', 'two'], index = 0) {
  const state = { value, parent: {}, keys: ['a', 'b'].slice(0, value.length), epoch: 0 };
  const { promise, resolve } = Promise.withResolvers();
  const done = editor.removeStudyField(() => ({ ...state }), index ?? undefined, 'chapters',
    () => promise, () => { state.value = undefined; });
  return { state, finish: async (accepted = true) => { resolve(accepted); await done; } };
}
test('B1 reordered array removes only the intended key', async () => {
  const { state, finish } = removal();
  state.value.reverse();
  state.keys.reverse();
  await finish();
  assert.deepEqual(state.value, ['two']);
  assert.deepEqual(state.keys, ['b']);
});
test('B2 missing key aborts even with a replacement in the same slot', async () => {
  const { state, finish } = removal();
  state.keys[0] = 'replacement';
  await finish();
  assert.equal(state.value.length, 2);
});
test('B3 disposed record rejects stale confirmation', async () => {
  const { state, finish } = removal();
  state.epoch++;
  await finish();
  assert.equal(state.value.length, 2);
});
test('B4 equal optional field on a different parent survives', async () => {
  const { state, finish } = removal('identical', null);
  state.parent = {};
  await finish();
  assert.equal(state.value, 'identical');
});
test('B5 cancellation preserves item and keys', async () => {
  const { state, finish } = removal();
  await finish(false);
  assert.deepEqual(state.keys, ['a', 'b']);
  assert.deepEqual(state.value, ['one', 'two']);
});
test('B6 minimum rechecked at confirmation', async () => {
  const { state, finish } = removal();
  state.keys.pop();
  state.value.pop();
  await finish();
  assert.deepEqual(state.value, ['one']);
});
test('B7 equal values have distinct movable identities', async () => {
  const { state, finish } = removal(['same', 'same']);
  state.keys.reverse();
  await finish();
  assert.deepEqual(state.keys, ['b']);
});
test('C1 M008-compatible URL matrix for both case study image fields', () => {
  for (const [src, allowed, database = allowed] of imageCases) {
    const data = row().draft_data;
    data.cover.heroImage = src;
    data.chapters[0].media = { layout: 'full', items: [{ src, alt: 'Cover' }] };
    const result = service.validateCmsPayload(table, data);
    assert.equal(result.valid, allowed, src);
    if (allowed) assert(database);
    else for (const key of ['cover.heroImage', 'chapters.0.media.items.0.src']) assert(result.fieldErrors[key], key);
  }
});
test('C2 preview predicate rejects every invalid image before rendering', () => {
  for (const [url, expected] of imageCases) assert.equal(editor.safeStudyImage(url), expected, url);
});
test('C3 all canonical images, anchors and chapter counts survive', () => {
  let count = 0;
  for (const { slug, ...data } of Object.values(CASE_STUDIES_BY_SLUG)) {
    const before = structuredClone(data);
    assert(service.validateCmsPayload(table, data, { slug }).valid);
    if (data.cover.heroImage) assert(editor.safeStudyImage(data.cover.heroImage));
    for (const chapter of data.chapters) {
      count++;
      for (const item of chapter.media?.items ?? []) assert(editor.safeStudyImage(item.src));
    }
    assert.deepEqual(data, before);
  }
  assert.equal(count, 26);
});

test('Confirmed hidden draft selects the matching record only', async t => {
  const raw = { ...row(), status: 'draft', is_visible: false };
  const { calls } = await setup(t, raw);
  const project = { id: parent, publishedSlug: raw.slug };
  const flow = mod.useStudyCreation();
  const selected = [];
  await flow.create(project, async record => { selected.push(record.id); });
  assert.deepEqual(selected, [id]);
  assert.equal(flow.pending.value, null);
  raw.project_id = id;
  await flow.create(project, async record => { selected.push(record.id); });
  assert.deepEqual(selected, [id]);
  assert(flow.pending.value);
  assert.equal(calls.length, 2);
});
