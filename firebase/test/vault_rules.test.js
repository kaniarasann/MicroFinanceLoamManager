// Vault run (Task 4): rules for the five owner-only `vault*` collections,
// the company `vaultEnabled` / `defaultBankAccountId` fields, the optional
// tx `accountId` (Gate 1: collectors stamp the default bank at save time),
// and the 12 Vault activity types. Every collection × owner / collector /
// non-member × get / list / create / update / delete, plus the shape,
// reversal (`rev-` id), activity pairing and start-date checks.
// The exact Dart maps are replayed in vault_fixture.test.js.
// Run: `npm test` from firebase/.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'VAULT';
const OWNER = 'ravi';
const COLLECTOR = 'suresh';
const STRANGER = 'stranger';
const START = '2026-04-01';
const T0 = Timestamp.fromDate(new Date('2026-12-17T04:30:00Z'));

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const p = (path) => (path === '' ? `companies/${CID}` : `companies/${CID}/${path}`);
const roleOf = (uid) => (uid === OWNER ? 'owner' : 'collector');

// ------------------------------------------------------------ doc builders
// Field names and omissions follow the freezed models' toJson
// (lib/domain/models/vault_*.dart): no `id`, unset optionals omitted.

const stamps = (uid, activityId) => ({
  activityId, recordedBy: uid, recordedByName: uid, recordedAt: serverTimestamp(),
  clientRecordedAt: T0, deviceId: 'dev-1', schemaVersion: 1,
});
const storedStamps = (activityId) => ({ ...stamps(OWNER, activityId), recordedAt: T0 });

const activity = (uid, type, over = {}) => ({
  type, categories: ['money'], actorUid: uid, actorName: uid, actorRole: roleOf(uid),
  occurredAt: T0, recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'vault', subjectId: 'main', subjectLabel: 'Vault', schemaVersion: 1,
  ...over,
});

const settingsDoc = (uid, act, over = {}) => ({ startOn: START, ...stamps(uid, act), ...over });
const accountDoc = (uid, act, over = {}) => ({
  kind: 'bank', name: 'Axis Current', nameLower: 'axis current', last4: '1234', archived: false,
  ...stamps(uid, act), ...over,
});
const entryDoc = (uid, act, over = {}) => ({
  type: 'capitalAdded', amountPaise: 10000000, on: '2026-06-01', accountId: 'cash',
  ...stamps(uid, act), ...over,
});
const lenderDoc = (uid, act, over = {}) => ({
  name: 'Ramesh Capital', nameLower: 'ramesh capital', phoneE164: '+919845012890',
  interestType: 'monthlyOnOutstanding', dueDay: 1, rates: [{ from: START, rateBps: 150 }],
  openingPrincipalPaise: 0, openingOriginalPaise: 0, ...stamps(uid, act), ...over,
});
const categoryDoc = (uid, act, over = {}) => ({
  name: 'Diesel', nameLower: 'diesel', ...stamps(uid, act), ...over,
});

// LedgerTransaction.toJson of a live tx (accountId omitted when null).
const txDoc = (uid, over = {}) => ({
  contractId: 'c1', borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 1,
  contractActive: true, type: 'payment', amountPaise: 100000, paidOn: '2026-12-17',
  mode: 'upi', reference: null, note: null, reversesTxId: null, relatedContractId: null,
  rescheduleInfo: null, origin: 'live', openingBalance: false,
  recordedBy: uid, recordedByName: uid, recordedAt: serverTimestamp(),
  clientRecordedAt: T0, deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});

let seq = 0;
const newAct = () => `act-${++seq}`;

/**
 * One batch as `uid`: `ops(actId)` returns [op, path, data] triples; when
 * `actType` is set, the paired activity doc is added to the batch.
 */
const write = (uid, actType, ops, actOver = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  const act = newAct();
  for (const [op, path, data] of ops(act)) {
    if (op === 'set') b.set(doc(f, p(path)), data);
    else if (op === 'update') b.update(doc(f, p(path)), data);
    else if (op === 'delete') b.delete(doc(f, p(path)));
  }
  if (actType) b.set(doc(f, p(`activity/${act}`)), activity(uid, actType, actOver));
  return b.commit();
};
const create = (uid, actType, path, build, actOver) =>
  write(uid, actType, (a) => [['set', path, build(uid, a)]], actOver);
const dropUndefined = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined));
const entry = (uid, id, over, actType = 'vaultEntryRecorded') =>
  create(uid, actType, `vaultEntries/${id}`, (u, a) => dropUndefined(entryDoc(u, a, over)));

// ------------------------------------------------------------ seed

const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: T0, schemaVersion: 1,
});
const companyDoc = (over = {}) => ({
  name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
  ownerUids: [OWNER], nextLoanNo: 2, createdBy: OWNER, createdAt: T0, schemaVersion: 1,
  vaultEnabled: true, defaultBankAccountId: 'hdfc', ...over,
});

