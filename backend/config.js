import { resolve } from "node:path";

export function loadConfig(env = process.env) {
  const jwtSecret = env.JWT_SECRET;
  const adminEmail = env.ADMIN_EMAIL?.trim().toLowerCase();
  const adminPassword = env.ADMIN_PASSWORD;

  if (!jwtSecret || jwtSecret.length < 32) {
    throw new Error("JWT_SECRET wajib diisi dengan nilai acak minimal 32 karakter.");
  }
  if (!adminEmail || !adminPassword || adminPassword.length < 12) {
    throw new Error("Atur ADMIN_EMAIL dan ADMIN_PASSWORD (minimal 12 karakter) di backend/.env.");
  }

  return {
    jwtSecret,
    adminEmail,
    adminPassword,
    geminiApiKey: env.GEMINI_API_KEY,
    port: Number(env.PORT ?? 3000),
    databasePath: resolve(env.DATABASE_PATH ?? "./data/jemputpilah.sqlite"),
  };
}
