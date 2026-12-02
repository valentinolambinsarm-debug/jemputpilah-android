import "dotenv/config";
import express from "express";
import { AuthRateLimiter, AuthService } from "./auth-service.js";
import { loadConfig } from "./config.js";
import { Database } from "./database.js";
import { AdminRoutes } from "./routes/admin-routes.js";
import { AuthRoutes } from "./routes/auth-routes.js";
import { ChatRoutes } from "./routes/chat-routes.js";
import { PickupRoutes } from "./routes/pickup-routes.js";
import { ProductRoutes } from "./routes/product-routes.js";

class JemputPilahServer {
  constructor(config) {
    this.config = config;
    this.database = new Database(config.databasePath);
    this.authService = new AuthService(
      this.database.connectionHandle,
      config.jwtSecret,
    );
    this.app = express();
  }

  async initialize() {
    await this.database.seedAdmin(
      this.config.adminEmail,
      this.config.adminPassword,
    );
    this.configureMiddleware();
    this.registerRoutes();
    return this;
  }

  configureMiddleware() {
    this.app.disable("x-powered-by");
    this.app.use(express.json({ limit: "32kb" }));
  }

  registerRoutes() {
    const rateLimiter = new AuthRateLimiter().middleware;
    this.app.get("/health", (_req, res) => res.json({ status: "ok" }));
    this.app.use(
      "/api/auth",
      new AuthRoutes({
        database: this.database.connectionHandle,
        authService: this.authService,
        rateLimiter,
      }).router,
    );
    this.app.use(
      "/api/chat",
      new ChatRoutes({
        authService: this.authService,
        geminiApiKey: this.config.geminiApiKey,
      }).router,
    );
    this.app.use(
      "/api",
      new ProductRoutes({
        database: this.database.connectionHandle,
        authService: this.authService,
      }).router,
    );
    this.app.use(
      "/api",
      new PickupRoutes({
        database: this.database.connectionHandle,
        authService: this.authService,
      }).router,
    );
    this.app.use(
      "/api/admin",
      new AdminRoutes({
        database: this.database.connectionHandle,
        authService: this.authService,
      }).router,
    );
    this.app.use((_req, res) => {
      res.status(404).json({ error: "Endpoint tidak ditemukan." });
    });
    this.app.use(this.handleErrors);
  }

  handleErrors(error, _req, res, _next) {
    if (error instanceof SyntaxError && "body" in error) {
      return res.status(400).json({ error: "JSON request tidak valid." });
    }
    console.error("Request gagal:", error);
    res.status(500).json({ error: "Terjadi kesalahan pada server." });
  }

  listen() {
    return this.app.listen(this.config.port, "0.0.0.0", () => {
      console.log(
        `Backend JemputPilah berjalan di port ${this.config.port}`,
      );
    });
  }

  close() {
    this.database.close();
  }
}

let server;
try {
  server = new JemputPilahServer(loadConfig());
  await server.initialize();
  server.listen();
} catch (error) {
  server?.close();
  console.error("Backend JemputPilah gagal dimulai:", error.message);
  process.exitCode = 1;
}