async function seed({ vault = true } = {}) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    const put = (path, data) => setDoc(doc(f, p(path)), data);
    const co = companyDoc();
    if (!vault) { delete co.vaultEnabled; delete co.defaultBankAccountId; }
    await put('', co);
    await put(`members/${OWNER}`, member(OWNER, 'owner'));
    await put(`members/${COLLECTOR}`, member(COLLECTOR, 'collector'));
    await put('contracts/c1', {
      borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 1, status: 'active',
      origin: 'standard', sanctionedPaise: 1000000, upfrontPaise: 0,
      netDisbursedPaise: 1000000, installmentPaise: 100000, baseInstallmentCount: 10,
      frequency: 'weekly', firstDueDate: '2026-12-07', disbursedOn: '2026-11-30',
      totalPaidPaise: 0, totalWaivedPaise: 0, createdBy: OWNER, createdAt: T0, schemaVersion: 1,
    });
    await put('transactions/tx-old', { ...txDoc(OWNER), recordedAt: T0 });
    if (!vault) return;
    await put('vaultSettings/main', { startOn: START, ...storedStamps('act-setup') });
    const acct = (kind, name, over = {}) => ({
      kind, name, nameLower: name.toLowerCase(), archived: false,
      ...storedStamps('act-setup'), ...over,
    });
    await put('vaultAccounts/cash', acct('cash', 'Cash'));
    await put('vaultAccounts/hdfc', acct('bank', 'HDFC Current', { last4: '4521' }));
    await put('vaultAccounts/icici', acct('bank', 'ICICI Savings'));
    await put('vaultAccounts/sbi', acct('bank', 'SBI Old', { archived: true }));
    await put('vaultLenders/len1', { ...lenderDoc(OWNER, 'act-l'), recordedAt: T0 });
    await put('vaultCategories/cat1', { ...categoryDoc(OWNER, 'act-c'), recordedAt: T0 });
    const stored = (over) => ({ ...entryDoc(OWNER, 'act-e', over), recordedAt: T0 });
    await put('vaultEntries/e-open', stored({ type: 'openingCapital', on: START, amountPaise: 50000000 }));
    await put('vaultEntries/e1', stored({ type: 'expense', amountPaise: 300000, categoryId: 'fuel' }));
    await put('vaultEntries/e-xfer', stored({ type: 'transfer', amountPaise: 20000000, toAccountId: 'hdfc' }));
    await put('vaultEntries/e-done', stored({ type: 'withdrawal', amountPaise: 100000 }));
    await put('vaultEntries/rev-e-done', stored({
      type: 'reversal', amountPaise: 100000, reversesEntryId: 'e-done', reason: 'Twice',
      on: '2026-06-02',
    }));
    await put('activity/act-setup', { ...activity(OWNER, 'vaultSetUp'), recordedAt: T0 });
  });
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-vault',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await seed(); });

// ------------------------------------------------------------ matrix

const COLLECTIONS = {
  vaultSettings: {
    existing: 'main',
    // Create needs a company without a Vault: see "set-up" below. Here the
    // doc exists, so a create is a set over it (an update), denied.
    create: null,
    update: (uid) => write(uid, 'vaultStartChanged', (a) => [
      ['set', 'vaultSettings/main', settingsDoc(uid, a, { startOn: '2026-05-01' })]]),
  },
  vaultAccounts: {
    existing: 'hdfc',
    create: (uid) => create(uid, 'vaultAccountAdded', 'vaultAccounts/axis', accountDoc),
    update: (uid) => updateDoc(doc(as(uid), p('vaultAccounts/hdfc')), {
      name: 'HDFC Main', nameLower: 'hdfc main', updatedAt: serverTimestamp(), updatedBy: uid,
    }),
  },
  vaultEntries: {
    existing: 'e1',
    create: (uid) => entry(uid, 'e-new', {}),
    update: (uid) => updateDoc(doc(as(uid), p('vaultEntries/e1')), { note: 'Fixed' }),
  },
  vaultLenders: {
    existing: 'len1',
    create: (uid) => create(uid, 'lenderAdded', 'vaultLenders/len2', lenderDoc,
      { subjectKind: 'lender', subjectId: 'len2' }),
    update: (uid) => updateDoc(doc(as(uid), p('vaultLenders/len1')), {
      name: 'Ramesh Capital Pvt', nameLower: 'ramesh capital pvt',
      updatedAt: serverTimestamp(), updatedBy: uid,
    }),
  },
  vaultCategories: {
    existing: 'cat1',
    create: (uid) => create(uid, 'vaultCategoryAdded', 'vaultCategories/cat2', categoryDoc),
    update: (uid) => updateDoc(doc(as(uid), p('vaultCategories/cat1')), { name: 'Petrol' }),
  },
};
// Updates the owner may make (entries and categories are immutable).
const OWNER_UPDATE_OK = new Set(['vaultSettings', 'vaultAccounts', 'vaultLenders']);

