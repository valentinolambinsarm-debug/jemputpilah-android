import { Router } from "express";
import { publicUser } from "../auth-service.js";

export class AdminRoutes {
  constructor({ database, authService }) {
    this.database = database;
    this.authService = authService;
    this.router = Router();
    this.registerRoutes();
  }

  registerRoutes() {
    const adminOnly = [
      this.authService.authenticate,
      this.authService.allowRoles("admin"),
    ];
    this.router.get("/summary", ...adminOnly, this.summary);
    this.router.get("/users", ...adminOnly, this.listUsers);
    this.router.patch("/users/:id/status", ...adminOnly, this.updateUserStatus);
    this.router.get("/pickups", ...adminOnly, this.listPickups);
  }

  summary = (_req, res) => {
    const scalar = (sql) => this.database.prepare(sql).get().count;
    res.json({
      users: scalar("SELECT COUNT(*) AS count FROM users WHERE role != 'admin'"),
      pendingApprovals: scalar("SELECT COUNT(*) AS count FROM users WHERE status = 'pending'"),
      activeSellers: scalar("SELECT COUNT(*) AS count FROM users WHERE role = 'seller' AND status = 'active'"),
      activePartners: scalar("SELECT COUNT(*) AS count FROM users WHERE role = 'partner' AND status = 'active'"),
      openPickups: scalar("SELECT COUNT(*) AS count FROM pickups WHERE status = 'open'"),
      activeProducts: scalar("SELECT COUNT(*) AS count FROM products WHERE status = 'active'"),
    });
  };

  listUsers = (req, res) => {
    const status = req.query.status;
    const users = status
      ? this.database.prepare(`
          SELECT id, name, email, role, status, points, created_at
          FROM users WHERE status = ? ORDER BY created_at DESC
        `).all(status)
      : this.database.prepare(`
          SELECT id, name, email, role, status, points, created_at
          FROM users ORDER BY created_at DESC
        `).all();
    res.json({ users: users.map(publicUser) });
  };

  updateUserStatus = (req, res) => {
    const { status } = req.body ?? {};
    if (!["active", "rejected"].includes(status)) {
      return res.status(400).json({ error: "Status harus active atau rejected." });
    }
    const result = this.database.prepare(`
      UPDATE users SET status = ?
      WHERE id = ? AND role IN ('seller', 'partner') AND status = 'pending'
    `).run(status, Number(req.params.id));
    if (result.changes === 0) {
      return res.status(404).json({ error: "Pengajuan tidak ditemukan." });
    }
    res.json({
      message: `Pengajuan ${status === "active" ? "disetujui" : "ditolak"}.`,
    });
  };

  listPickups = (_req, res) => {
    const pickups = this.database.prepare(`
      SELECT p.*, c.name AS customer_name, m.name AS partner_name
      FROM pickups p JOIN users c ON c.id = p.customer_id
      LEFT JOIN users m ON m.id = p.partner_id
      ORDER BY p.created_at DESC
    `).all();
    res.json({ pickups });
  };
}
