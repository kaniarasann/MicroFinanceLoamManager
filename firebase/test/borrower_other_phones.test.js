// Borrower extra phone numbers (`otherPhones`) replayed against the rules
// (emulator only). Payloads mirror lib/features/borrowers/data/borrower_repository.dart:
// create = Borrower.toJson (otherPhones omitted when null, label omitted when
// blank); update = the field map with `otherPhones` set to the list, or
// FieldValue.delete() when cleared (never an empty list).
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
import { Timestamp, deleteField, doc, setDoc, updateDoc } from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const PROJECT_ID = 'demo-nordic';
const CID = 'OP';
const BID = '5f1e2d3c-4b5a-4c6d-8e7f-9a0b1c2d3e4f';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const path = (id = BID) => `companies/${CID}/borrowers/${id}`;

const P1 = { e164: '+919000000001', label: 'Shop' };
const P2 = { e164: '+918000000002' };
const P3 = { e164: '+917000000003', label: 'Son' };

// BorrowerRepository.createBorrower → Borrower.toJson.
const dartBorrower = (createdBy, over = {}) => ({
  name: 'Anita Sharma',
  nameLower: 'anita sharma',
  phoneE164: '+919845012890',
  locality: 'Anna Nagar',
  notes: null,
  archived: false,
  createdBy,
  createdAt: Timestamp.now(),
  updatedAt: Timestamp.now(),
  schemaVersion: 1,
  ...over,
});
// BorrowerRepository.updateBorrower (otherPhones only when it changed).
const updatePatch = (over = {}) => ({
  name: 'Anita Sharma',
  nameLower: 'anita sharma',
  phoneE164: '+919845012890',
  locality: 'Anna Nagar',
  notes: null,
  updatedAt: Timestamp.now(),
  ...over,
});
const loc = (uid) => ({
  lat: 12.971599, lng: 77.594566, accuracyM: 12, capturedAt: Timestamp.now(),
  capturedBy: uid, capturedByName: uid,
});

const create = (otherPhones) =>
  setDoc(doc(as('ravi'), path()), dartBorrower('ravi', otherPhones === undefined ? {} : { otherPhones }));
const update = (uid, otherPhones, id = 'withPhones') =>
  updateDoc(doc(as(uid), path(id)), updatePatch({ otherPhones }));

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT_ID,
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
      ownerUids: ['ravi'], nextLoanNo: 0, createdBy: 'ravi', createdAt: Timestamp.now(), schemaVersion: 1,
    });
    for (const [uid, role] of [['ravi', 'owner'], ['meena', 'collector']]) {
      await setDoc(doc(f, `companies/${CID}/members/${uid}`), {
        uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
        invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
      });
    }
    await setDoc(doc(f, path('plain')), dartBorrower('ravi'));
    await setDoc(doc(f, path('withPhones')), dartBorrower('ravi', { otherPhones: [P1, P2] }));
  });
});

describe('otherPhones: owner create', () => {
  it('0 numbers (field absent): allowed', async () => {
    await assertSucceeds(create(undefined));
  });
  it('1 number: allowed', async () => {
    await assertSucceeds(create([P1]));
  });
  it('3 numbers (with and without labels): allowed', async () => {
    await assertSucceeds(create([P1, P2, P3]));
  });
  it('a 30-char label: allowed', async () => {
    await assertSucceeds(create([{ e164: '+919000000001', label: 'x'.repeat(30) }]));
  });
  it('4 numbers: denied', async () => {
    await assertFails(create([P1, P2, P3, { e164: '+916000000004' }]));
  });
  it('an empty list: denied', async () => {
    await assertFails(create([]));
  });
  it('null: denied', async () => {
    await assertFails(create(null));
  });
  it('not a list: denied', async () => {
    await assertFails(create(P1));
  });
  for (const bad of ['9876543210', '+9112345', '+915123456789', '+9198765432101', 919876543210]) {
    it(`bad e164 ${JSON.stringify(bad)}: denied`, async () => {
      await assertFails(create([{ e164: bad }]));
    });
  }
  it('a bad e164 in the 3rd entry: denied', async () => {
    await assertFails(create([P1, P2, { e164: '+915123456789' }]));
  });
  it('a 31-char label: denied', async () => {
    await assertFails(create([{ e164: '+919000000001', label: 'x'.repeat(31) }]));
  });
  it("an empty label '': denied", async () => {
    await assertFails(create([{ e164: '+919000000001', label: '' }]));
  });
  it('a non-string label: denied', async () => {
    await assertFails(create([{ e164: '+919000000001', label: 7 }]));
  });
  it('an unknown key in an entry: denied', async () => {
    await assertFails(create([{ e164: '+919000000001', label: 'Shop', note: 'x' }]));
  });
  it('an entry without e164: denied', async () => {
    await assertFails(create([{ label: 'Shop' }]));
  });
  it('a non-map entry: denied', async () => {
    await assertFails(create(['+919000000001']));
  });
  it('a non-map 2nd entry: denied', async () => {
    await assertFails(create([P1, '+918000000002']));
  });
});

describe('otherPhones: owner update', () => {
  it('adding to a borrower without numbers: allowed', async () => {
    await assertSucceeds(update('ravi', [P1], 'plain'));
  });
  it('replacing the list: allowed', async () => {
    await assertSucceeds(update('ravi', [P3, P1, P2]));
  });
  it('deleting the field: allowed', async () => {
    await assertSucceeds(update('ravi', deleteField()));
  });
  it('an unrelated edit on a borrower that has numbers: allowed', async () => {
    await assertSucceeds(updateDoc(doc(as('ravi'), path('withPhones')), updatePatch({ notes: 'Prefers UPI' })));
  });
  it('replacing with 4 numbers: denied', async () => {
    await assertFails(update('ravi', [P1, P2, P3, { e164: '+916000000004' }]));
  });
  it('replacing with an empty list: denied', async () => {
    await assertFails(update('ravi', []));
  });
  it('replacing with a bad e164: denied', async () => {
    await assertFails(update('ravi', [{ e164: '9876543210' }]));
  });
  it('replacing with an unknown entry key: denied', async () => {
    await assertFails(update('ravi', [{ ...P1, note: 'x' }]));
  });
});

describe('otherPhones: collector', () => {
  it('collector update of otherPhones: denied', async () => {
    await assertFails(updateDoc(doc(as('meena'), path('withPhones')), { otherPhones: [P1], updatedAt: Timestamp.now() }));
  });
  it('collector deleting otherPhones: denied', async () => {
    await assertFails(updateDoc(doc(as('meena'), path('withPhones')), { otherPhones: deleteField(), updatedAt: Timestamp.now() }));
  });
  it('collector create with otherPhones: denied', async () => {
    await assertFails(setDoc(doc(as('meena'), path()), dartBorrower('meena', { otherPhones: [P1] })));
  });
  it('collector location-only update on a borrower with otherPhones: allowed', async () => {
    await assertSucceeds(updateDoc(doc(as('meena'), path('withPhones')), { location: loc('meena'), updatedAt: Timestamp.now() }));
  });
});
