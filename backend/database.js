import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { hashPassword } from "./auth.js";

export class Database {
  constructor(path) {
    mkdirSync(dirname(path), { recursive: true });
    this.connection = new DatabaseSync(path);
    this.connection.exec(`
      PRAGMA foreign_keys = ON;
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE COLLATE NOCASE,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL CHECK (role IN ('admin', 'customer', 'seller', 'partner')),
        status TEXT NOT NULL CHECK (status IN ('active', 'pending', 'rejected')),
        points INTEGER NOT NULL DEFAULT 0 CHECK (points >= 0),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );
      CREATE TABLE IF NOT EXISTS products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        seller_id INTEGER NOT NULL REFERENCES users(id),
        name TEXT NOT NULL,
        description TEXT NOT NULL,
        price INTEGER NOT NULL CHECK (price > 0),
        stock INTEGER NOT NULL CHECK (stock >= 0),
        status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'inactive')),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );
      CREATE TABLE IF NOT EXISTS pickups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL REFERENCES users(id),
        partner_id INTEGER REFERENCES users(id),
        waste_type TEXT NOT NULL CHECK (waste_type IN ('anorganik', 'residu')),
        estimated_weight REAL NOT NULL CHECK (estimated_weight > 0),
        verified_weight REAL CHECK (verified_weight > 0),
        address TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        scheduled_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'open'
          CHECK (status IN ('open', 'accepted', 'completed', 'cancelled')),
        points_awarded INTEGER NOT NULL DEFAULT 0 CHECK (points_awarded >= 0),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );
    `);
  }

  get connectionHandle() {
    return this.connection;
  }

  async seedAdmin(email, password) {
    const existing = this.connection
      .prepare("SELECT id, role FROM users WHERE email = ?")
      .get(email);
    if (existing && existing.role !== "admin") {
      throw new Error("ADMIN_EMAIL sudah digunakan akun non-admin; gunakan email admin lain.");
    }
    if (!existing) {
      const passwordHash = await hashPassword(password);
      this.connection.prepare(
        "INSERT INTO users (name, email, password_hash, role, status) VALUES (?, ?, ?, 'admin', 'active')",
      ).run("Administrator JemputPilah", email, passwordHash);
    }
  }

  async resetAdminCredentials(email, password) {
    const existing = this.connection
      .prepare("SELECT id, role FROM users WHERE email = ?")
      .get(email);
    if (existing && existing.role !== "admin") {
      throw new Error("ADMIN_EMAIL sudah digunakan akun non-admin; gunakan email admin lain.");
    }

    const passwordHash = await hashPassword(password);
    if (existing) {
      this.connection.prepare(
        "UPDATE users SET password_hash = ?, status = 'active' WHERE id = ?",
      ).run(passwordHash, existing.id);
    } else {
      this.connection.prepare(
        "INSERT INTO users (name, email, password_hash, role, status) VALUES (?, ?, ?, 'admin', 'active')",
      ).run("Administrator JemputPilah", email, passwordHash);
    }
  }

  close() {
    this.connection.close();
  }
}