describe('Vault collections × role × operation', () => {
  for (const [col, spec] of Object.entries(COLLECTIONS)) {
    describe(col, () => {
      it('owner: get + list allowed', async () => {
        await assertSucceeds(getDoc(doc(as(OWNER), p(`${col}/${spec.existing}`))));
        await assertSucceeds(getDocs(collection(as(OWNER), p(col))));
      });
      for (const uid of [COLLECTOR, STRANGER]) {
        it(`${uid === COLLECTOR ? 'collector' : 'non-member'}: get, list, create, update, delete all denied`, async () => {
          await assertFails(getDoc(doc(as(uid), p(`${col}/${spec.existing}`))));
          await assertFails(getDocs(collection(as(uid), p(col))));
          if (spec.create) await assertFails(spec.create(uid));
          await assertFails(spec.update(uid));
          await assertFails(deleteDoc(doc(as(uid), p(`${col}/${spec.existing}`))));
        });
      }
      if (spec.create) {
        it('owner: create allowed', async () => { await assertSucceeds(spec.create(OWNER)); });
      }
      it(`owner: update ${OWNER_UPDATE_OK.has(col) ? 'allowed (allow-listed fields)' : 'denied (immutable)'}`, async () => {
        if (OWNER_UPDATE_OK.has(col)) await assertSucceeds(spec.update(OWNER));
        else await assertFails(spec.update(OWNER));
      });
      it('owner: delete denied', async () => {
        await assertFails(deleteDoc(doc(as(OWNER), p(`${col}/${spec.existing}`))));
      });
    });
  }
});

// ------------------------------------------------------------ set-up + company

const setUpOps = (uid, a, { company = { vaultEnabled: true, defaultBankAccountId: 'hdfc' },
  settings = {}, skip = [] } = {}) => [
  ['set', 'vaultSettings/main', settingsDoc(uid, a, settings)],
  ['update', '', company],
  ['set', 'vaultAccounts/cash', accountDoc(uid, a, { kind: 'cash', name: 'Cash', nameLower: 'cash', last4: undefined })],
  ['set', 'vaultAccounts/hdfc', accountDoc(uid, a, { name: 'HDFC Current', nameLower: 'hdfc current' })],
  ['set', 'vaultEntries/o-cash', entryDoc(uid, a, { type: 'openingCapital', on: START, amountPaise: 50000000 })],
  ['set', 'vaultEntries/o-hdfc', entryDoc(uid, a, { type: 'openingCapital', on: START, accountId: 'hdfc', amountPaise: 200000000 })],
].filter(([, path]) => !skip.includes(path))
  .map(([op, path, data]) => [op, path, Object.fromEntries(Object.entries(data).filter(([, v]) => v !== undefined))]);

describe('Vault set-up (company without a Vault)', () => {
  beforeEach(async () => { await seed({ vault: false }); });

  it('owner: one batch (settings + company flags + accounts + opening + vaultSetUp) allowed', async () => {
    await assertSucceeds(write(OWNER, 'vaultSetUp', (a) => setUpOps(OWNER, a)));
  });
  it('owner: the largest set-up (Cash + maxSetUpBanks = 10 banks, each with an opening) is ONE allowed batch', async () => {
    // Checks the batch SHAPE at the set-up cap. The emulator does not enforce
    // production's per-batch lookup budget (20): a 25-bank batch passes here
    // too, so the budget itself needs a live set-up check.
    await assertSucceeds(write(OWNER, 'vaultSetUp', (a) => {
      const ops = setUpOps(OWNER, a, { company: { vaultEnabled: true, defaultBankAccountId: 'b1' } })
        .filter(([, path]) => !path.endsWith('hdfc'));
      for (let i = 1; i <= 10; i++) {
        ops.push(['set', `vaultAccounts/b${i}`, accountDoc(OWNER, a, { name: `QA Bank ${i}`, nameLower: `qa bank ${i}` })]);
        ops.push(['set', `vaultEntries/o-b${i}`, entryDoc(OWNER, a, {
          type: 'openingCapital', on: START, accountId: `b${i}`, amountPaise: 100000 * i,
        })]);
      }
      return ops;
    }));
  });
  it('collector / non-member: the same batch denied', async () => {
    for (const uid of [COLLECTOR, STRANGER]) {
      await assertFails(write(uid, 'vaultSetUp', (a) => setUpOps(uid, a)));
    }
  });
  it('settings without vaultEnabled on the company is denied', async () => {
    await assertFails(write(OWNER, 'vaultSetUp', (a) => setUpOps(OWNER, a, { skip: [''] })));
  });
  it('vaultEnabled on without settings / Cash is denied', async () => {
    await assertFails(write(OWNER, 'vaultSetUp', (a) => [['update', '', { vaultEnabled: true }]]));
    await assertFails(write(OWNER, 'vaultSetUp', (a) => setUpOps(OWNER, a, {
      skip: ['vaultAccounts/cash', 'vaultEntries/o-cash'],
    })));
  });
  it('a start date in the future is denied', async () => {
    await assertFails(write(OWNER, 'vaultSetUp', (a) => setUpOps(OWNER, a, {
      settings: { startOn: '2099-04-01' },
    })));
  });
  it('the wrong activity type (or none) is denied', async () => {
    await assertFails(write(OWNER, 'vaultEntryRecorded', (a) => setUpOps(OWNER, a)));
    await assertFails(write(OWNER, null, (a) => setUpOps(OWNER, a)));
  });
  it('settings under an id other than main is denied', async () => {
    await assertFails(write(OWNER, 'vaultSetUp', (a) => [
      ...setUpOps(OWNER, a),
      ['set', 'vaultSettings/other', settingsDoc(OWNER, a)],
    ]));
  });
  it('accounts, lenders and categories before set-up are denied', async () => {
    await assertFails(create(OWNER, 'vaultAccountAdded', 'vaultAccounts/axis', accountDoc));
    await assertFails(create(OWNER, 'lenderAdded', 'vaultLenders/l9', lenderDoc));
    await assertFails(create(OWNER, 'vaultCategoryAdded', 'vaultCategories/c9', categoryDoc));
  });
  it('a default bank that is not created in the batch is denied', async () => {
    await assertFails(write(OWNER, 'vaultSetUp', (a) => setUpOps(OWNER, a, {
      company: { vaultEnabled: true, defaultBankAccountId: 'axis' },
    })));
  });
  it('a stamped tx before set-up names no existing account: denied unless `cash`', async () => {
    await assertFails(setDoc(doc(as(COLLECTOR), p('transactions/t1')), txDoc(COLLECTOR, { accountId: 'hdfc' })));
    await assertSucceeds(setDoc(doc(as(COLLECTOR), p('transactions/t2')), txDoc(COLLECTOR, { accountId: 'cash', mode: 'cash' })));
  });
});

