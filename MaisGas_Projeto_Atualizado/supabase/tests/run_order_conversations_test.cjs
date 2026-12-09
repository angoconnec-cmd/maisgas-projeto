// Run from the Flutter source root:
// npm install --prefix /tmp/maisgas-chat-sql --no-save @electric-sql/pglite@0.6.3
// NODE_PATH=/tmp/maisgas-chat-sql/node_modules node supabase/tests/run_order_conversations_test.cjs
const { PGlite } = require('@electric-sql/pglite');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

function readMigration(name) {
  const directory = path.resolve(__dirname, '../migrations');
  const candidates = fs.readdirSync(directory).filter(file => file.endsWith('_' + name + '.sql'));
  assert.equal(candidates.length, 1, 'Expected one migration named ' + name);
  return fs.readFileSync(path.join(directory, candidates[0]), 'utf8');
}

async function run() {
  const db = new PGlite();
  const read = filename => fs.readFileSync(path.resolve(__dirname, filename), 'utf8');
  try {
    await db.exec(read('admin_operations_bootstrap.sql'));
    await db.exec(read('../migrations/20261208230046_admin_operations.sql'));
    await db.exec(readMigration('order_conversations'));
    await db.exec(read('order_conversations_test.sql'));
    const { rows } = await db.query('select count(*)::int as n from auth.users');
    assert.equal(rows[0].n, 0, 'synthetic fixtures must be rolled back');
    console.log('PASS: order communication scope, participant contact, identity, moderation audit and fixture rollback');
  } finally {
    await db.close();
  }
}
run().catch(error => {
  console.error(error.message, error.code, error.where || '');
  process.exitCode = 1;
});
