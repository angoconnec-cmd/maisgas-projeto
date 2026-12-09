// npm install --prefix /tmp/maisgas-support-node --no-save @electric-sql/pglite@0.6.3
// NODE_PATH=/tmp/maisgas-support-node/node_modules node supabase/tests/run_support_tickets_test.cjs
const { PGlite } = require('@electric-sql/pglite');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

async function main() {
  const db = new PGlite();
  const migrations = path.join(__dirname, '..', 'migrations');
  const matching = suffix => {
    const matches = fs.readdirSync(migrations).filter(name => name.endsWith(suffix));
    assert.equal(matches.length, 1, 'expected migration ' + suffix);
    return path.join(migrations, matches[0]);
  };
  const read = filename => fs.readFileSync(filename, 'utf8');
  try {
    await db.exec(read(path.join(__dirname, 'admin_operations_bootstrap.sql')));
    await db.exec(read(matching('_admin_operations.sql')));
    await db.exec(read(matching('_support_tickets.sql')));
    await db.exec("set maisgas.allow_support_test='yes'");
    await db.exec(read(path.join(__dirname, 'support_tickets_test.sql')));
    const {rows} = await db.query('select count(*)::int as n from public.support_tickets');
    assert.equal(rows[0].n, 0, 'all support test fixtures must roll back');
    console.log('PASS: support ticket migration, routes, permissions, rate limit, workflow and rollback');
  } finally {
    await db.close();
  }
}
main().catch(error => {
  console.error(error.message, error.code, error.where || '');
  process.exitCode = 1;
});