describe('Company Vault fields', () => {
  const co = (uid, data) => updateDoc(doc(as(uid), p('')), data);
  it('collectors can read vaultEnabled / defaultBankAccountId on the company doc', async () => {
    await assertSucceeds(getDoc(doc(as(COLLECTOR), p(''))));
  });
  it('vaultEnabled never goes true → false (or is removed)', async () => {
    await assertFails(co(OWNER, { vaultEnabled: false }));
    await assertFails(co(OWNER, { vaultEnabled: deleteField() }));
    await assertFails(co(OWNER, { vaultEnabled: 'yes' }));
  });
  it('owner: default bank → another unarchived bank, or null, allowed', async () => {
    await assertSucceeds(co(OWNER, { defaultBankAccountId: 'icici' }));
    await assertSucceeds(co(OWNER, { defaultBankAccountId: null }));
  });
  it('default bank → archived bank, Cash, or an unknown id is denied', async () => {
    await assertFails(co(OWNER, { defaultBankAccountId: 'sbi' }));
    await assertFails(co(OWNER, { defaultBankAccountId: 'cash' }));
    await assertFails(co(OWNER, { defaultBankAccountId: 'nope' }));
    await assertFails(co(OWNER, { defaultBankAccountId: 42 }));
  });
  it('collector cannot change the default bank', async () => {
    await assertFails(co(COLLECTOR, { defaultBankAccountId: 'icici' }));
  });
  it('a new company cannot start with a Vault', async () => {
    const f = as('newbie');
    const mk = (extra) => {
      const b = writeBatch(f);
      b.set(doc(f, 'companies/NEWCO'), {
        name: 'New Co', nameLower: 'new co', city: null, phoneE164: null,
        ownerUids: ['newbie'], nextLoanNo: 1, createdBy: 'newbie', createdAt: T0,
        schemaVersion: 1, ...extra,
      });
      b.set(doc(f, 'companies/NEWCO/members/newbie'), {
        ...member('newbie', 'owner'),
      });
      return b.commit();
    };
    await assertFails(mk({ vaultEnabled: true }));
    await assertFails(mk({ defaultBankAccountId: 'hdfc' }));
    await assertSucceeds(mk({}));
  });
});

// ------------------------------------------------------------ settings

describe('vaultSettings updates (start date change)', () => {
  const change = (over, actType = 'vaultStartChanged') => write(OWNER, actType, (a) => [
    ['set', 'vaultSettings/main', settingsDoc(OWNER, a, over)]]);
  it('owner: start date change with a vaultStartChanged activity allowed', async () => {
    await assertSucceeds(change({ startOn: '2026-09-15' }));
  });
  it('without a new activity, with the wrong type, or with an extra key: denied', async () => {
    await assertFails(updateDoc(doc(as(OWNER), p('vaultSettings/main')), { startOn: '2026-09-15' }));
    await assertFails(change({ startOn: '2026-09-15' }, 'vaultSetUp'));
    await assertFails(change({ startOn: '2026-09-15', vaultEnabled: true }));
    await assertFails(change({ startOn: 'Sep 15' }));
    await assertFails(change({ startOn: '2099-01-01' }));
  });
});

// ------------------------------------------------------------ accounts

