import { formatTelegramDayMessage, getKyivDateParts } from '../src/shared/schedule.ts';
import { getSchedules } from '../server/scheduleService.ts';

async function sendTelegramMessage(
  token: string,
  chatId: string,
  text: string,
): Promise<void> {
  const url = `https://api.telegram.org/bot${encodeURIComponent(token)}/sendMessage`;
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      chat_id: chatId,
      text,
      parse_mode: 'HTML',
      disable_web_page_preview: true,
    }),
  });

  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`Telegram API error ${res.status} for chat ${chatId}: ${body}`);
  }
}

async function main(): Promise<void> {
  const token = process.env.TELEGRAM_BOT_TOKEN?.trim();
  const chatIdsRaw = process.env.TELEGRAM_CHAT_ID?.trim();
  const onlyKyivHourRaw = process.env.ONLY_AT_KYIV_HOUR?.trim();
  const forceSend = process.env.FORCE_SEND === 'true';

  if (!token) {
    throw new Error('Missing TELEGRAM_BOT_TOKEN environment variable.');
  }
  if (!chatIdsRaw) {
    throw new Error('Missing TELEGRAM_CHAT_ID environment variable.');
  }

  if (!forceSend && onlyKyivHourRaw) {
    const targetHour = Number(onlyKyivHourRaw);
    const { nowMin, nowFormatted } = getKyivDateParts(new Date());
    const currentKyivHour = Math.floor(nowMin / 60);
    if (Number.isFinite(targetHour) && currentKyivHour !== targetHour) {
      console.log(
        `Skipping notification: Kyiv time is ${nowFormatted} (hour ${currentKyivHour}), target hour is ${targetHour}.`,
      );
      return;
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
  const message = formatTelegramDayMessage(schedules.today, {
    includeAddresses: true,
    mode: 'full',
  });

  for (const chatId of chatIds) {
    await sendTelegramMessage(token, chatId, message);
    console.log(`Sent daily schedule to chat ${chatId} (${schedules.today.dateStr}).`);
  }
}

main().catch((err) => {
  const message = err instanceof Error ? err.message : String(err);
  console.error(message);
  process.exit(1);
});
