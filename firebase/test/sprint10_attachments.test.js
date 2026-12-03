// Sprint 10 (Task 33): `companies/{cid}/attachments` metadata, the borrower
// `location` map, and the three new activity types. Payloads mirror the
// freezed `Attachment` / `BorrowerLocation` JSON (unset optionals omitted).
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
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S10';
const OTHER = 'S10-OTHER';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => (uid == null
  ? env.unauthenticatedContext().firestore()
  : env.authenticatedContext(uid).firestore());
const p = (col, id, cid = CID) => `companies/${cid}/${col}/${id}`;
const omitUndefined = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined));

const T = new Date(Date.now() + 330 * 60000).toISOString().slice(0, 10);

// ---------------------------------------------------------------- payloads
const company = (owners, name = 'Sri Lakshmi Finance') => ({
  name, nameLower: name.toLowerCase(), city: null, phoneE164: null,
  ownerUids: owners, nextLoanNo: 7, createdBy: owners[0], createdAt: Timestamp.now(),
  schemaVersion: 1,
});
const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
});
const borrower = (createdBy, over = {}) => ({
  name: 'Anita Sharma', nameLower: 'anita sharma', phoneE164: '+919845012890',
  altPhoneE164: null, address: null, notes: null, archived: false,
  createdBy, createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
const contract = (borrowerId, createdBy) => ({
  borrowerId, borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 8, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3660000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3660000, frequency: 'daily', preferredWeekday: null, preferredMonthDay: null,
  installmentPaise: 10000, baseInstallmentCount: 366, firstDueDate: T,
  disbursedOn: T, guarantor: null, notes: null, totalPaidPaise: 0, totalWaivedPaise: 0,
  lastPaymentOn: null, closedAt: null, rolledOverFromContractId: null,
  rolledOverToContractId: null, rolloverSettledPaise: null,
  createdBy, createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
});
const tx = (contractId, borrowerId, recordedBy) => ({
  contractId, borrowerId, borrowerName: 'Anita Sharma', loanNo: 8, contractActive: true,
  type: 'payment', amountPaise: 10000, paidOn: T, mode: 'cash', reference: null, note: null,
  reversesTxId: null, relatedContractId: null, rescheduleInfo: null,
  recordedBy, recordedByName: recordedBy, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
});

// Attachment create payload. `parent` picks the parent ids; `undefined` in
// an override removes a key.
const PARENTS = {
  transaction: { parentKind: 'transaction', parentId: 't1', contractId: 'c1', borrowerId: 'b1', txId: 't1' },
  contract: { parentKind: 'contract', parentId: 'c1', contractId: 'c1', borrowerId: 'b1' },
  borrower: { parentKind: 'borrower', parentId: 'b1', borrowerId: 'b1' },
};
const att = (id, uid, parent = 'transaction', over = {}, cid = CID) => omitUndefined({
  ...PARENTS[parent],
  kind: 'image', contentType: 'image/jpeg', fileName: 'Photo 2026-12-02 14:05.jpg',
  sizeBytes: 250000, caption: 'Receipt', storagePath: `companies/${cid}/attachments/${id}`,
  status: 'pending', removed: false,
  createdBy: uid, createdByName: uid, createdAt: serverTimestamp(),
  clientCreatedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});
const addAtt = (uid, id, parent = 'transaction', over = {}, cid = CID) =>
  setDoc(doc(as(uid), p('attachments', id, cid)), att(id, uid, parent, over, cid));

const markUploaded = (uid, id, over = {}) => updateDoc(doc(as(uid), p('attachments', id)),
  { status: 'uploaded', uploadedAt: serverTimestamp(), ...over });
const removeAtt = (uid, id, over = {}) => updateDoc(doc(as(uid), p('attachments', id)), omitUndefined({
  removed: true, removedBy: uid, removedByName: uid, removedAt: serverTimestamp(),
  removeReason: 'Wrong photo', ...over,
}));

const loc = (uid, over = {}) => omitUndefined({
  lat: 12.971599, lng: 77.594566, accuracyM: 12, capturedAt: Timestamp.now(),
  capturedBy: uid, capturedByName: uid, ...over,
});

// ---------------------------------------------------------------- activity
const activity = (uid, type, categories, over = {}) => omitUndefined({
  type, categories, actorUid: uid, actorName: uid,
  actorRole: uid === 'meena' ? 'collector' : 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'Loan #08 · Anita Sharma',
  contractId: 'c1', borrowerId: 'b1', loanNo: 8, schemaVersion: 1,
  ...over,
});

// ---------------------------------------------------------------- env + seed
beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s10',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

const seed = () => env.withSecurityRulesDisabled(async (ctx) => {
  const f = ctx.firestore();
  await setDoc(doc(f, `companies/${CID}`), company(['ravi', 'asha']));
  await setDoc(doc(f, p('members', 'ravi')), member('ravi', 'owner'));
  await setDoc(doc(f, p('members', 'asha')), member('asha', 'owner'));
  await setDoc(doc(f, p('members', 'meena')), member('meena', 'collector'));
  await setDoc(doc(f, p('members', 'kumar')), member('kumar', 'collector'));
  await setDoc(doc(f, p('borrowers', 'b1')), borrower('ravi'));
  await setDoc(doc(f, p('borrowers', 'b2')), borrower('ravi', { name: 'Ramesh', nameLower: 'ramesh' }));
  await setDoc(doc(f, p('contracts', 'c1')), contract('b1', 'ravi'));
  await setDoc(doc(f, p('contracts', 'c2')), contract('b2', 'ravi'));
  await setDoc(doc(f, p('transactions', 't1')), { ...tx('c1', 'b1', 'meena'), recordedAt: Timestamp.now() });
  await setDoc(doc(f, p('transactions', 't2')), { ...tx('c2', 'b2', 'meena'), recordedAt: Timestamp.now() });
  // Existing attachments: one pending by meena, one pending by ravi.
  await setDoc(doc(f, p('attachments', 'a-meena')), { ...att('a-meena', 'meena'), createdAt: Timestamp.now() });
  await setDoc(doc(f, p('attachments', 'a-ravi')), { ...att('a-ravi', 'ravi', 'contract'), createdAt: Timestamp.now() });
  // zed owns another company and is not a member of CID.
  await setDoc(doc(f, `companies/${OTHER}`), company(['zed']));
  await setDoc(doc(f, p('members', 'zed', OTHER)), member('zed', 'owner'));
});

beforeEach(async () => { await env.clearFirestore(); await seed(); });

// ---------------------------------------------------------------- create
describe('attachments: create by role × parent kind', () => {
  for (const parent of ['transaction', 'contract', 'borrower']) {
    it(`${parent} parent: owner and collector allowed; non-member and signed-out denied`, async () => {
      await assertSucceeds(addAtt('ravi', `o-${parent}`, parent));
      await assertSucceeds(addAtt('meena', `c-${parent}`, parent));
      await assertFails(addAtt('zed', `z-${parent}`, parent));
      await assertFails(setDoc(doc(as(null), p('attachments', `n-${parent}`)),
        att(`n-${parent}`, 'meena', parent)));
    });
  }

  it('a PDF up to 10 MB: allowed; an image over 3 MB or a file over 10 MB: denied', async () => {
    const pdf = { kind: 'pdf', contentType: 'application/pdf', fileName: 'Agreement.pdf' };
    await assertSucceeds(addAtt('meena', 'pdf-max', 'contract', { ...pdf, sizeBytes: 10485760 }));
    await assertFails(addAtt('meena', 'pdf-big', 'contract', { ...pdf, sizeBytes: 10485761 }));
    await assertSucceeds(addAtt('meena', 'img-max', 'contract', { sizeBytes: 3145728 }));
    await assertFails(addAtt('meena', 'img-big', 'contract', { sizeBytes: 3145729 }));
    await assertFails(addAtt('meena', 'zero', 'contract', { sizeBytes: 0 }));
    await assertFails(addAtt('meena', 'float', 'contract', { sizeBytes: 1.5 }));
  });

  it('kind / contentType must be an allowed pair', async () => {
    await assertFails(addAtt('meena', 'k1', 'contract', { contentType: 'application/pdf' }));
    await assertFails(addAtt('meena', 'k2', 'contract', { kind: 'pdf' }));
    await assertFails(addAtt('meena', 'k3', 'contract', { contentType: 'image/png' }));
    await assertFails(addAtt('meena', 'k4', 'contract', { kind: 'video', contentType: 'video/mp4' }));
  });

  it('field limits: fileName ≤ 120, caption ≤ 80, unknown parentKind, extra keys', async () => {
    await assertSucceeds(addAtt('meena', 'f1', 'contract', { fileName: 'x'.repeat(120), caption: 'y'.repeat(80) }));
    await assertSucceeds(addAtt('meena', 'f2', 'contract', { caption: undefined }));
    await assertFails(addAtt('meena', 'f3', 'contract', { fileName: 'x'.repeat(121) }));
    await assertFails(addAtt('meena', 'f4', 'contract', { caption: 'y'.repeat(81) }));
    await assertFails(addAtt('meena', 'f5', 'contract', { fileName: '' }));
    await assertFails(addAtt('meena', 'f6', 'contract', { parentKind: 'installment' }));
    await assertFails(addAtt('meena', 'f7', 'contract', { url: 'https://evil' }));
  });

  it('must start pending, not removed, stamped by the caller with server time', async () => {
    await assertFails(addAtt('meena', 's1', 'contract', { status: 'uploaded' }));
    await assertFails(addAtt('meena', 's2', 'contract', { removed: true }));
    await assertFails(addAtt('meena', 's3', 'contract', { removed: undefined }));
    await assertFails(addAtt('meena', 's4', 'contract', { createdBy: 'ravi' }));
    await assertFails(addAtt('meena', 's5', 'contract', { createdAt: Timestamp.now() }));
    await assertFails(addAtt('meena', 's6', 'contract', { clientCreatedAt: '2026-12-02' }));
    await assertFails(addAtt('meena', 's7', 'contract', { deviceId: undefined }));
    await assertFails(addAtt('meena', 's8', 'contract', { uploadedAt: serverTimestamp() }));
    await assertFails(addAtt('meena', 's9', 'contract', { removedBy: 'meena' }));
  });

  it('wrong storagePath: denied', async () => {
    await assertFails(addAtt('meena', 'w1', 'contract', { storagePath: 'companies/S10/attachments/other' }));
    await assertFails(addAtt('meena', 'w2', 'contract', { storagePath: `companies/${OTHER}/attachments/w2` }));
    await assertFails(addAtt('meena', 'w3', 'contract', { storagePath: 'companies/S10/attachments/w3.jpg' }));
    await assertFails(addAtt('meena', 'w4', 'contract', { storagePath: undefined }));
  });

  it('parent missing: denied for every parent kind', async () => {
    await assertFails(addAtt('ravi', 'm1', 'transaction', { parentId: 'tX', txId: 'tX' }));
    await assertFails(addAtt('ravi', 'm2', 'contract', { parentId: 'cX', contractId: 'cX' }));
    await assertFails(addAtt('ravi', 'm3', 'borrower', { parentId: 'bX', borrowerId: 'bX' }));
  });

  it('parent created in the same batch: allowed (payment + attachments, one commit)', async () => {
    const f = as('meena');
    const b = writeBatch(f);
    b.set(doc(f, p('transactions', 'tNew')), tx('c1', 'b1', 'meena'));
    for (const id of ['n1', 'n2', 'n3']) {
      b.set(doc(f, p('attachments', id)),
        att(id, 'meena', 'transaction', { parentId: 'tNew', txId: 'tNew' }));
    }
    b.set(doc(f, p('activity', 'act-pay')), activity('meena', 'paymentRecorded', ['money'],
      { amountPaise: 10000, meta: { txId: 'tNew', attachments: 3 } }));
    await assertSucceeds(b.commit());
  });

  it('owner: borrower created in the same batch as its attachment', async () => {
    const f = as('ravi');
    const b = writeBatch(f);
    b.set(doc(f, p('borrowers', 'bNew')), borrower('ravi'));
    b.set(doc(f, p('attachments', 'nb')), att('nb', 'ravi', 'borrower', { parentId: 'bNew', borrowerId: 'bNew' }));
    await assertSucceeds(b.commit());
  });

  it('a same-batch parent that is itself denied fails the whole batch', async () => {
    const f = as('meena');
    const b = writeBatch(f);
    b.set(doc(f, p('borrowers', 'bNew')), borrower('meena')); // collectors cannot create borrowers
    b.set(doc(f, p('attachments', 'nb')), att('nb', 'meena', 'borrower', { parentId: 'bNew', borrowerId: 'bNew' }));
    await assertFails(b.commit());
  });

  it('transaction parent: contractId / borrowerId / txId must match the transaction', async () => {
    await assertFails(addAtt('meena', 'x1', 'transaction', { contractId: 'c2' }));
    await assertFails(addAtt('meena', 'x2', 'transaction', { borrowerId: 'b2' }));
    await assertFails(addAtt('meena', 'x3', 'transaction', { txId: 't2' }));
    await assertFails(addAtt('meena', 'x4', 'transaction', { txId: undefined }));
    await assertFails(addAtt('meena', 'x5', 'transaction', { contractId: undefined }));
    // t2 belongs to c2 / b2.
    await assertSucceeds(addAtt('meena', 'x6', 'transaction',
      { parentId: 't2', txId: 't2', contractId: 'c2', borrowerId: 'b2' }));
  });

  it('contract parent: contractId == parentId and borrowerId == contract.borrowerId', async () => {
    await assertFails(addAtt('meena', 'y1', 'contract', { contractId: 'c2' }));
    await assertFails(addAtt('meena', 'y2', 'contract', { borrowerId: 'b2' }));
    await assertFails(addAtt('meena', 'y3', 'contract', { contractId: undefined }));
    await assertFails(addAtt('meena', 'y4', 'contract', { txId: 't1' }));
  });

  it('borrower parent: borrowerId == parentId, no contractId / txId', async () => {
    await assertFails(addAtt('meena', 'z1', 'borrower', { borrowerId: 'b2' }));
    await assertFails(addAtt('meena', 'z2', 'borrower', { contractId: 'c1' }));
    await assertFails(addAtt('meena', 'z3', 'borrower', { txId: 't1' }));
  });

  it('cross-company: a member cannot attach to another company', async () => {
    await assertFails(addAtt('meena', 'cc', 'borrower', {}, OTHER));
  });
});

// ---------------------------------------------------------------- read
describe('attachments: read', () => {
  it('owner and collector can get and query; non-member and signed-out denied', async () => {
    for (const uid of ['ravi', 'meena']) {
      await assertSucceeds(getDoc(doc(as(uid), p('attachments', 'a-meena'))));
      await assertSucceeds(getDocs(query(collection(as(uid), `companies/${CID}/attachments`),
        where('contractId', '==', 'c1'), orderBy('clientCreatedAt'))));
      await assertSucceeds(getDocs(query(collection(as(uid), `companies/${CID}/attachments`),
        where('borrowerId', '==', 'b1'), where('parentKind', '==', 'borrower'), orderBy('clientCreatedAt'))));
      await assertSucceeds(getDocs(query(collection(as(uid), `companies/${CID}/attachments`),
        where('parentKind', '==', 'transaction'), where('removed', '==', false))));
    }
    await assertFails(getDoc(doc(as('zed'), p('attachments', 'a-meena'))));
    await assertFails(getDocs(collection(as('zed'), `companies/${CID}/attachments`)));
    await assertFails(getDoc(doc(as(null), p('attachments', 'a-meena'))));
  });
});

// ---------------------------------------------------------------- upload mark
describe('attachments: upload-done mark', () => {
  it('the uploader (collector or owner) may mark pending → uploaded with server time', async () => {
    await assertSucceeds(markUploaded('meena', 'a-meena'));
    await assertSucceeds(markUploaded('ravi', 'a-ravi'));
  });
  it('another member, an owner on someone else\'s file, or a non-member: denied', async () => {
    await assertFails(markUploaded('kumar', 'a-meena'));
    await assertFails(markUploaded('ravi', 'a-meena'));
    await assertFails(markUploaded('meena', 'a-ravi'));
    await assertFails(markUploaded('zed', 'a-meena'));
  });
  it('client time, a wrong status, extra fields or a second mark: denied', async () => {
    await assertFails(markUploaded('meena', 'a-meena', { uploadedAt: Timestamp.now() }));
    await assertFails(markUploaded('meena', 'a-meena', { status: 'failed' }));
    await assertFails(markUploaded('meena', 'a-meena', { sizeBytes: 1 }));
    await assertFails(markUploaded('meena', 'a-meena', { storagePath: 'companies/S10/attachments/x' }));
    await assertSucceeds(markUploaded('meena', 'a-meena'));
    await assertFails(markUploaded('meena', 'a-meena'));
  });
});

// ---------------------------------------------------------------- remove
describe('attachments: owner soft remove', () => {
  it('owner allowed (with or without a reason); collector and non-member denied', async () => {
    await assertFails(removeAtt('meena', 'a-meena'));
    await assertFails(removeAtt('kumar', 'a-meena'));
    await assertFails(removeAtt('zed', 'a-meena'));
    await assertSucceeds(removeAtt('ravi', 'a-meena'));
    await assertSucceeds(removeAtt('asha', 'a-ravi', { removeReason: undefined }));
  });
  it('remove + attachmentRemoved activity in one batch: owner allowed, collector denied', async () => {
    for (const [uid, ok] of [['meena', false], ['ravi', true]]) {
      const f = as(uid);
      const b = writeBatch(f);
      b.update(doc(f, p('attachments', 'a-meena')), {
        removed: true, removedBy: uid, removedByName: uid, removedAt: serverTimestamp(),
      });
      b.set(doc(f, p('activity', `rm-${uid}`)), activity(uid, 'attachmentRemoved', ['money', 'loans'],
        { meta: { attachmentId: 'a-meena', fileName: 'Photo.jpg', parentKind: 'transaction' } }));
      await (ok ? assertSucceeds(b.commit()) : assertFails(b.commit()));
    }
  });
  it('wrong stamps, a bad reason, extra fields or a second remove: denied', async () => {
    await assertFails(removeAtt('ravi', 'a-meena', { removedBy: 'asha' }));
    await assertFails(removeAtt('ravi', 'a-meena', { removedAt: Timestamp.now() }));
    await assertFails(removeAtt('ravi', 'a-meena', { removeReason: '   ' }));
    await assertFails(removeAtt('ravi', 'a-meena', { removeReason: 'r'.repeat(201) }));
    await assertFails(removeAtt('ravi', 'a-meena', { removedByName: undefined }));
    await assertFails(removeAtt('ravi', 'a-meena', { caption: 'edited' }));
    await assertFails(removeAtt('ravi', 'a-meena', { status: 'uploaded' }));
    await assertSucceeds(removeAtt('ravi', 'a-meena', { removeReason: 'r'.repeat(200) }));
    await assertFails(removeAtt('asha', 'a-meena'));
    // Un-removing is not a thing.
    await assertFails(updateDoc(doc(as('ravi'), p('attachments', 'a-meena')), { removed: false }));
  });
  it('no other edits: caption, file name, parent', async () => {
    await assertFails(updateDoc(doc(as('ravi'), p('attachments', 'a-ravi')), { caption: 'x' }));
    await assertFails(updateDoc(doc(as('ravi'), p('attachments', 'a-ravi')), { parentId: 'c2', contractId: 'c2' }));
  });
});

// ---------------------------------------------------------------- delete
describe('attachments: delete', () => {
  it('denied for everyone', async () => {
    for (const uid of ['ravi', 'meena', 'zed']) {
      await assertFails(deleteDoc(doc(as(uid), p('attachments', 'a-meena'))));
      await assertFails(deleteDoc(doc(as(uid), p('attachments', 'a-ravi'))));
    }
  });
});

// ---------------------------------------------------------------- borrower location
describe('borrowers: location', () => {
  const upd = (uid, data, id = 'b1') => updateDoc(doc(as(uid), p('borrowers', id)), data);

  it('collector: location-only update allowed (set, update, clear)', async () => {
    await assertSucceeds(upd('meena', { location: loc('meena'), updatedAt: Timestamp.now() }));
    await assertSucceeds(upd('meena', { location: loc('meena', { accuracyM: 8 }) }));
    await assertSucceeds(upd('meena', { location: deleteField(), updatedAt: Timestamp.now() }));
  });

  it('collector: a name change (alone or with the location) is denied', async () => {
    await assertFails(upd('meena', { name: 'Anita S', nameLower: 'anita s' }));
    await assertFails(upd('meena', { location: loc('meena'), name: 'Anita S', nameLower: 'anita s' }));
    await assertFails(upd('meena', { archived: true }));
  });

  it('non-member and signed-out: denied', async () => {
    await assertFails(upd('zed', { location: loc('zed') }));
    await assertFails(updateDoc(doc(as(null), p('borrowers', 'b1')), { location: loc('meena') }));
  });

  it('location set + borrowerLocationSet activity in one batch by a collector', async () => {
    const f = as('meena');
    const b = writeBatch(f);
    b.update(doc(f, p('borrowers', 'b1')), { location: loc('meena'), updatedAt: Timestamp.now() });
    b.set(doc(f, p('activity', 'loc')), activity('meena', 'borrowerLocationSet', ['borrowers'], {
      subjectKind: 'borrower', subjectId: 'b1', subjectLabel: 'Anita Sharma', contractId: undefined,
      loanNo: undefined, changes: [{ field: 'Location', before: 'none', after: 'set (±12 m)' }],
    }));
    await assertSucceeds(b.commit());
  });

  it('capturedBy must be the caller when the location changes', async () => {
    await assertFails(upd('meena', { location: loc('ravi') }));
    await assertFails(upd('ravi', { location: loc('meena') }));
  });

  it('an owner edit that keeps someone else\'s stored location: allowed', async () => {
    await assertSucceeds(upd('meena', { location: loc('meena') }));
    await assertSucceeds(upd('ravi', { name: 'Anita S', nameLower: 'anita s', updatedAt: Timestamp.now() }));
  });

  it('owner: create and full update with a location', async () => {
    await assertSucceeds(setDoc(doc(as('ravi'), p('borrowers', 'b3')), borrower('ravi', { location: loc('ravi') })));
    await assertFails(setDoc(doc(as('ravi'), p('borrowers', 'b4')), borrower('ravi', { location: loc('meena') })));
    await assertFails(setDoc(doc(as('meena'), p('borrowers', 'b5')), borrower('meena', { location: loc('meena') })));
    await assertSucceeds(upd('ravi', { name: 'Anita S', nameLower: 'anita s', location: loc('ravi') }));
  });

  it('shape: ranges, types, extra keys and name length', async () => {
    const bad = [
      { lat: 90.000001 }, { lat: -91 }, { lng: 180.5 }, { lng: -181 }, { lat: '12.9' },
      { accuracyM: -1 }, { accuracyM: 12.5 }, { capturedAt: '2026-12-02' },
      { capturedByName: 'n'.repeat(81) }, { address: 'MG Road' }, { lat: undefined },
      { capturedBy: undefined },
    ];
    for (const over of bad) {
      await assertFails(upd('meena', { location: loc('meena', over) }));
    }
    await assertFails(upd('meena', { location: 'here' }));
    await assertSucceeds(upd('meena', { location: loc('meena', { lat: -90, lng: 180, accuracyM: 0 }) }));
    await assertSucceeds(upd('meena', { location: loc('meena', { lat: 13, lng: 77 }) }));
  });
});

// ---------------------------------------------------------------- activity types
describe('activity: Sprint 10 types', () => {
  const addAct = (uid, id, type, categories, over = {}) =>
    setDoc(doc(as(uid), p('activity', id)), activity(uid, type, categories, over));

  it('attachmentAdded: any member (money + loans / borrowers); non-member denied', async () => {
    const meta = { meta: { count: 2, parentKind: 'contract' } };
    await assertSucceeds(addAct('meena', 'a1', 'attachmentAdded', ['money', 'loans'], meta));
    await assertSucceeds(addAct('ravi', 'a2', 'attachmentAdded', ['money', 'borrowers'], meta));
    await assertFails(addAct('zed', 'a3', 'attachmentAdded', ['money'], meta));
    await assertFails(addAct('meena', 'a4', 'attachmentAdded', ['loans', 'money'], meta));
  });

  it('attachmentRemoved: owner only', async () => {
    await assertSucceeds(addAct('ravi', 'r1', 'attachmentRemoved', ['money', 'loans']));
    await assertFails(addAct('meena', 'r2', 'attachmentRemoved', ['money', 'loans']));
    await assertFails(addAct('zed', 'r3', 'attachmentRemoved', ['money']));
    await assertFails(addAct('ravi', 'r4', 'attachmentRemoved', ['borrowers']));
  });

  it('borrowerLocationSet: any member, category borrowers', async () => {
    const o = { subjectKind: 'borrower', subjectId: 'b1', subjectLabel: 'Anita Sharma' };
    await assertSucceeds(addAct('meena', 'l1', 'borrowerLocationSet', ['borrowers'], o));
    await assertSucceeds(addAct('ravi', 'l2', 'borrowerLocationSet', ['borrowers'], o));
    await assertFails(addAct('zed', 'l3', 'borrowerLocationSet', ['borrowers'], o));
    await assertFails(addAct('meena', 'l4', 'borrowerLocationSet', ['money'], o));
  });

  it('collectors still cannot read the feed', async () => {
    await assertFails(getDocs(collection(as('meena'), `companies/${CID}/activity`)));
  });
});

// ---------------------------------------------------------------- Sprint 10 tester additions
describe('Sprint 10 tester: extra edge cases', () => {
  const upd = (uid, data, id = 'b1') => updateDoc(doc(as(uid), p('borrowers', id)), data);
  const seedOwnerLocation = () => env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), p('borrowers', 'b1')), { location: loc('ravi') });
  });
  const closeCompany = () => env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}`), { closedAt: Timestamp.now() });
  });

  it('collector may replace or clear a location an owner captured', async () => {
    await seedOwnerLocation();
    await assertSucceeds(upd('meena', { location: loc('meena', { accuracyM: 5 }), updatedAt: Timestamp.now() }));
    await seedOwnerLocation();
    await assertSucceeds(upd('meena', { location: deleteField() }));
  });

  it('collector cannot keep an owner location while touching another field', async () => {
    await seedOwnerLocation();
    for (const over of [
      { phoneE164: '+919999999999' }, { notes: 'x' }, { address: 'MG Road' },
      { createdBy: 'meena' }, { schemaVersion: 2 },
    ]) {
      await assertFails(upd('meena', { updatedAt: Timestamp.now(), ...over }));
    }
  });

  it('collector cannot rewrite only capturedByName on an owner location (must recapture)', async () => {
    await seedOwnerLocation();
    await assertFails(upd('meena', { 'location.capturedByName': 'meena' }));
  });

  it('collector cannot set a location in another company', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), p('borrowers', 'ob1', OTHER)), borrower('zed'));
    });
    await assertFails(updateDoc(doc(as('meena'), p('borrowers', 'ob1', OTHER)), { location: loc('meena') }));
  });

  it('closed company: collector location update and attachment create are denied', async () => {
    await closeCompany();
    await assertFails(upd('meena', { location: loc('meena') }));
    await assertFails(addAtt('meena', 'closed-1', 'transaction'));
    await assertFails(getDoc(doc(as('meena'), p('attachments', 'a-meena'))));
  });

  it('attachment create with a mismatched parent of another kind: denied', async () => {
    // parentKind contract but parentId points at a borrower id.
    await assertFails(addAtt('meena', 'mm-1', 'contract', { parentId: 'b1', contractId: 'b1' }));
    // transaction parent from another borrower's loan.
    await assertFails(addAtt('meena', 'mm-2', 'transaction', { parentId: 't2', txId: 't2' }));
  });

  it('collector cannot un-remove an attachment, and the owner cannot either', async () => {
    await assertSucceeds(removeAtt('ravi', 'a-meena'));
    await assertFails(updateDoc(doc(as('ravi'), p('attachments', 'a-meena')), { removed: false }));
    await assertFails(updateDoc(doc(as('meena'), p('attachments', 'a-meena')), { removed: false }));
  });
});
