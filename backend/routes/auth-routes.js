import { Router } from "express";
import { publicUser, validString } from "../auth-service.js";

export class AuthRoutes {
  constructor({ database, authService, rateLimiter }) {
    this.database = database;
    this.authService = authService;
    this.rateLimiter = rateLimiter;
    this.router = Router();
    this.registerRoutes();
  }

  registerRoutes() {
    this.router.post(
      "/register",
      this.rateLimiter,
      this.asyncRoute(this.register),
    );
    this.router.post("/login", this.rateLimiter, this.asyncRoute(this.login));
    this.router.get("/me", this.authService.authenticate, this.me);
  }

  asyncRoute(handler) {
    return (req, res, next) => {
      Promise.resolve(handler(req, res, next)).catch(next);
    };
  }

  register = async (req, res) => {
    const { name, email, password, role } = req.body ?? {};
    const normalizedEmail =
      typeof email === "string" ? email.trim().toLowerCase() : "";
    if (
      !validString(name, 2, 80) ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail) ||
      typeof password !== "string" ||
      password.length < 8 ||
      password.length > 128 ||
      !["customer", "seller", "partner"].includes(role)
    ) {
      return res.status(400).json({
        error: "Periksa nama, email, password (minimal 8 karakter), dan jenis akun.",
      });
    }

    try {
      const result = await this.authService.register({
        name,
        email: normalizedEmail,
        password,
        role,
      });
      res.status(201).json(result);
    } catch (error) {
      if (error.code === "SQLITE_CONSTRAINT_UNIQUE") {
        return res.status(409).json({ error: "Email sudah terdaftar." });
      }
      console.error("Pendaftaran gagal:", error);
      res.status(500).json({ error: "Pendaftaran gagal. Coba lagi nanti." });
    }
  };

  login = async (req, res) => {
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";
    const password =
      typeof req.body?.password === "string" ? req.body.password : "";
    const result = await this.authService.login(email, password);
    if (result.error) {
      return res.status(result.status).json({
        error: result.error,
        ...result.details,
      });
    }
    res.json(result);
  };

  me = (req, res) => {
    res.json({ user: publicUser(req.user) });
  };
}
