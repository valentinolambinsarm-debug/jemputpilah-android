import { createToken, hashPassword, verifyPassword, verifyToken } from "./auth.js";

export function publicUser({ password_hash, ...user }) {
  return user;
}

export function validString(value, minLength, maxLength) {
  return typeof value === "string" &&
    value.trim().length >= minLength &&
    value.trim().length <= maxLength;
}

export class AuthService {
  constructor(database, jwtSecret) {
    this.database = database;
    this.jwtSecret = jwtSecret;
  }

  async register({ name, email, password, role }) {
    const passwordHash = await hashPassword(password);
    const status = role === "customer" ? "active" : "pending";
    const result = this.database.prepare(
      "INSERT INTO users (name, email, password_hash, role, status) VALUES (?, ?, ?, ?, ?)",
    ).run(name.trim(), email, passwordHash, role, status);
    const user = this.database
      .prepare("SELECT * FROM users WHERE id = ?")
      .get(Number(result.lastInsertRowid));
    return {
      token: status === "active" ? createToken(user, this.jwtSecret) : null,
      user: publicUser(user),
    };
  }

  async login(email, password) {
    if (!email || email.length > 254 || !password || password.length > 128) {
      return { error: "Email atau password salah.", status: 401 };
    }
    const user = this.database
      .prepare("SELECT * FROM users WHERE email = ?")
      .get(email);
    if (!user || !(await verifyPassword(password, user.password_hash))) {
      return { error: "Email atau password salah.", status: 401 };
    }
    if (user.status === "pending") {
      return {
        error: "Akun mitra/penjual menunggu persetujuan admin.",
        status: 403,
        details: { status: user.status },
      };
    }
    if (user.status !== "active") {
      return { error: "Akun ini tidak aktif. Hubungi admin.", status: 403 };
    }
    return { token: createToken(user, this.jwtSecret), user: publicUser(user) };
  }

  authenticate = (req, res, next) => {
    const authorization = req.get("authorization") ?? "";
    const token = authorization.startsWith("Bearer ") ? authorization.slice(7) : "";
    const claims = verifyToken(token, this.jwtSecret);
    if (!claims) {
      return res.status(401).json({
        error: "Sesi tidak valid atau sudah berakhir. Silakan login lagi.",
      });
    }
    const user = this.database
      .prepare("SELECT * FROM users WHERE id = ?")
      .get(Number(claims.sub));
    if (!user || user.status !== "active" || user.role !== claims.role) {
      return res.status(401).json({
        error: "Akun tidak aktif atau sesi sudah tidak berlaku.",
      });
    }
    req.user = user;
    next();
  };

  allowRoles(...roles) {
    return (req, res, next) => {
      if (!roles.includes(req.user.role)) {
        return res.status(403).json({
          error: "Aksi ini tidak diizinkan untuk peran akunmu.",
        });
      }
      next();
    };
  }
}

export class AuthRateLimiter {
  constructor({ maxAttempts = 30, windowMs = 15 * 60_000 } = {}) {
    this.maxAttempts = maxAttempts;
    this.windowMs = windowMs;
    this.attempts = new Map();
  }

  middleware = (req, res, next) => {
    const now = Date.now();
    const entry = this.attempts.get(req.ip) ?? {
      count: 0,
      resetAt: now + this.windowMs,
    };
    if (entry.resetAt <= now) {
      entry.count = 0;
      entry.resetAt = now + this.windowMs;
    }
    entry.count += 1;
    this.attempts.set(req.ip, entry);
    if (entry.count > this.maxAttempts) {
      return res.status(429).json({
        error: "Terlalu banyak percobaan. Coba lagi beberapa menit.",
      });
    }
    next();
  };
}
