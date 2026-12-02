import { Router } from "express";
import { validString } from "../auth-service.js";

export class PickupRoutes {
  constructor({ database, authService }) {
    this.database = database;
    this.authService = authService;
    this.router = Router();
    this.registerRoutes();
  }

  registerRoutes() {
    this.router.post(
      "/pickups",
      this.authService.authenticate,
      this.authService.allowRoles("customer"),
      this.create,
    );
    this.router.get(
      "/pickups/mine",
      this.authService.authenticate,
      this.authService.allowRoles("customer"),
      this.listMine,
    );
    this.router.get(
      "/partner/pickups",
      this.authService.authenticate,
      this.authService.allowRoles("partner"),
      this.listPartner,
    );
    this.router.post(
      "/partner/pickups/:id/accept",
      this.authService.authenticate,
      this.authService.allowRoles("partner"),
      this.accept,
    );
    this.router.post(
      "/partner/pickups/:id/complete",
      this.authService.authenticate,
      this.authService.allowRoles("partner"),
      this.complete,
    );
  }

  create = (req, res) => {
    const {
      wasteType,
      estimatedWeight,
      address,
      latitude,
      longitude,
      scheduledAt,
    } = req.body ?? {};
    const date = typeof scheduledAt === "string" ? new Date(scheduledAt) : null;
    if (
      !["anorganik", "residu"].includes(wasteType) ||
      typeof estimatedWeight !== "number" ||
      !Number.isFinite(estimatedWeight) ||
      estimatedWeight <= 0 ||
      !validString(address, 8, 500) ||
      !date ||
      Number.isNaN(date.getTime()) ||
      date <= new Date() ||
      ((latitude == null) !== (longitude == null)) ||
      (latitude != null &&
        (!Number.isFinite(latitude) || latitude < -90 || latitude > 90)) ||
      (longitude != null &&
        (!Number.isFinite(longitude) || longitude < -180 || longitude > 180))
    ) {
      return res.status(400).json({ error: "Data penjemputan tidak valid." });
    }

    const result = this.database.prepare(`
      INSERT INTO pickups
        (customer_id, waste_type, estimated_weight, address, latitude, longitude, scheduled_at)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    `).run(
      req.user.id,
      wasteType,
      estimatedWeight,
      address.trim(),
      latitude ?? null,
      longitude ?? null,
      date.toISOString(),
    );
    res.status(201).json({
      pickup: this.findById(Number(result.lastInsertRowid)),
    });
  };

  listMine = (req, res) => {
    const pickups = this.database.prepare(
      "SELECT * FROM pickups WHERE customer_id = ? ORDER BY created_at DESC",
    ).all(req.user.id);
    res.json({ pickups });
  };

  listPartner = (req, res) => {
    const pickups = this.database.prepare(`
      SELECT p.id, p.waste_type, p.estimated_weight, p.address, p.latitude, p.longitude,
             p.scheduled_at, p.status, u.name AS customer_name
      FROM pickups p JOIN users u ON u.id = p.customer_id
      WHERE p.status = 'open' OR (p.partner_id = ? AND p.status = 'accepted')
      ORDER BY p.scheduled_at ASC
    `).all(req.user.id);
    res.json({ pickups });
  };

  accept = (req, res) => {
    const pickupId = Number(req.params.id);
    const result = this.database.prepare(`
      UPDATE pickups SET partner_id = ?, status = 'accepted'
      WHERE id = ? AND status = 'open'
    `).run(req.user.id, pickupId);
    if (result.changes === 0) {
      return res.status(409).json({
        error: "Jadwal sudah diambil mitra lain atau tidak tersedia.",
      });
    }
    res.json({ pickup: this.findById(pickupId) });
  };

  complete = (req, res) => {
    const pickupId = Number(req.params.id);
    const verifiedWeight = req.body?.verifiedWeight;
    if (
      typeof verifiedWeight !== "number" ||
      !Number.isFinite(verifiedWeight) ||
      verifiedWeight <= 0
    ) {
      return res.status(400).json({ error: "Berat aktual harus lebih dari 0 kg." });
    }

    this.database.exec("BEGIN IMMEDIATE");
    try {
      const pickup = this.database.prepare(`
        SELECT * FROM pickups WHERE id = ? AND partner_id = ? AND status = 'accepted'
      `).get(pickupId, req.user.id);
      if (!pickup) {
        this.database.exec("ROLLBACK");
        return res.status(409).json({ error: "Jadwal tidak dapat diselesaikan." });
      }
      const points = Math.floor(verifiedWeight * 10);
      this.database.prepare(`
        UPDATE pickups SET status = 'completed', verified_weight = ?, points_awarded = ?
        WHERE id = ?
      `).run(verifiedWeight, points, pickupId);
      this.database.prepare("UPDATE users SET points = points + ? WHERE id = ?")
        .run(points, pickup.customer_id);
      this.database.exec("COMMIT");
    } catch (error) {
      this.database.exec("ROLLBACK");
      throw error;
    }
    res.json({ message: "Penjemputan selesai dan poin sudah diberikan." });
  };

  findById(id) {
    return this.database.prepare("SELECT * FROM pickups WHERE id = ?").get(id);
  }
}