describe('vaultAccounts shape + edits', () => {
  const add = (id, over) => create(OWNER, 'vaultAccountAdded', `vaultAccounts/${id}`,
    (u, a) => accountDoc(u, a, over));
  const edit = (id, data, uid = OWNER) => updateDoc(doc(as(uid), p(`vaultAccounts/${id}`)),
    { updatedAt: serverTimestamp(), updatedBy: uid, ...data });
  it('a bank without last4 is allowed; the wrong activity type is denied', async () => {
    const { last4, ...noLast4 } = accountDoc(OWNER, 'x');
    await assertSucceeds(create(OWNER, 'vaultAccountAdded', 'vaultAccounts/b1',
      (u, a) => ({ ...noLast4, ...stamps(u, a) })));
    await assertFails(create(OWNER, 'vaultEntryRecorded', 'vaultAccounts/b2', accountDoc));
  });
  it('bad shapes are denied', async () => {
    await assertFails(add('b3', { kind: 'cash' }));
    await assertFails(add('b4', { name: '' }));
    await assertFails(add('b5', { name: 'x'.repeat(41) }));
    await assertFails(add('b6', { last4: '12a4' }));
    await assertFails(add('b7', { last4: '12345' }));
    await assertFails(add('b8', { archived: true }));
    await assertFails(add('b9', { balancePaise: 0 }));
    await assertFails(add('b10', { kind: 'wallet' }));
    await assertFails(add('b11', { updatedBy: OWNER }));
  });
  it('archive a non-default bank allowed; un-archive allowed', async () => {
    await assertSucceeds(edit('icici', { archived: true }));
    await assertSucceeds(edit('sbi', { archived: false }));
  });
  it('archive the default bank denied, unless the same batch moves the default', async () => {
    await assertFails(edit('hdfc', { archived: true }));
    await assertSucceeds(write(OWNER, 'vaultAccountArchived', () => [
      ['update', '', { defaultBankAccountId: 'icici' }],
      ['update', 'vaultAccounts/hdfc', { archived: true, updatedAt: serverTimestamp(), updatedBy: OWNER }],
    ]));
  });
  it('Cash cannot be archived or get last4; it can be renamed', async () => {
    await assertFails(edit('cash', { archived: true }));
    await assertFails(edit('cash', { last4: '1111' }));
    await assertSucceeds(edit('cash', { name: 'Cash box', nameLower: 'cash box' }));
  });
  it('kind, activity and create stamps are frozen; edit stamps are required', async () => {
    await assertFails(edit('hdfc', { kind: 'cash' }));
    await assertFails(edit('hdfc', { activityId: 'act-x' }));
    await assertFails(edit('hdfc', { recordedBy: 'someone-else', recordedAt: serverTimestamp() }));
    await assertFails(edit('hdfc', { name: 'x', updatedBy: 'someone' }));
    await assertFails(updateDoc(doc(as(OWNER), p('vaultAccounts/hdfc')), { name: 'x', nameLower: 'x' }));
  });
  it('clearing last4 is allowed', async () => {
    await assertSucceeds(edit('hdfc', { last4: deleteField() }));
  });
});

// ------------------------------------------------------------ entries

