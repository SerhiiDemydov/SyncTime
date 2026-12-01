import { formatTelegramPhotoCaption, getKyivDateParts } from '../src/shared/schedule.ts';
import { getSchedules } from '../server/scheduleService.ts';
import { renderSchedulePng } from '../server/chartRenderer.ts';

function getKyivUtcOffsetHours(date: Date = new Date()): number {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Europe/Kyiv',
    timeZoneName: 'shortOffset',
  }).formatToParts(date);
  const tz = parts.find((p) => p.type === 'timeZoneName')?.value ?? 'GMT+2';
  const match = tz.match(/GMT([+-]\d+)/);
  return match ? Number(match[1]) : 2;
}

function getUtcHourFromCron(cronExpr: string): number | null {
  const fields = cronExpr.trim().split(/\s+/);
  if (fields.length < 2) return null;
  const hourNum = Number(fields[1]);
  return Number.isInteger(hourNum) && hourNum >= 0 && hourNum <= 23 ? hourNum : null;
}

async function sendTelegramPhoto(
  token: string,
  chatId: string,
  pngBuffer: Buffer,
  caption: string,
): Promise<void> {
  const url = `https://api.telegram.org/bot${encodeURIComponent(token)}/sendPhoto`;
  const form = new FormData();
  form.append('chat_id', chatId);
  form.append('caption', caption);
  form.append('parse_mode', 'HTML');
  form.append('photo', new Blob([new Uint8Array(pngBuffer)], { type: 'image/png' }), 'schedule.png');

  const res = await fetch(url, {
    method: 'POST',
    body: form,
  });

  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`Telegram sendPhoto error ${res.status} for chat ${chatId}: ${body}`);
  }
}

async function main(): Promise<void> {
  const token = process.env.TELEGRAM_BOT_TOKEN?.trim();
  const chatIdsRaw = process.env.TELEGRAM_CHAT_ID?.trim();
  const targetHourRaw = (process.env.TARGET_KYIV_HOUR ?? process.env.ONLY_AT_KYIV_HOUR)?.trim();
  const triggerCron = process.env.TRIGGER_CRON?.trim();
  const forceSend = process.env.FORCE_SEND === 'true';

  if (!token) {
    throw new Error('Missing TELEGRAM_BOT_TOKEN environment variable.');
  }
  if (!chatIdsRaw) {
    throw new Error('Missing TELEGRAM_CHAT_ID environment variable.');
  }

  if (!forceSend && targetHourRaw) {
    const targetHour = Number(targetHourRaw);
    if (Number.isFinite(targetHour)) {
      const now = new Date();
      const cronUtcHour = triggerCron ? getUtcHourFromCron(triggerCron) : null;

      if (cronUtcHour !== null) {
        const offset = getKyivUtcOffsetHours(now);
        const scheduledKyivHour = (cronUtcHour + offset) % 24;
        if (scheduledKyivHour !== targetHour) {
          console.log(
            `Skipping cron "${triggerCron}": UTC+${offset} maps to ${scheduledKyivHour}:xx Kyiv, target is ${targetHour}:xx Kyiv.`,
          );
          return;
        }
      } else {
        const { nowMin, nowFormatted } = getKyivDateParts(now);
        const currentKyivHour = Math.floor(nowMin / 60);
        if (currentKyivHour !== targetHour) {
          console.log(
            `Skipping notification: Kyiv time is ${nowFormatted} (hour ${currentKyivHour}), target hour is ${targetHour}.`,
          );
          return;
        }
      }
    }
  }

  const chatIds = chatIdsRaw
    .split(',')
    .map((id) => id.trim())
    .filter(Boolean);

  if (chatIds.length === 0) {
    throw new Error('TELEGRAM_CHAT_ID does not contain any valid chat IDs.');
  }

  const schedules = await getSchedules(true);
  const caption = formatTelegramPhotoCaption(schedules.today, 'full');
  const pngBuffer = renderSchedulePng(schedules.today, 'full');

  for (const chatId of chatIds) {
    await sendTelegramPhoto(token, chatId, pngBuffer, caption);
    console.log(`Sent visual schedule PNG to chat ${chatId} (${schedules.today.dateStr}).`);
  }
}

main().catch((err) => {
  const message = err instanceof Error ? err.message : String(err);
  console.error(message);
  process.exit(1);
});
