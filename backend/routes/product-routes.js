import { Router } from "express";
import { validString } from "../auth-service.js";

export class ProductRoutes {
  constructor({ database, authService }) {
    this.database = database;
    this.authService = authService;
    this.router = Router();
    this.registerRoutes();
  }

  registerRoutes() {
    this.router.get("/products", this.listPublic);
    this.router.get(
      "/seller/products",
      this.authService.authenticate,
      this.authService.allowRoles("seller"),
      this.listSeller,
    );
    this.router.post(
      "/seller/products",
      this.authService.authenticate,
      this.authService.allowRoles("seller"),
      this.create,
    );
    this.router.patch(
      "/seller/products/:id",
      this.authService.authenticate,
      this.authService.allowRoles("seller"),
      this.update,
    );
    this.router.delete(
      "/seller/products/:id",
      this.authService.authenticate,
      this.authService.allowRoles("seller"),
      this.delete,
    );
  }

  listPublic = (_req, res) => {
    const products = this.database.prepare(`
      SELECT p.id, p.name, p.description, p.price, p.stock, p.created_at,
             u.name AS seller_name
      FROM products p JOIN users u ON u.id = p.seller_id
      WHERE p.status = 'active' AND p.stock > 0 AND u.status = 'active'
      ORDER BY p.created_at DESC
    `).all();
    res.json({ products });
  };

  listSeller = (req, res) => {
    const products = this.database.prepare(
      "SELECT * FROM products WHERE seller_id = ? ORDER BY created_at DESC",
    ).all(req.user.id);
    res.json({ products });
  };

  create = (req, res) => {
    const { name, description, price, stock } = req.body ?? {};
    if (!this.isValidProduct({ name, description, price, stock })) {
      return res.status(400).json({
        error: "Nama, deskripsi, harga positif, dan stok wajib valid.",
      });
    }
    const result = this.database.prepare(
      "INSERT INTO products (seller_id, name, description, price, stock) VALUES (?, ?, ?, ?, ?)",
    ).run(req.user.id, name.trim(), description.trim(), price, stock);
    res.status(201).json({
      product: this.database.prepare("SELECT * FROM products WHERE id = ?")
        .get(Number(result.lastInsertRowid)),
    });
  };

  update = (req, res) => {
    const productId = Number(req.params.id);
    const product = this.database.prepare(
      "SELECT * FROM products WHERE id = ? AND seller_id = ?",
    ).get(productId, req.user.id);
    if (!product) {
      return res.status(404).json({ error: "Produk tidak ditemukan." });
    }

    const { name, description, price, stock, status } = req.body ?? {};
    const next = {
      name: name ?? product.name,
      description: description ?? product.description,
      price: price ?? product.price,
      stock: stock ?? product.stock,
      status: status ?? product.status,
    };
    if (
      !this.isValidProduct(next) ||
      !["active", "inactive"].includes(next.status)
    ) {
      return res.status(400).json({ error: "Data produk tidak valid." });
    }
    this.database.prepare(`
      UPDATE products SET name = ?, description = ?, price = ?, stock = ?, status = ?
      WHERE id = ? AND seller_id = ?
    `).run(
      next.name.trim(),
      next.description.trim(),
      next.price,
      next.stock,
      next.status,
      productId,
      req.user.id,
    );
    res.json({
      product: this.database.prepare("SELECT * FROM products WHERE id = ?")
        .get(productId),
    });
  };

  delete = (req, res) => {
    const result = this.database.prepare(
      "DELETE FROM products WHERE id = ? AND seller_id = ?",
    ).run(Number(req.params.id), req.user.id);
    if (result.changes === 0) {
      return res.status(404).json({ error: "Produk tidak ditemukan." });
    }
    res.status(204).end();
  };

  isValidProduct({ name, description, price, stock }) {
    return validString(name, 2, 100) &&
      validString(description, 5, 1000) &&
      Number.isSafeInteger(price) &&
      price > 0 &&
      Number.isSafeInteger(stock) &&
      stock >= 0;
  }
}
