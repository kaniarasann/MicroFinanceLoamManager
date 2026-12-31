// Borrower places (office / home / other + primary) replayed against the
// rules (emulator only). Payloads mirror
// lib/features/borrowers/data/borrower_repository.dart:
// create = Borrower.toJson (absent places omitted); update = the field map
// with each changed place field set, or deleteField() when it became
// absent; a member capture = { location | officeLocation, updatedAt }.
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
const CID = 'PL';
const BID = '7a1e2d3c-4b5a-4c6d-8e7f-9a0b1c2d3e4f';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const path = (id = BID) => `companies/${CID}/borrowers/${id}`;

const loc = (uid, accuracyM = 12) => ({
  lat: 12.971599, lng: 77.594566, accuracyM, capturedAt: Timestamp.now(),
  capturedBy: uid, capturedByName: uid,
});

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
const updatePatch = (over = {}) => ({
  name: 'Anita Sharma',
  nameLower: 'anita sharma',
  phoneE164: '+919845012890',
  locality: 'Anna Nagar',
  notes: null,
  updatedAt: Timestamp.now(),
  ...over,
});

const create = (over) => setDoc(doc(as('ravi'), path()), dartBorrower('ravi', over));
const update = (uid, id, over) => updateDoc(doc(as(uid), path(id)), updatePatch(over));
const capture = (uid, id, field, value) =>
  updateDoc(doc(as(uid), path(id)), { [field]: value, updatedAt: Timestamp.now() });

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
    await setDoc(doc(f, path('legacy')), dartBorrower('ravi', { location: loc('ravi') }));
    await setDoc(doc(f, path('full')), dartBorrower('ravi', {
      location: loc('ravi'),
      officeAddress: '12 Market Road',
      officeLocation: loc('ravi', 8),
      otherAddress: 'Weekly market',
      primaryPlace: 'office',
    }));
    // A collector removed Home's GPS while Home was primary.
    await setDoc(doc(f, path('stale')), dartBorrower('ravi', {
      otherAddress: 'Weekly market',
      primaryPlace: 'home',
    }));
  });
});

describe('places: owner create', () => {
  it('all places with a primary: allowed', async () => {
    await assertSucceeds(create({
      location: loc('ravi'),
      officeAddress: '12 Market Road',
      officeLocation: loc('ravi', 8),
      otherAddress: 'Weekly market',
      primaryPlace: 'office',
    }));
  });
  it('primary naming a missing place: denied', async () => {
    await assertFails(create({ otherAddress: 'Weekly market', primaryPlace: 'office' }));
  });
  it("primaryPlace 'shop': denied", async () => {
    await assertFails(create({ otherAddress: 'Weekly market', primaryPlace: 'shop' }));
  });
  it('a 200-char address: allowed; 201: denied', async () => {
    await assertSucceeds(create({ officeAddress: 'a'.repeat(200) }));
    await assertFails(setDoc(doc(as('ravi'), path('x')), dartBorrower('ravi', { otherAddress: 'a'.repeat(201) })));
  });
  it('an empty address: denied', async () => {
    await assertFails(create({ officeAddress: '' }));
  });
  it('office location captured by someone else: denied', async () => {
    await assertFails(create({ officeLocation: loc('meena') }));
  });
});

describe('places: owner update', () => {
  it('set office and other and the primary: allowed', async () => {
    await assertSucceeds(update('ravi', 'legacy', {
      officeAddress: '12 Market Road',
      otherAddress: 'Weekly market',
      primaryPlace: 'other',
    }));
  });
  it('change the primary to an existing place: allowed', async () => {
    await assertSucceeds(update('ravi', 'full', { primaryPlace: 'home' }));
  });
  it('change the primary to a missing place: denied', async () => {
    await assertFails(update('ravi', 'legacy', { primaryPlace: 'other' }));
  });
  it('clear every place with the primary: allowed', async () => {
    await assertSucceeds(update('ravi', 'full', {
      location: deleteField(),
      officeAddress: deleteField(),
      officeLocation: deleteField(),
      otherAddress: deleteField(),
      primaryPlace: deleteField(),
    }));
  });
  it('a 201-char address: denied', async () => {
    await assertFails(update('ravi', 'plain', { otherAddress: 'a'.repeat(201) }));
  });
  it('replace the office location with a fix by someone else: denied', async () => {
    await assertFails(update('ravi', 'full', { officeLocation: loc('meena', 5) }));
  });
  it('an unrelated edit keeps a carried-over office location: allowed', async () => {
    await assertSucceeds(update('ravi', 'full', { notes: 'Pays on Mondays' }));
  });
  it('archive with a stale primaryPlace: allowed', async () => {
    await assertSucceeds(updateDoc(doc(as('ravi'), path('stale')), {
      archived: true, updatedAt: Timestamp.now(),
    }));
  });
});

describe('places: old-client shapes (1.0.0 / 1.1.0)', () => {
  it('owner edit of name / notes only: allowed', async () => {
    await assertSucceeds(update('ravi', 'full', { name: 'Anita S', nameLower: 'anita s' }));
  });
  it("owner clears location while primaryPlace == 'home': allowed", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), path('full')), { primaryPlace: 'home' });
    });
    await assertSucceeds(update('ravi', 'full', { location: deleteField() }));
  });
  it('member capture of location: allowed', async () => {
    await assertSucceeds(capture('meena', 'legacy', 'location', loc('meena', 6)));
  });
});

describe('places: member capture', () => {
  it('collector captures home: allowed', async () => {
    await assertSucceeds(capture('meena', 'plain', 'location', loc('meena')));
  });
  it('collector captures office: allowed', async () => {
    await assertSucceeds(capture('meena', 'plain', 'officeLocation', loc('meena')));
  });
  it('collector clears office: allowed', async () => {
    await assertSucceeds(capture('meena', 'full', 'officeLocation', deleteField()));
  });
  it('collector office fix stamped with someone else: denied', async () => {
    await assertFails(capture('meena', 'plain', 'officeLocation', loc('ravi')));
  });
  it('collector edits an address: denied', async () => {
    await assertFails(capture('meena', 'plain', 'officeAddress', '12 Market Road'));
  });
  it('collector edits the primary: denied', async () => {
    await assertFails(capture('meena', 'full', 'primaryPlace', 'home'));
  });
  it('collector captures home and office in one write: denied', async () => {
    await assertFails(updateDoc(doc(as('meena'), path('plain')), {
      location: loc('meena'), officeLocation: loc('meena'), updatedAt: Timestamp.now(),
    }));
  });
  it('non-member capture: denied', async () => {
    await assertFails(capture('stranger', 'plain', 'officeLocation', loc('stranger')));
  });
});