describe('vaultEntries shape, links and dates', () => {
  it('each regular type with its link is allowed', async () => {
    await assertSucceeds(entry(OWNER, 'n1', { type: 'withdrawal', note: 'Draw' }));
    await assertSucceeds(entry(OWNER, 'n2', { type: 'expense', categoryId: 'cat1' }));
    await assertSucceeds(entry(OWNER, 'n3', { type: 'expense', categoryId: 'other', note: 'Courier' }));
    await assertSucceeds(entry(OWNER, 'n4', { type: 'lenderReceived', lenderId: 'len1', accountId: 'hdfc' }));
    await assertSucceeds(entry(OWNER, 'n5', { type: 'transfer', toAccountId: 'icici' }, 'vaultTransferRecorded'));
    await assertSucceeds(entry(OWNER, 'n6', { type: 'openingCapital', on: START }));
    await assertSucceeds(entry(OWNER, 'n7', { accountId: 'sbi' }));
  });
  it('date bounds: before the start, in the future, or not a civil date: denied', async () => {
    await assertFails(entry(OWNER, 'd1', { on: '2026-03-31' }));
    await assertFails(entry(OWNER, 'd2', { on: '2099-01-01' }));
    await assertFails(entry(OWNER, 'd3', { on: '1 Jun 2026' }));
    await assertSucceeds(entry(OWNER, 'd4', { on: START }));
  });
  it('opening capital must sit exactly at the Vault start', async () => {
    await assertFails(entry(OWNER, 'o1', { type: 'openingCapital', on: '2026-06-01' }));
  });
  it('amount must be an int > 0', async () => {
    await assertFails(entry(OWNER, 'a1', { amountPaise: 0 }));
    await assertFails(entry(OWNER, 'a2', { amountPaise: -100 }));
    await assertFails(entry(OWNER, 'a3', { amountPaise: 100.5 }));
  });
  it('unknown account, unknown type, extra key, long note: denied', async () => {
    await assertFails(entry(OWNER, 'u1', { accountId: 'nope' }));
    await assertFails(entry(OWNER, 'u2', { type: 'loanPayout' }));
    await assertFails(entry(OWNER, 'u3', { balancePaise: 1 }));
    await assertFails(entry(OWNER, 'u4', { note: 'x'.repeat(201) }));
    await assertFails(entry(OWNER, 'u5', { note: '   ' }));
  });
  it('transfer: needs a different, existing destination', async () => {
    await assertFails(entry(OWNER, 't1', { type: 'transfer' }, 'vaultTransferRecorded'));
    await assertFails(entry(OWNER, 't2', { type: 'transfer', toAccountId: 'cash' }, 'vaultTransferRecorded'));
    await assertFails(entry(OWNER, 't3', { type: 'transfer', toAccountId: 'nope' }, 'vaultTransferRecorded'));
    await assertFails(entry(OWNER, 't4', { type: 'transfer', toAccountId: 'hdfc' }, 'vaultEntryRecorded'));
    await assertFails(entry(OWNER, 't5', { toAccountId: 'hdfc' }));
  });
  it('lender types need an existing lender; others carry none', async () => {
    for (const type of ['lenderReceived', 'lenderPrincipalRepaid', 'lenderInterestPaid']) {
      await assertFails(entry(OWNER, `l-${type}-1`, { type }));
      await assertFails(entry(OWNER, `l-${type}-2`, { type, lenderId: 'nope' }));
      await assertSucceeds(entry(OWNER, `l-${type}-3`, { type, lenderId: 'len1' }));
    }
    await assertFails(entry(OWNER, 'l4', { lenderId: 'len1' }));
  });
  it('expense needs a preset or stored category; `other` needs a note; others carry none', async () => {
    await assertFails(entry(OWNER, 'x1', { type: 'expense' }));
    await assertFails(entry(OWNER, 'x2', { type: 'expense', categoryId: 'nope' }));
    await assertFails(entry(OWNER, 'x3', { type: 'expense', categoryId: 'other' }));
    await assertFails(entry(OWNER, 'x4', { categoryId: 'fuel' }));
    for (const id of ['fuel', 'salary', 'rent', 'phone', 'travel', 'bankCharges', 'stationery']) {
      await assertSucceeds(entry(OWNER, `x-${id}`, { type: 'expense', categoryId: id }));
    }
  });
  it('activity pairing: missing, wrong type, or pre-existing activity is denied', async () => {
    await assertFails(entry(OWNER, 'p1', {}, null));
    await assertFails(entry(OWNER, 'p2', {}, 'vaultEntryReversed'));
    await assertFails(setDoc(doc(as(OWNER), p('vaultEntries/p3')), entryDoc(OWNER, 'act-setup')));
  });
  it('stamps: recordedBy must be the caller, recordedAt the server time', async () => {
    await assertFails(entry(OWNER, 's1', { recordedBy: 'someone' }));
    await assertFails(entry(OWNER, 's2', { recordedAt: T0 }));
    await assertFails(entry(OWNER, 's3', { clientRecordedAt: '2026-12-17' }));
  });
  it('a regular entry cannot squat a `rev-` id or carry reversal fields', async () => {
    await assertFails(entry(OWNER, 'rev-e-open', {}));
    await assertFails(entry(OWNER, 'r1', { reason: 'Why' }));
    await assertFails(entry(OWNER, 'r2', { reversesEntryId: 'e1' }));
  });
});

describe('vaultEntries reversal (`rev-<originalId>`)', () => {
  const rev = (origId, over = {}, actType = 'vaultEntryReversed', id = `rev-${origId}`) =>
    entry(OWNER, id, {
      type: 'reversal', amountPaise: 300000, accountId: 'cash', reversesEntryId: origId,
      reason: 'Entered twice', on: '2026-06-20', ...over,
    }, actType);
  it('owner: reversing an expense allowed; a second reversal is denied', async () => {
    await assertSucceeds(rev('e1'));
    await assertFails(rev('e1'));
  });
  it('a transfer reversal must copy both accounts', async () => {
    await assertFails(rev('e-xfer', { amountPaise: 20000000 }));
    await assertFails(rev('e-xfer', { amountPaise: 20000000, toAccountId: 'icici' }));
    await assertSucceeds(rev('e-xfer', { amountPaise: 20000000, toAccountId: 'hdfc' }));
  });
  it('amount, account, reason, id and target are checked', async () => {
    await assertFails(rev('e1', { amountPaise: 299999 }));
    await assertFails(rev('e1', { accountId: 'hdfc' }));
    await assertFails(rev('e1', { reason: undefined }));
    await assertFails(rev('e1', { reason: '  ' }));
    await assertFails(rev('e1', { reason: 'x'.repeat(201) }));
    await assertFails(rev('e1', {}, 'vaultEntryReversed', 'rev-other'));
    await assertFails(rev('e1', {}, 'vaultEntryReversed', 'e1-undo'));
    await assertFails(rev('ghost'));
    await assertFails(rev('e1', { categoryId: 'fuel' }));
    await assertFails(rev('e1', {}, 'vaultEntryRecorded'));
    await assertFails(rev('e1', { on: '2026-03-01' }));
  });
  it('a reversal is never dated before its original (e1 is 1 Jun); the same day is fine', async () => {
    await assertFails(rev('e1', { on: '2026-05-31' }));
    await assertFails(rev('e1', { on: '2026-05-01' }));
    await assertSucceeds(rev('e1', { on: '2026-06-01' }));
  });
  it('a reversal of a reversal is denied', async () => {
    await assertFails(rev('rev-e-done', { amountPaise: 100000 }));
  });
  it('correct opening capital: reversal + new opening under one vaultEntryRecorded activity', async () => {
    await assertSucceeds(write(OWNER, 'vaultEntryRecorded', (a) => [
      ['set', 'vaultEntries/rev-e-open', entryDoc(OWNER, a, {
        type: 'reversal', amountPaise: 50000000, reversesEntryId: 'e-open', reason: 'Wrong opening',
        on: '2026-06-20',
      })],
      ['set', 'vaultEntries/o-new', entryDoc(OWNER, a, { type: 'openingCapital', on: START, amountPaise: 45000000 })],
    ]));
  });
});

