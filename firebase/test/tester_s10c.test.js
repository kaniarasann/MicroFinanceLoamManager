// Sprint 10c tester: replays the exact write shapes that Task 36's
// AttachmentRepository / PaymentRepository / outbox produce (dumped from the
// Dart code against fake_cloud_firestore on 2026-12-03), against the deployed
// Firestore and Storage rules. Unset optionals are ABSENT, as the app writes
// them; server-time fields become serverTimestamp().
// Needs both emulators (`npm test`), project `demo-nordic` (Storage reads
// Firestore).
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
  doc,
  increment,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import { ref, uploadBytes } from 'firebase/storage';

const here = dirname(fileURLToPath(import.meta.url));
const PROJECT = 'demo-nordic';
const CID = 'S10C';
const KB = 1024;

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const fs = (uid) => env.authenticatedContext(uid).firestore();
const st = (uid) => env.authenticatedContext(uid).storage();
const p = (col, id) => `companies/${CID}/${col}/${id}`;
const T0 = Timestamp.fromDate(new Date('2026-12-03T04:30:00Z'));

const company = (owners) => ({
  name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
  ownerUids: owners, nextLoanNo: 7, createdBy: owners[0], createdAt: T0, schemaVersion: 1,
});
const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: T0, schemaVersion: 1,
});
const borrower = () => ({
  name: 'Anita Sharma', nameLower: 'anita sharma', phoneE164: '+919812345678',
  altPhoneE164: null, address: null, notes: null, archived: false,
  createdBy: 'ravi', createdAt: T0, updatedAt: T0, schemaVersion: 1,
});
// The dumped contract (Dart `smallLoan`), 3 weekly installments of ₹10,000.
const contract = () => ({
  borrowerId: 'b-c1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919812345678',
  loanNo: 1, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 1000000, baseInstallmentCount: 3, firstDueDate: '2026-11-24',
  disbursedOn: '2026-11-17', guarantor: null, notes: null, totalPaidPaise: 1000000,
  totalWaivedPaise: 0, lastPaymentOn: '2026-11-24', closedAt: null,
  rolledOverFromContractId: null, rolledOverToContractId: null, rolloverSettledPaise: null,
  cancelledBy: null, cancelledByName: null, cancelledReason: null,
  createdBy: 'ravi', createdAt: T0, updatedAt: T0, schemaVersion: 1,
});
// Dumped `payTx` / `revTx` shapes.
const payTx = (uid, name, dev, amountPaise = 400000) => ({
  contractId: 'c1', borrowerId: 'b-c1', borrowerName: 'Anita Sharma', loanNo: 1,
  contractActive: true, type: 'payment', amountPaise, paidOn: '2026-12-03', mode: 'cash',
  reference: null, note: null, reversesTxId: null, relatedContractId: null,
  rescheduleInfo: null, origin: 'live', openingBalance: false,
  recordedBy: uid, recordedByName: name, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: dev, schemaVersion: 1,
});
const revTx = (uid, name, dev) => ({
  ...payTx(uid, name, dev, 1000000), type: 'reversal', mode: 'upi', note: 'Bounced',
  reversesTxId: 'tx-p1',
});

// Dumped attachment create doc. Optional caption / contractId / txId are
// omitted (not null) when unset, exactly like `Attachment.toJson`.
const attDoc = (id, uid, name, dev, parent, { caption, kind = 'image', sizeBytes = 250000 } = {}) => {
  const d = {
    parentKind: parent.kind,
    parentId: parent.id,
    ...(parent.contractId ? { contractId: parent.contractId } : {}),
    borrowerId: parent.borrowerId,
    ...(parent.kind === 'transaction' ? { txId: parent.id } : {}),
    kind,
    contentType: kind === 'image' ? 'image/jpeg' : 'application/pdf',
    fileName: kind === 'image' ? 'Photo 2026-12-03 10:00.jpg' : 'receipt.pdf',
    sizeBytes,
    ...(caption != null ? { caption } : {}),
    storagePath: `companies/${CID}/attachments/${id}`,
    status: 'pending',
    removed: false,
    createdBy: uid,
    createdByName: name,
    clientCreatedAt: Timestamp.now(),
    deviceId: dev,
    schemaVersion: 1,
    createdAt: serverTimestamp(),
  };
  return d;
};
const txParent = (id) => ({ kind: 'transaction', id, contractId: 'c1', borrowerId: 'b-c1' });
const contractParent = { kind: 'contract', id: 'c1', contractId: 'c1', borrowerId: 'b-c1' };
const borrowerParent = { kind: 'borrower', id: 'b-c1', borrowerId: 'b-c1' };

