// Create a staff login with a bcrypt-hashed password. Refuses an email that already exists.
// Usage:  node scripts/create-user.js staff@example.com "a-strong-password"
require("dotenv").config();
const bcrypt = require("bcrypt");
const pool = require("../BackEnd/src/db");

(async () => {
  const [email, password] = process.argv.slice(2);
  if (!email || !password) {
    console.error('Usage: node scripts/create-user.js <email> "<password>"');
    process.exit(1);
  }
  if (password.length < 8) {
    console.error("Use a password of at least 8 characters.");
    process.exit(1);
  }
  const hash = await bcrypt.hash(password, 10);
  const result = await pool.query(
    `INSERT INTO login (email, password) VALUES ($1, $2)
     ON CONFLICT (email) DO NOTHING`,
    [email, hash]
  );
  if (result.rowCount === 0) {
    console.error(`${email} already exists`);
    await pool.end();
    process.exit(1);
  }
  console.log(`Saved login for ${email}`);
  await pool.end();
})().catch((e) => { console.error(e.message); process.exit(1); });