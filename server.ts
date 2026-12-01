import 'dotenv/config';
import express from 'express';
import fs from 'fs';
import path from 'path';
import { formatTelegramPhotoCaption } from './src/shared/schedule.ts';
import { getSchedules } from './server/scheduleService.ts';
import { renderSchedulePng } from './server/chartRenderer.ts';
import {
  broadcastTestMessage,
  getBotStatus,
  startTelegramBot,
} from './server/telegramBot.ts';

const PORT = Number(process.env.PORT || 3000);

function stripHtmlForPlainCopy(html: string): string {
  return html
    .replace(/<\/?b>/g, '')
    .replace(/<\/?code>/g, '')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&');
}

async function createServer() {
  const app = express();
  app.use(express.json());

  app.get('/api/health', (_req, res) => {
    res.json({ ok: true, timestamp: new Date().toISOString() });
  });

  app.get('/api/schedules', async (req, res) => {
    try {
      const forceRefresh = req.query.refresh === '1' || req.query.refresh === 'true';
      const payload = await getSchedules(forceRefresh);
      res.json(payload);
    } catch (err) {
      const message = err instanceof Error ? err.message : 'Failed to fetch schedules';
      res.status(502).json({ error: message });
    }
  });

  app.get('/api/telegram/status', (_req, res) => {
    res.json(getBotStatus());
  });

  app.get('/api/telegram/preview', async (req, res) => {
    try {
      const cmdRaw = typeof req.query.cmd === 'string' ? req.query.cmd : 'today';
      const cmd = cmdRaw === 'now' || cmdRaw === 'tomorrow' ? cmdRaw : 'today';
      const payload = await getSchedules(false);

      const htmlMessage =
        cmd === 'now'
          ? formatTelegramPhotoCaption(payload.today, 'now')
          : cmd === 'tomorrow'
            ? formatTelegramPhotoCaption(payload.tomorrow, 'full')
            : formatTelegramPhotoCaption(payload.today, 'full');

      res.json({
        command: `/${cmd}`,
        html: htmlMessage,
        plainText: stripHtmlForPlainCopy(htmlMessage),
        generatedAt: new Date().toISOString(),
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : 'Failed to build Telegram preview';
      res.status(502).json({ error: message });
    }
  });

  app.get('/api/telegram/chart.png', async (req, res) => {
    try {
      const cmdRaw = typeof req.query.cmd === 'string' ? req.query.cmd : 'today';
      const cmd = cmdRaw === 'now' || cmdRaw === 'tomorrow' ? cmdRaw : 'today';
      const payload = await getSchedules(false);
      const day = cmd === 'tomorrow' ? payload.tomorrow : payload.today;
      const mode = cmd === 'now' ? 'now' : 'full';
      const pngBuffer = renderSchedulePng(day, mode);

      res.setHeader('Content-Type', 'image/png');
      res.setHeader('Cache-Control', 'no-store');
      res.send(pngBuffer);
    } catch (err) {
      const message = err instanceof Error ? err.message : 'Failed to render chart PNG';
      res.status(502).json({ error: message });
    }
  });

  app.post('/api/telegram/broadcast', async (_req, res) => {
    try {
      const status = getBotStatus();
      if (!status.configured || !status.running) {
        res.status(400).json({
          error: 'Telegram-бот не активний. Додайте TELEGRAM_BOT_TOKEN у змінні оточення.',
        });
        return;
      }
      const result = await broadcastTestMessage();
      res.json(result);
    } catch (err) {
      const message = err instanceof Error ? err.message : 'Broadcast failed';
      res.status(500).json({ error: message });
    }
  });

  if (process.env.NODE_ENV !== 'production') {
    const { createServer: createViteServer } = await import('vite');
    const vite = await createViteServer({
      server: { middlewareMode: true },
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else {
    const distDir = path.resolve(process.cwd(), 'dist');
    app.use(express.static(distDir));
    app.get('*', (_req, res) => {
      const indexFile = path.resolve(distDir, 'index.html');
      if (fs.existsSync(indexFile)) {
        res.sendFile(indexFile);
      } else {
        res.status(404).send('Build output not found. Run npm run build.');
      }
    });
  }

  app.listen(PORT, '0.0.0.0', () => {
    console.log(`[Server] Listening on http://0.0.0.0:${PORT}`);
    void startTelegramBot();
  });
}

void createServer();