const act = (uid, name, role, dev, type, categories, over) => ({
  type, categories, actorUid: uid, actorName: name, actorRole: role,
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: dev,
  subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'Loan #01 · Anita Sharma',
  contractId: 'c1', borrowerId: 'b-c1', loanNo: 1, schemaVersion: 1,
  ...over,
});
const contractPaymentUpdate = (paise) => ({
  totalPaidPaise: increment(paise), lastPaymentOn: '2026-12-03', updatedAt: Timestamp.now(),
});

// Collector Meena ('dev-2'); owner Ravi ('dev-1'); non-member Zed.
const MEENA = ['meena', 'Meena', 'dev-2'];
const RAVI = ['ravi', 'Ravi', 'dev-1'];

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'), host: '127.0.0.1', port: 8080 },
    storage: { rules: readFileSync(resolve(here, '../storage.rules'), 'utf8'), host: '127.0.0.1', port: 9199 },
  });
});
afterAll(async () => { await env?.cleanup(); });

const clearStorageDeep = () => env.withSecurityRulesDisabled(async (ctx) => {
  const walk = async (r) => {
    const { items, prefixes } = await r.listAll();
    await Promise.all([...items.map((i) => i.delete()), ...prefixes.map(walk)]);
  };
  await walk(ctx.storage().ref());
});

beforeEach(async () => {
  await env.clearFirestore();
  await clearStorageDeep();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, `companies/${CID}`), company(['ravi']));
    await setDoc(doc(f, p('members', 'ravi')), member('ravi', 'owner'));
    await setDoc(doc(f, p('members', 'meena')), member('meena', 'collector'));
    await setDoc(doc(f, p('borrowers', 'b-c1')), borrower());
    await setDoc(doc(f, p('contracts', 'c1')), contract());
    await setDoc(doc(f, p('transactions', 'tx-p1')),
      { ...payTx('meena', 'Meena', 'dev-2', 1000000), paidOn: '2026-11-24', recordedAt: T0 });
    // A pending borrower attachment by Meena, and a pending contract one by Meena.
    await setDoc(doc(f, p('attachments', 'b1')),
      { ...attDoc('b1', ...MEENA, borrowerParent), createdAt: T0 });
    await setDoc(doc(f, p('attachments', 'k1')),
      { ...attDoc('k1', ...MEENA, contractParent), createdAt: T0 });
  });
});

/** The Record Payment batch: tx + contract increment + n attachments + 1 activity. */
const paymentBatch = (who, n, { captionFor = () => undefined } = {}) => {
  const [uid, name, dev] = who;
  const f = fs(uid);
  const b = writeBatch(f);
  const txId = `tx-new-${n}`;
  b.set(doc(f, p('transactions', txId)), payTx(uid, name, dev));
  b.update(doc(f, p('contracts', 'c1')), contractPaymentUpdate(400000));
  for (let i = 0; i < n; i += 1) {
    const id = `pa-${n}-${i}`;
    b.set(doc(f, p('attachments', id)), attDoc(id, uid, name, dev, txParent(txId),
      { caption: captionFor(i), kind: i % 2 ? 'pdf' : 'image' }));
  }
  b.set(doc(f, p('activity', `act-pay-${n}`)), act(uid, name, uid === 'ravi' ? 'owner' : 'collector', dev,
    'paymentRecorded', ['money'],
    { amountPaise: 400000, mode: 'cash', meta: { txId, paidOn: '2026-12-03', attachments: n } }));
  return b;
};

