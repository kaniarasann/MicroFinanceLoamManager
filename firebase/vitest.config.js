import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['test/**/*.test.js'],
    // One emulator database shared by all tests: run files and tests serially.
    fileParallelism: false,
    sequence: { concurrent: false },
    testTimeout: 20000,
    hookTimeout: 30000,
    // Sprint 10: `npm test` starts the Firestore (8080) and Storage (9199)
    // emulators. The Storage rules read Firestore, so the storage tests must
    // use the emulators' project id (`demo-nordic`).
    env: {
      FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080',
      FIREBASE_STORAGE_EMULATOR_HOST: '127.0.0.1:9199',
    },
  },
});
