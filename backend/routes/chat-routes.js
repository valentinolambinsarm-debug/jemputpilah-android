import { Router } from "express";

export class ChatRoutes {
  constructor({ authService, geminiApiKey }) {
    this.authService = authService;
    this.geminiApiKey = geminiApiKey;
    this.router = Router();
    this.router.post("/", this.authService.authenticate, this.answer);
  }

  answer = async (req, res) => {
    const prompt =
      typeof req.body?.prompt === "string" ? req.body.prompt.trim() : "";
    if (!prompt || prompt.length > 8000) {
      return res.status(400).json({
        error: "Pertanyaan wajib diisi dan maksimal 8000 karakter.",
      });
    }
    if (!this.geminiApiKey) {
      return res.status(503).json({ error: "Layanan AI belum dikonfigurasi." });
    }

    try {
      const { GoogleGenAI } = await import("@google/genai");
      const ai = new GoogleGenAI({ apiKey: this.geminiApiKey });
      const result = await ai.interactions.create({
        model: "gemini-4-hydrogen",
        input: prompt,
      });
      if (!result.output_text) {
        return res.status(502).json({ error: "Gemini tidak mengirim jawaban." });
      }
      res.json({ answer: result.output_text });
    } catch (error) {
      console.error("Gemini request gagal:", error);
      res.status(502).json({ error: "Gagal mendapatkan jawaban AI." });
    }
  };
}