describe('S10c tester: payment and reversal batches with attachments (app shapes)', () => {
  it('collector payment + 2 attachments (one captioned, one PDF without caption) in one batch', async () => {
    await assertSucceeds(paymentBatch(MEENA, 2, { captionFor: (i) => (i === 0 ? 'UPI' : undefined) }).commit());
  });

  it('collector payment + 10 attachments (13 ops, the cap) in one batch', async () => {
    await assertSucceeds(paymentBatch(MEENA, 10).commit());
  });

  it('payment with a caption of 81 characters fails the whole batch; 80 is fine', async () => {
    await assertFails(paymentBatch(MEENA, 1, { captionFor: () => 'x'.repeat(81) }).commit());
    await assertSucceeds(paymentBatch(MEENA, 2, { captionFor: () => 'x'.repeat(80) }).commit());
  });

  it('owner reversal carries its own attachment; paymentReversed meta.attachments', async () => {
    const [uid, name, dev] = RAVI;
    const f = fs(uid);
    const b = writeBatch(f);
    b.set(doc(f, p('transactions', 'tx-rev')), revTx(uid, name, dev));
    b.update(doc(f, p('contracts', 'c1')), { totalPaidPaise: increment(-1000000), updatedAt: Timestamp.now() });
    b.set(doc(f, p('attachments', 'r1')), attDoc('r1', uid, name, dev, txParent('tx-rev')));
    b.set(doc(f, p('activity', 'act-rev')), act(uid, name, 'owner', dev, 'paymentReversed', ['money'], {
      amountPaise: 1000000, mode: 'upi', reason: 'Bounced',
      meta: { txId: 'tx-rev', reversesTxId: 'tx-p1', reversedType: 'payment', paidOn: '2026-11-24', attachments: 1 },
    }));
    await assertSucceeds(b.commit());
  });

  it('collector cannot sneak a reversal through with an attachment', async () => {
    const [uid, name, dev] = MEENA;
    const f = fs(uid);
    const b = writeBatch(f);
    b.set(doc(f, p('transactions', 'tx-rev2')), revTx(uid, name, dev));
    b.update(doc(f, p('contracts', 'c1')), { totalPaidPaise: increment(-1000000), updatedAt: Timestamp.now() });
    b.set(doc(f, p('attachments', 'r2')), attDoc('r2', uid, name, dev, txParent('tx-rev2')));
    await assertFails(b.commit());
  });
});

describe('S10c tester: add later, mark uploaded, owner remove (app shapes)', () => {
  const addLater = (who, id, parent, actOver) => {
    const [uid, name, dev] = who;
    const f = fs(uid);
    const b = writeBatch(f);
    b.set(doc(f, p('attachments', id)), attDoc(id, uid, name, dev, parent));
    b.set(doc(f, p('activity', `act-${id}`)), act(uid, name, uid === 'ravi' ? 'owner' : 'collector', dev,
      'attachmentAdded', actOver.categories, actOver.fields));
    return b.commit();
  };

  it('collector adds later to a payment, a loan and a borrower (doc + attachmentAdded)', async () => {
    await assertSucceeds(addLater(MEENA, 'x1', txParent('tx-p1'),
      { categories: ['money', 'loans'], fields: { meta: { count: 1, parentKind: 'transaction', txId: 'tx-p1' } } }));
    await assertSucceeds(addLater(MEENA, 'x2', contractParent,
      { categories: ['money', 'loans'], fields: { meta: { count: 1, parentKind: 'contract' } } }));
    const borrowerAct = {
      categories: ['money', 'borrowers'],
      fields: {
        subjectKind: 'borrower', subjectId: 'b-c1', subjectLabel: 'Anita Sharma',
        contractId: undefined, loanNo: undefined, meta: { count: 1, parentKind: 'borrower' },
      },
    };
    // The app omits contractId / loanNo for a borrower subject.
    const f = fs('meena');
    const b = writeBatch(f);
    b.set(doc(f, p('attachments', 'x3')), attDoc('x3', ...MEENA, borrowerParent));
    const a = act(...MEENA.slice(0, 2), 'collector', 'dev-2', 'attachmentAdded', borrowerAct.categories, borrowerAct.fields);
    delete a.contractId; delete a.loanNo;
    b.set(doc(f, p('activity', 'act-x3')), a);
    await assertSucceeds(b.commit());
  });

  it('parent-kind id rules: contract parent with txId, borrower parent with contractId, tx parent without txId: denied', async () => {
    const f = fs('meena');
    await assertFails(setDoc(doc(f, p('attachments', 'y1')),
      { ...attDoc('y1', ...MEENA, contractParent), txId: 'c1' }));
    await assertFails(setDoc(doc(f, p('attachments', 'y2')),
      { ...attDoc('y2', ...MEENA, borrowerParent), contractId: 'c1' }));
    const noTx = attDoc('y3', ...MEENA, txParent('tx-p1'));
    delete noTx.txId;
    await assertFails(setDoc(doc(f, p('attachments', 'y3')), noTx));
    // An explicit null for an optional is tolerated by get(..., null), but the app never writes it.
    await assertSucceeds(setDoc(doc(f, p('attachments', 'y4')),
      { ...attDoc('y4', ...MEENA, borrowerParent), caption: null }));
  });

  it('image > 3 MB or PDF > 10 MB metadata: denied; exactly at the caps: allowed', async () => {
    const f = fs('meena');
    const mk = (id, kind, sizeBytes) => setDoc(doc(f, p('attachments', id)),
      attDoc(id, ...MEENA, contractParent, { kind, sizeBytes }));
    await assertFails(mk('z1', 'image', 3145729));
    await assertFails(mk('z2', 'pdf', 10485761));
    await assertSucceeds(mk('z3', 'image', 3145728));
    await assertSucceeds(mk('z4', 'pdf', 10485760));
  });

  it('markUploaded exact map: the creator (collector) allowed; the owner on her file denied', async () => {
    const mark = { status: 'uploaded', uploadedAt: serverTimestamp() };
    await assertFails(updateDoc(doc(fs('ravi'), p('attachments', 'b1')), mark));
    await assertSucceeds(updateDoc(doc(fs('meena'), p('attachments', 'b1')), mark));
    await assertFails(updateDoc(doc(fs('meena'), p('attachments', 'b1')), mark));
  });

  it('owner remove exact map + attachmentRemoved (with and without a reason); collector denied', async () => {
    const remove = (who, id, reason) => {
      const [uid, name, dev] = who;
      const f = fs(uid);
      const b = writeBatch(f);
      b.update(doc(f, p('attachments', id)), {
        removed: true, removedBy: uid, removedByName: name, removedAt: serverTimestamp(),
        ...(reason ? { removeReason: reason } : {}),
      });
      b.set(doc(f, p('activity', `act-rm-${id}-${uid}`)), act(uid, name, uid === 'ravi' ? 'owner' : 'collector', dev,
        'attachmentRemoved', ['money', 'loans'], {
          ...(reason ? { reason } : {}),
          meta: { attachmentId: id, fileName: 'Photo 2026-12-03 10:00.jpg', parentKind: 'contract' },
        }));
      return b.commit();
    };
    await assertFails(remove(MEENA, 'k1', 'wrong'));
    await assertSucceeds(remove(RAVI, 'k1', 'wrong'));
    await assertFails(remove(RAVI, 'k1', 'again'));
    // A borrower attachment, no reason.
    const f = fs('ravi');
    const b = writeBatch(f);
    b.update(doc(f, p('attachments', 'b1')), {
      removed: true, removedBy: 'ravi', removedByName: 'Ravi', removedAt: serverTimestamp(),
    });
    const a = act('ravi', 'Ravi', 'owner', 'dev-1', 'attachmentRemoved', ['money', 'borrowers'], {
      subjectKind: 'borrower', subjectId: 'b-c1', subjectLabel: 'Anita Sharma',
      meta: { attachmentId: 'b1', fileName: 'Photo 2026-12-03 10:00.jpg', parentKind: 'borrower' },
    });
    delete a.contractId; delete a.loanNo;
    b.set(doc(f, p('activity', 'act-rm-b1')), a);
    await assertSucceeds(b.commit());
  });
});

