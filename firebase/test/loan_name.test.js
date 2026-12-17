// Loan name: ContractRepository.renameLoan replayed against the rules
// (emulator only). ONE batch: the contract's name (or its deletion),
// renamedAt (server time), renamedByName and updatedAt, plus one
// `loanRenamed` activity entry. Owners only. Run: `npm test` from firebase/.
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
  deleteField,
  doc,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'LNAME';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const p = (col, id) => `companies/${CID}/${col}/${id}`;

// Contract.toJson: ₹30,000 weekly 3 × ₹10,000, nothing paid.
const contract = (over = {}) => ({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 4, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 1000000, baseInstallmentCount: 3, firstDueDate: '2023-10-31',
  disbursedOn: '2023-10-24', guarantor: null, notes: null, totalPaidPaise: 0,
  totalWaivedPaise: 0, lastPaymentOn: null, closedAt: null, rolledOverFromContractId: null,
  rolledOverToContractId: null, rolloverSettledPaise: null,
  cancelledBy: null, cancelledByName: null, cancelledReason: null,
  createdBy: 'ravi', createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});

// ActivityBuilder.loanRenamed.
const activity = (uid, over = {}) => ({
  type: 'loanRenamed', categories: ['loans'], actorUid: uid, actorName: uid,
  actorRole: uid === 'meena' ? 'collector' : 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'Loan #04 · Anita Sharma',
  contractId: 'c1', borrowerId: 'b1', loanNo: 4,
  changes: [{ field: 'Name', before: 'Loan #04 · ₹30,000', after: 'Shop stock' }],
  schemaVersion: 1,
  ...over,
});

let n = 0;
const renameBatch = (uid, contractOver = {}, actOver = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  b.update(doc(f, p('contracts', 'c1')), {
    name: 'Shop stock', renamedAt: serverTimestamp(), renamedByName: 'Ravi',
    updatedAt: Timestamp.now(), ...contractOver,
  });
  b.set(doc(f, p('activity', `a-${++n}`)), activity(uid, actOver));
  return b.commit();
};

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, `companies/${CID}`), {
      name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
      ownerUids: ['ravi'], nextLoanNo: 5, createdBy: 'ravi', createdAt: Timestamp.now(), schemaVersion: 1,
    });
    for (const [uid, role] of [['ravi', 'owner'], ['meena', 'collector']]) {
      await setDoc(doc(f, `companies/${CID}/members/${uid}`), {
        uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
        invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
      });
    }
    await setDoc(doc(f, p('contracts', 'c1')), contract());
  });
});

describe('rename a loan', () => {
  it('owner: name + stamp + one loanRenamed activity', async () => {
    await assertSucceeds(renameBatch('ravi'));
  });

  it('owner: clearing the name (back to the default)', async () => {
    await assertSucceeds(renameBatch('ravi'));
    await assertSucceeds(renameBatch('ravi', { name: deleteField() }));
  });

  it('collector: denied (contract and activity)', async () => {
    await assertFails(renameBatch('meena'));
    await assertFails(updateDoc(doc(as('meena'), p('contracts', 'c1')), { name: 'Shop stock' }));
  });

  it('name must be 1..40 characters', async () => {
    await assertFails(renameBatch('ravi', { name: '' }));
    await assertFails(renameBatch('ravi', { name: 'x'.repeat(41) }));
    await assertSucceeds(renameBatch('ravi', { name: 'x'.repeat(40) }));
    await assertFails(renameBatch('ravi', { name: 42 }));
  });

  it('renamedAt must be the request time', async () => {
    await assertFails(renameBatch('ravi', { renamedAt: Timestamp.fromDate(new Date(2020, 0, 1)) }));
  });

  it('renamedByName at most 80 characters', async () => {
    await assertFails(renameBatch('ravi', { renamedByName: 'x'.repeat(81) }));
  });
});

