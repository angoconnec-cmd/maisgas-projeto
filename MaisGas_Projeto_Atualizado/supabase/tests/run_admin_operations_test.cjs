// From the Flutter project root:
// npm install --prefix /tmp/maisgas-admin-pg --no-save @electric-sql/pglite@0.6.3
// NODE_PATH=/tmp/maisgas-admin-pg/node_modules node supabase/tests/run_admin_operations_test.cjs
const { PGlite } = require('@electric-sql/pglite');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

async function run() {
  const db = new PGlite();
  const migrationName = '20261208230046_admin_operations.sql';
  const defaultMigration = path.join(__dirname, '..', 'migrations', migrationName);
  const migration = process.argv[2] || (
    fs.existsSync(defaultMigration) ? defaultMigration : path.join(__dirname, migrationName)
  );
  const read = filename => fs.readFileSync(filename, 'utf8');
  try {
    await db.exec(read(path.join(__dirname, 'admin_operations_bootstrap.sql')));
    await db.exec(read(migration));
    await db.exec("set maisgas.allow_admin_test='yes'");
    await db.exec(read(path.join(__dirname, 'admin_operations_test.sql')));
    const {rows} = await db.query('select count(*)::int as n from auth.users');
    assert.equal(rows[0].n, 0, 'synthetic fixtures must be rolled back');
    console.log('PASS: migration, admin operations, isolation, and fixture rollback');
  } finally {
    await db.close();
  }
}
run().catch(error => {
  console.error(error.message, error.code, error.where || '');
  process.exitCode = 1;
});