describe('S10c tester: outbox sequence against Storage', () => {
  const put = (uid, id, n = 2 * KB, contentType = 'image/jpeg') =>
    uploadBytes(ref(st(uid), `companies/${CID}/attachments/${id}`), new Uint8Array(n).fill(7),
      { contentType, customMetadata: { cid: CID, attachmentId: id } });

  it('upload before the doc reaches the server is denied (why the precheck defers)', async () => {
    await assertFails(put('meena', 'not-yet'));
  });

  it('doc on server → upload → markUploaded; any second upload is denied', async () => {
    const [uid, name, dev] = MEENA;
    await assertSucceeds(setDoc(doc(fs(uid), p('attachments', 'o1')),
      attDoc('o1', uid, name, dev, contractParent, { sizeBytes: 2 * KB })));
    await assertSucceeds(put(uid, 'o1'));
    // Crash before recording fileUploaded: the retry while still pending must not overwrite.
    await assertFails(put(uid, 'o1'));
    await assertSucceeds(updateDoc(doc(fs(uid), p('attachments', 'o1')),
      { status: 'uploaded', uploadedAt: serverTimestamp() }));
    await assertFails(put(uid, 'o1'));
  });

  it('a PDF upload matching its doc: allowed; another member cannot upload it', async () => {
    const [uid, name, dev] = MEENA;
    await assertSucceeds(setDoc(doc(fs(uid), p('attachments', 'o2')),
      attDoc('o2', uid, name, dev, borrowerParent, { kind: 'pdf', sizeBytes: 40 * KB })));
    await assertFails(put('ravi', 'o2', 40 * KB, 'application/pdf'));
    await assertSucceeds(put(uid, 'o2', 40 * KB, 'application/pdf'));
  });
});