// ------------------------------------------------------------ lenders

describe('vaultLenders shape + append-only rates', () => {
  const add = (id, over) => create(OWNER, 'lenderAdded', `vaultLenders/${id}`,
    (u, a) => lenderDoc(u, a, over), { subjectKind: 'lender', subjectId: id });
  const edit = (data) => updateDoc(doc(as(OWNER), p('vaultLenders/len1')),
    { updatedAt: serverTimestamp(), updatedBy: OWNER, ...data });
  const R0 = { from: START, rateBps: 150 };
  it('flat lender with opening amounts, and a lender without phone, allowed', async () => {
    await assertSucceeds(add('f1', {
      interestType: 'flatOnOriginal', openingPrincipalPaise: 30000000, openingOriginalPaise: 50000000,
    }));
    const { phoneE164, ...noPhone } = lenderDoc(OWNER, 'x');
    await assertSucceeds(create(OWNER, 'lenderAdded', 'vaultLenders/np',
      (u, a) => ({ ...noPhone, ...stamps(u, a) })));
  });
  it('bad shapes are denied', async () => {
    await assertFails(add('b1', { phoneE164: '9845012890' }));
    await assertFails(add('b2', { rates: [{ from: START, rateBps: 1001 }] }));
    await assertFails(add('b3', { rates: [{ from: START, rateBps: 0 }] }));
    await assertFails(add('b4', { rates: [] }));
    await assertFails(add('b5', { rates: [R0, { from: '2026-05-01', rateBps: 200 }] }));
    await assertFails(add('b6', { dueDay: 0 }));
    await assertFails(add('b7', { dueDay: 32 }));
    await assertFails(add('b8', { interestType: 'compound' }));
    await assertFails(add('b9', { interestType: 'flatOnOriginal', openingPrincipalPaise: 500, openingOriginalPaise: 100 }));
    await assertFails(add('b10', { openingPrincipalPaise: -1 }));
    await assertFails(add('b11', { name: 'x'.repeat(61) }));
    await assertFails(add('b12', { rates: [{ from: START, rateBps: 150, note: 'x' }] }));
    await assertFails(create(OWNER, 'vaultEntryRecorded', 'vaultLenders/b13', lenderDoc));
  });
  it('edit name / phone, append one later rate step: allowed', async () => {
    await assertSucceeds(edit({ phoneE164: deleteField() }));
    await assertSucceeds(edit({ rates: [R0, { from: '2026-07-01', rateBps: 125 }] }));
  });
  it('rates: replace, remove, two at once, or not later: denied', async () => {
    await assertFails(edit({ rates: [{ from: START, rateBps: 200 }] }));
    await assertFails(edit({ rates: [] }));
    await assertFails(edit({ rates: [R0, { from: '2026-07-01', rateBps: 125 }, { from: '2026-08-01', rateBps: 100 }] }));
    await assertFails(edit({ rates: [R0, { from: START, rateBps: 125 }] }));
    await assertFails(edit({ rates: [R0, { from: '2026-07-01', rateBps: 2000 }] }));
  });
  it('interest type, due day and opening amounts are fixed', async () => {
    await assertFails(edit({ interestType: 'flatOnOriginal' }));
    await assertFails(edit({ dueDay: 5 }));
    await assertFails(edit({ openingPrincipalPaise: 100 }));
    await assertFails(updateDoc(doc(as(OWNER), p('vaultLenders/len1')), { name: 'No stamp', nameLower: 'no stamp' }));
  });
});

// ------------------------------------------------------------ categories

describe('vaultCategories', () => {
  const add = (id, over) => create(OWNER, 'vaultCategoryAdded', `vaultCategories/${id}`,
    (u, a) => categoryDoc(u, a, over));
  it('preset ids cannot be stored; bad names are denied', async () => {
    await assertFails(add('fuel', {}));
    await assertFails(add('other', {}));
    await assertFails(add('c2', { name: '' }));
    await assertFails(add('c3', { name: 'x'.repeat(31) }));
    await assertFails(add('c4', { archived: false }));
    await assertFails(create(OWNER, 'vaultEntryRecorded', 'vaultCategories/c5', categoryDoc));
  });
});

