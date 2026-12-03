// Sprint 10 (Task 33): Cloud Storage rules for attachment files. The Storage
// rules read Firestore (cross-service `firestore.get` / `exists`), so this
// file needs both the Storage (9199) and Firestore (8080) emulators, and the
// Firestore seed must live in the same project the Storage emulator reads:
// the `--project demo-nordic` that `npm test` starts the emulators with.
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
import { Timestamp, doc, setDoc } from 'firebase/firestore';
import { deleteObject, getBytes, ref, uploadBytes } from 'firebase/storage';

const here = dirname(fileURLToPath(import.meta.url));
const PROJECT = 'demo-nordic';
const CID = 'S10ST';
const OTHER = 'S10ST-OTHER';
const KB = 1024;

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const st = (uid) => (uid == null
  ? env.unauthenticatedContext().storage()
  : env.authenticatedContext(uid).storage());
const path = (id, cid = CID) => `companies/${cid}/attachments/${id}`;
const bytes = (n) => new Uint8Array(n).fill(7);
const upload = (uid, id, n = 2 * KB, contentType = 'image/jpeg', cid = CID) =>
  uploadBytes(ref(st(uid), path(id, cid)), bytes(n), { contentType, customMetadata: { cid, attachmentId: id } });

const company = (owners) => ({
  name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
  ownerUids: owners, nextLoanNo: 7, createdBy: owners[0], createdAt: Timestamp.now(), schemaVersion: 1,
});
const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
});
const att = (id, uid, over = {}, cid = CID) => ({
  parentKind: 'contract', parentId: 'c1', contractId: 'c1', borrowerId: 'b1',
  kind: 'image', contentType: 'image/jpeg', fileName: 'Photo.jpg', sizeBytes: 2 * KB,
  storagePath: path(id, cid), status: 'pending', removed: false,
  createdBy: uid, createdByName: uid, createdAt: Timestamp.now(),
  clientCreatedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1, ...over,
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
    storage: {
      rules: readFileSync(resolve(here, '../storage.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 9199,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

const seed = () => env.withSecurityRulesDisabled(async (ctx) => {
  const f = ctx.firestore();
  await setDoc(doc(f, `companies/${CID}`), company(['ravi']));
  await setDoc(doc(f, `companies/${CID}/members/ravi`), member('ravi', 'owner'));
  await setDoc(doc(f, `companies/${CID}/members/meena`), member('meena', 'collector'));
  await setDoc(doc(f, `companies/${OTHER}`), company(['zed']));
  await setDoc(doc(f, `companies/${OTHER}/members/zed`), member('zed', 'owner'));
  const put = (id, uid, over) => setDoc(doc(f, `companies/${CID}/attachments/${id}`), att(id, uid, over));
  await put('img', 'meena');
  await put('pdf', 'meena', { kind: 'pdf', contentType: 'application/pdf', sizeBytes: 900 * KB });
  await put('ravi-file', 'ravi');
  await put('done', 'meena', { status: 'uploaded' });
  await put('stored', 'meena');
  await put('big', 'meena', { kind: 'pdf', contentType: 'application/pdf', sizeBytes: 10 * KB * KB });
  // An already uploaded object, for reads, overwrite and delete.
  await uploadBytes(ref(ctx.storage(), path('stored')), bytes(2 * KB), { contentType: 'image/jpeg' });
});

// env.clearStorage() lists only the bucket root, so it misses nested
// objects like companies/{cid}/attachments/{id}: clear recursively.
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
  await seed();
});

describe('storage: upload (create)', () => {
  it('member with a matching pending doc: allowed (collector image, collector PDF, owner)', async () => {
    await assertSucceeds(upload('meena', 'img'));
    await assertSucceeds(upload('meena', 'pdf', 900 * KB, 'application/pdf'));
    await assertSucceeds(upload('ravi', 'ravi-file'));
  });

  it('size up to sizeBytes + 1 KiB: allowed; beyond it: denied', async () => {
    await assertSucceeds(upload('meena', 'img', 3 * KB));
  });

  it('oversize vs the doc: denied', async () => {
    await assertFails(upload('meena', 'img', 3 * KB + 1));
  });

  it('over 10 MB even when the doc claims it: denied', async () => {
    await assertFails(upload('meena', 'big', 10 * KB * KB + 1, 'application/pdf'));
  });

  it('wrong content type: denied', async () => {
    await assertFails(upload('meena', 'img', 2 * KB, 'image/png'));
    await assertFails(upload('meena', 'img', 2 * KB, 'application/pdf'));
    await assertFails(upload('meena', 'pdf', 2 * KB, 'image/jpeg'));
  });

  it('no metadata doc: denied', async () => {
    await assertFails(upload('meena', 'nodoc'));
  });

  it('another uid\'s doc: denied (owner included)', async () => {
    await assertFails(upload('ravi', 'img'));
    await assertFails(upload('meena', 'ravi-file'));
  });

  it('doc already uploaded: denied', async () => {
    await assertFails(upload('meena', 'done'));
  });

  it('non-member and signed-out: denied', async () => {
    await assertFails(upload('zed', 'img'));
    await assertFails(upload(null, 'img'));
  });

  it('overwrite of an existing object: denied', async () => {
    await assertFails(upload('meena', 'stored'));
  });

  it('any other path: denied', async () => {
    await assertFails(uploadBytes(ref(st('meena'), `companies/${CID}/img`), bytes(KB), { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(st('meena'), `img`), bytes(KB), { contentType: 'image/jpeg' }));
  });
});

describe('storage: delete', () => {
  it('denied for everyone', async () => {
    await assertFails(deleteObject(ref(st('meena'), path('stored'))));
    await assertFails(deleteObject(ref(st('ravi'), path('stored'))));
    await assertFails(deleteObject(ref(st('zed'), path('stored'))));
  });
});

describe('storage: read', () => {
  it('owner and collector allowed; non-member and signed-out denied', async () => {
    await assertSucceeds(getBytes(ref(st('meena'), path('stored'))));
    await assertSucceeds(getBytes(ref(st('ravi'), path('stored'))));
    await assertFails(getBytes(ref(st('zed'), path('stored'))));
    await assertFails(getBytes(ref(st(null), path('stored'))));
  });
});
