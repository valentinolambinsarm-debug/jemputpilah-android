import "dotenv/config";
import { resolve } from "node:path";
import { Database } from "./database.js";

const email = process.env.ADMIN_EMAIL?.trim().toLowerCase();
const password = process.env.ADMIN_PASSWORD;
if (!email || !password || password.length < 12) {
  throw new Error("Atur ADMIN_EMAIL dan ADMIN_PASSWORD (minimal 12 karakter) di backend/.env.");
}

const database = new Database(
  resolve(process.env.DATABASE_PATH ?? "./data/jemputpilah.sqlite"),
);
try {
  await database.resetAdminCredentials(email, password);
  console.log(`Password admin untuk ${email} berhasil disinkronkan dengan konfigurasi.`);
} finally {
  database.close();
}