// ------------------------------------------------------------ transactions

describe('transactions accountId (Gate 1)', () => {
  const tx = (uid, id, over) => setDoc(doc(as(uid), p(`transactions/${id}`)), txDoc(uid, over));
  it('collector payment stamped with the default bank, cash, or an archived bank: allowed', async () => {
    await assertSucceeds(tx(COLLECTOR, 't1', { accountId: 'hdfc' }));
    await assertSucceeds(tx(COLLECTOR, 't2', { accountId: 'cash', mode: 'cash' }));
    await assertSucceeds(tx(COLLECTOR, 't3', { accountId: 'sbi' }));
    // Not held to the current default (stale cached company doc).
    await assertSucceeds(tx(COLLECTOR, 't4', { accountId: 'icici' }));
  });
  it('payments without accountId are unchanged (both roles)', async () => {
    await assertSucceeds(tx(COLLECTOR, 't5', {}));
    await assertSucceeds(tx(OWNER, 't6', {}));
    await assertSucceeds(tx(OWNER, 't7', { accountId: null }));
  });
  it('owner disbursement stamped cash or a bank: allowed', async () => {
    await assertSucceeds(tx(OWNER, 'd1', { type: 'disbursement', mode: null, accountId: 'cash' }));
    await assertSucceeds(tx(OWNER, 'd2', { type: 'disbursement', mode: null, accountId: 'hdfc' }));
  });
  it('an unknown or non-string accountId is denied (both roles)', async () => {
    await assertFails(tx(COLLECTOR, 'u1', { accountId: 'nope' }));
    await assertFails(tx(OWNER, 'u2', { accountId: 'nope' }));
    await assertFails(tx(COLLECTOR, 'u3', { accountId: 7 }));
  });
  it('collector reversal / reschedule with accountId denied', async () => {
    await assertFails(tx(COLLECTOR, 'r1', { type: 'reversal', reversesTxId: 'tx-old', accountId: 'cash' }));
    await assertFails(tx(COLLECTOR, 'r2', { type: 'reschedule', amountPaise: 0, accountId: 'cash' }));
  });
  it('owner reversal / waiver / rollover settlement with accountId denied; reversal without it allowed', async () => {
    await assertFails(tx(OWNER, 'o1', { type: 'reversal', reversesTxId: 'tx-old', accountId: 'cash' }));
    await assertFails(tx(OWNER, 'o2', { type: 'waiver', note: 'Early close', accountId: 'cash' }));
    await assertFails(tx(OWNER, 'o3', { type: 'rolloverSettlement', accountId: 'cash' }));
    await assertSucceeds(tx(OWNER, 'o4', { type: 'reversal', reversesTxId: 'tx-old' }));
  });
  it('accountId cannot be added to an existing tx', async () => {
    await assertFails(updateDoc(doc(as(OWNER), p('transactions/tx-old')), { accountId: 'cash' }));
  });
  it('a combined payment: one accountId on every part, one batch', async () => {
    const f = as(COLLECTOR);
    const b = writeBatch(f);
    for (const id of ['g1', 'g2', 'g3']) {
      b.set(doc(f, p(`transactions/${id}`)), txDoc(COLLECTOR, { groupId: 'grp-1', accountId: 'hdfc' }));
    }
    await assertSucceeds(b.commit());
  });
});

// ------------------------------------------------------------ activity

describe('Vault activity types', () => {
  const TYPES = ['vaultSetUp', 'vaultStartChanged', 'vaultAccountAdded', 'vaultAccountEdited',
    'vaultAccountArchived', 'vaultDefaultBankChanged', 'vaultEntryRecorded',
    'vaultTransferRecorded', 'vaultEntryReversed', 'lenderAdded', 'lenderEdited',
    'vaultCategoryAdded'];
  const put = (uid, id, type, over = {}) =>
    setDoc(doc(as(uid), p(`activity/${id}`)), activity(uid, type, over));
  for (const type of TYPES) {
    it(`${type}: owner creates (money category); collector and non-member denied`, async () => {
      const kind = type.startsWith('lender') ? 'lender' : 'vault';
      await assertSucceeds(put(OWNER, `a-${type}`, type, { subjectKind: kind }));
      await assertFails(put(COLLECTOR, `c-${type}`, type, { subjectKind: kind }));
      await assertFails(put(STRANGER, `s-${type}`, type, { subjectKind: kind }));
      await assertFails(put(OWNER, `w-${type}`, type, { subjectKind: kind, categories: ['loans'] }));
    });
  }
  it('subjectKind vault / lender accepted; unknown kinds still denied', async () => {
    await assertSucceeds(put(OWNER, 'k1', 'vaultEntryRecorded', { subjectKind: 'lender' }));
    await assertFails(put(OWNER, 'k2', 'vaultEntryRecorded', { subjectKind: 'bank' }));
  });
  it('collectors still cannot read the feed', async () => {
    await assertFails(getDoc(doc(as(COLLECTOR), p('activity/act-setup'))));
  });
});
