import { Resvg } from '@resvg/resvg-js';
import {
  formatDurationUk,
  formatMinutes,
} from '../src/shared/schedule.ts';
import type { DayComparison, SlotState, TimeRange } from '../src/shared/schedule.ts';

function escapeXml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function getSlotFill(state: SlotState, isCombined: boolean): string {
  if (state === 'on') {
    return isCombined ? '#10B981' : '#22C55E';
  }
  if (state === 'possible') {
    return '#F59E0B';
  }
  if (state === 'off') {
    return isCombined ? '#1E293B' : '#E11D48';
  }
  return '#334155';
}

function renderTimelineBars(
  segments: TimeRange[],
  xStart: number,
  y: number,
  width: number,
  height: number,
  clipId: string,
  isCombined: boolean,
): string {
  const rects = segments
    .map((seg) => {
      const segX = xStart + (seg.startMin / 1440) * width;
      const segW = Math.max(0.5, ((seg.endMin - seg.startMin) / 1440) * width);
      const fill = getSlotFill(seg.state, isCombined);
      return `<rect x="${segX.toFixed(2)}" y="${y}" width="${segW.toFixed(2)}" height="${height}" fill="${fill}" />`;
    })
    .join('\n      ');

  // Crisp hourly divider lines inside every bar (every 1 hour, emphasized every 3 hours)
  const hourlyDividers: string[] = [];
  for (let h = 1; h < 24; h++) {
    const x = xStart + (h / 24) * width;
    const isMajor = h % 3 === 0;
    hourlyDividers.push(
      `<line x1="${x.toFixed(2)}" y1="${y}" x2="${x.toFixed(2)}" y2="${y + height}" stroke="#0F172A" stroke-width="${
        isMajor ? '1.6' : '1'
      }" stroke-opacity="${isMajor ? '0.68' : '0.38'}" />`,
    );
  }

  // Subtle transition lines for half-hour boundaries
  const halfHourSeparators = segments
    .slice(1)
    .filter((seg) => seg.startMin % 60 !== 0)
    .map((seg) => {
      const sepX = xStart + (seg.startMin / 1440) * width;
      return `<line x1="${sepX.toFixed(2)}" y1="${y}" x2="${sepX.toFixed(2)}" y2="${y + height}" stroke="#0F172A" stroke-width="1" stroke-opacity="0.35" stroke-dasharray="2 2" />`;
    })
    .join('\n      ');

  // Direct time labels inside wide common 'on' bars
  let labels = '';
  if (isCombined) {
    labels = segments
      .filter((seg) => seg.state === 'on')
      .map((seg) => {
        const segX = xStart + (seg.startMin / 1440) * width;
        const segW = ((seg.endMin - seg.startMin) / 1440) * width;
        if (segW < 92) return '';
        const text = `${formatMinutes(seg.startMin)}–${formatMinutes(seg.endMin)}`;
        const centerX = segX + segW / 2;
        const centerY = y + height / 2 + 5;
        return `
          <rect x="${(centerX - (text.length * 4 + 8)).toFixed(1)}" y="${(y + height / 2 - 11).toFixed(1)}" width="${(
            text.length * 8 +
            16
          ).toFixed(1)}" height="22" rx="4" fill="#10B981" fill-opacity="0.88" />
          <text x="${centerX.toFixed(1)}" y="${centerY.toFixed(1)}" text-anchor="middle" font-family="DejaVu Sans, Liberation Sans, Noto Sans, sans-serif" font-size="12" font-weight="700" fill="#052E16">${escapeXml(text)}</text>
        `;
      })
      .filter(Boolean)
      .join('\n      ');
  }

  return `
    <clipPath id="${clipId}">
      <rect x="${xStart}" y="${y}" width="${width}" height="${height}" rx="7" ry="7" />
    </clipPath>
    <g clip-path="url(#${clipId})">
      <rect x="${xStart}" y="${y}" width="${width}" height="${height}" fill="#1E293B" />
      ${rects}
      ${hourlyDividers.join('\n      ')}
      ${halfHourSeparators}
      ${labels}
    </g>
    <rect x="${xStart}" y="${y}" width="${width}" height="${height}" rx="7" ry="7" fill="none" stroke="${
      isCombined ? '#334155' : '#1E293B'
    }" stroke-width="1.5" />
  `;
}

export function buildScheduleSvg(day: DayComparison, mode: 'full' | 'now' = 'full'): string {
  const rowCount = day.people.length;
  const rowHeight = 42;
  const rowGap = 20;
  const firstRowY = 172;
  const dividerY = firstRowY + rowCount * rowHeight + (rowCount - 1) * rowGap + 18;
  const commonY = dividerY + 18;
  const commonHeight = 54;
  const gridBottomY = commonY + commonHeight + 12;
  const bottomHeaderY = gridBottomY + 28;
  const bottomChipsY = bottomHeaderY + 14;
  const legendY = bottomChipsY + 96;

  const W = 1200;
  const H = legendY + 40;
  const font = 'DejaVu Sans, Liberation Sans, Noto Sans, sans-serif';
  const monoFont = 'DejaVu Sans Mono, JetBrains Mono, Liberation Mono, monospace';

  const trackX = 330;
  const trackW = 822;
  const dayTitle = day.dayKey === 'today' ? 'Сьогодні' : 'Завтра';

  const summaryList = day.people.map((p) => `${p.person.name} (${p.person.group})`).join(' · ');
  const headerSubtitle =
    mode === 'now' && day.currentStatus
      ? `Станом на ${day.currentStatus.nowFormatted} (Київ) · ${summaryList}`
      : summaryList;

  let kpiTitle = 'ГАРАНТОВАНО РАЗОМ';
  let kpiValue = day.hasAllSchedules ? formatDurationUk(day.totalGuaranteedMinutes) : 'Очікується';
  let kpiColor = day.hasAllSchedules && day.totalGuaranteedMinutes > 0 ? '#22C55E' : '#F59E0B';

  if (mode === 'now' && day.currentStatus) {
    kpiTitle = 'СТАН ЗАРАЗ';
    if (day.currentStatus.allHavePowerNow) {
      kpiValue = 'Є НА ОБОХ';
      kpiColor = '#22C55E';
    } else if (day.currentStatus.allHavePowerOrPossibleNow) {
      kpiValue = 'МОЖЛИВЕ ВІДКЛ.';
      kpiColor = '#F59E0B';
    } else {
      kpiValue = 'НЕ НА ОБОХ';
      kpiColor = '#FB7185';
    }
  }

  // Vertical hour gridlines and labels for EVERY hour (00..24)
  const hourLines: string[] = [];
  for (let h = 0; h <= 24; h++) {
    const x = trackX + (h / 24) * trackW;
    const anchor = h === 0 ? 'start' : h === 24 ? 'end' : 'middle';
    const isMajor = h % 3 === 0;
    const isEven = h % 2 === 0;
    hourLines.push(
      `<text x="${x.toFixed(1)}" y="156" text-anchor="${anchor}" font-family="${monoFont}" font-size="${
        isEven ? '12' : '11'
      }" font-weight="${isMajor ? '700' : '400'}" fill="${isMajor ? '#CBD5E1' : isEven ? '#94A3B8' : '#64748B'}">${String(
        h,
      ).padStart(2, '0')}</text>`,
    );
    hourLines.push(
      `<line x1="${x.toFixed(1)}" y1="164" x2="${x.toFixed(1)}" y2="${gridBottomY}" stroke="${
        isMajor ? '#475569' : '#334155'
      }" stroke-width="${isMajor ? '1.2' : '1'}" ${
        h === 0 || h === 24 ? '' : isMajor ? 'stroke-opacity="0.75"' : 'stroke-dasharray="3 4" stroke-opacity="0.55"'
      } />`,
    );
  }

  // Address rows
  const addressRowsSvg = day.people
    .map((item, idx) => {
      const y = firstRowY + idx * (rowHeight + rowGap);
      const bar = renderTimelineBars(
        item.segments,
        trackX,
        y,
        trackW,
        rowHeight,
        `clip-person-${idx}`,
        false,
      );

      const shortRegion =
        item.person.source === 'yasno-kyiv'
          ? 'Київ'
          : item.person.source === 'poltava'
            ? 'Полтава'
            : 'Вінниця';
      const statusSub =
        item.status === 'ScheduleApplies'
          ? `${shortRegion} · ${item.person.group} · світло ${formatDurationUk(item.totalOnMinutes)}`
          : `${shortRegion} · ${item.person.group} · очікується`;

      return `
        <text x="48" y="${y + 17}" font-family="${font}" font-size="17" font-weight="700" fill="#F8FAFC">${escapeXml(
          item.person.name,
        )}</text>
        <text x="48" y="${y + 37}" font-family="${font}" font-size="12" fill="#94A3B8">${escapeXml(
          statusSub,
        )}</text>
        ${bar}
      `;
    })
    .join('\n');

  // Combined intersection row
  const commonBar = renderTimelineBars(
    day.commonTimeline,
    trackX,
    commonY,
    trackW,
    commonHeight,
    'clip-common-row',
    true,
  );

  // Current Kyiv time marker line only in /now mode
  let nowLineSvg = '';
  if (mode === 'now' && day.currentStatus) {
    const nowX = trackX + (day.currentStatus.nowMin / 1440) * trackW;
    nowLineSvg = `
      <line x1="${nowX.toFixed(1)}" y1="138" x2="${nowX.toFixed(1)}" y2="${gridBottomY - 4}" stroke="#38BDF8" stroke-width="2.5" />
      <rect x="${(nowX - 28).toFixed(1)}" y="116" width="56" height="22" rx="5" fill="#0284C7" />
      <text x="${nowX.toFixed(1)}" y="131" text-anchor="middle" font-family="${monoFont}" font-size="12" font-weight="700" fill="#FFFFFF">${escapeXml(
        day.currentStatus.nowFormatted,
      )}</text>
    `;
  }

  // Bottom common windows cards
  let bottomChipsSvg = '';
  if (!day.hasAllSchedules) {
    bottomChipsSvg = `
      <rect x="48" y="${bottomChipsY}" width="1104" height="58" rx="10" fill="#1E293B" stroke="#334155" stroke-width="1" />
      <text x="70" y="${bottomChipsY + 35}" font-family="${font}" font-size="16" fill="#FBBF24">Графік ще не опубліковано для: ${escapeXml(
        day.waitingNames.join(', '),
      )}</text>
    `;
  } else if (day.guaranteedOn.length === 0) {
    bottomChipsSvg = `
      <rect x="48" y="${bottomChipsY}" width="1104" height="58" rx="10" fill="#1E293B" stroke="#334155" stroke-width="1" />
      <text x="70" y="${bottomChipsY + 35}" font-family="${font}" font-size="16" fill="#F87171">Сьогодні немає інтервалів, коли світло є одночасно на Практична, 1 та Речинського, 25.</text>
    `;
  } else {
    const maxChips = Math.min(day.guaranteedOn.length, 6);
    const gap = 12;
    const totalW = 1104;
    const chipW = Math.min(240, Math.floor((totalW - gap * (maxChips - 1)) / maxChips));

    bottomChipsSvg = day.guaranteedOn
      .slice(0, maxChips)
      .map((r, idx) => {
        const cx = 48 + idx * (chipW + gap);
        const cy = bottomChipsY;
        const timeStr = `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`;
        const durStr = formatDurationUk(r.endMin - r.startMin);
        return `
          <rect x="${cx}" y="${cy}" width="${chipW}" height="62" rx="10" fill="#064E3B" stroke="#10B981" stroke-width="1.5" />
          <text x="${cx + 16}" y="${cy + 27}" font-family="${monoFont}" font-size="17" font-weight="700" fill="#ECFDF5">${escapeXml(
            timeStr,
          )}</text>
          <text x="${cx + 16}" y="${cy + 48}" font-family="${font}" font-size="13" fill="#6EE7B7">${escapeXml(
            durStr,
          )}</text>
        `;
      })
      .join('\n');
  }

  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  <rect width="${W}" height="${H}" fill="#0F172A" />

  <!-- Top header -->
  <text x="48" y="56" font-family="${font}" font-size="28" font-weight="700" fill="#F8FAFC">Спільне світло · ${escapeXml(
    dayTitle,
  )}, ${escapeXml(day.dateLabel)}</text>
  <text x="48" y="86" font-family="${font}" font-size="14" fill="#94A3B8">${escapeXml(
    headerSubtitle,
  )}</text>

  <!-- Right KPI summary -->
  <text x="1152" y="42" text-anchor="end" font-family="${font}" font-size="12" font-weight="700" fill="#94A3B8">${escapeXml(
    kpiTitle,
  )}</text>
  <text x="1152" y="80" text-anchor="end" font-family="${font}" font-size="30" font-weight="700" fill="${kpiColor}">${escapeXml(
    kpiValue,
  )}</text>

  <line x1="48" y1="108" x2="1152" y2="108" stroke="#1E293B" stroke-width="1.5" />

  <!-- Hour grid (every 1h) -->
  ${hourLines.join('\n  ')}

  <!-- Address rows -->
  ${addressRowsSvg}

  <!-- Divider before combined row -->
  <line x1="48" y1="${dividerY}" x2="1152" y2="${dividerY}" stroke="#334155" stroke-width="1" />

  <!-- Combined row -->
  <text x="48" y="${commonY + 23}" font-family="${font}" font-size="17" font-weight="700" fill="#34D399">СПІЛЬНЕ СВІТЛО</text>
  <text x="48" y="${commonY + 43}" font-family="${font}" font-size="12" fill="#94A3B8">Практична, 1 + Речинського, 25</text>
  ${commonBar}

  ${nowLineSvg}

  <!-- Bottom section header -->
  <text x="48" y="${bottomHeaderY}" font-family="${font}" font-size="13" font-weight="700" fill="#94A3B8">СПІЛЬНЕ СВІТЛО (ПРАКТИЧНА, 1 + РЕЧИНСЬКОГО, 25):</text>

  <!-- Bottom window cards -->
  ${bottomChipsSvg}

  <!-- Legend footer -->
  <rect x="48" y="${legendY}" width="14" height="14" rx="3" fill="#22C55E" />
  <text x="70" y="${legendY + 12}" font-family="${font}" font-size="13" fill="#CBD5E1">Світло є</text>

  <rect x="175" y="${legendY}" width="14" height="14" rx="3" fill="#F59E0B" />
  <text x="197" y="${legendY + 12}" font-family="${font}" font-size="13" fill="#CBD5E1">Можливе відключення</text>

  <rect x="385" y="${legendY}" width="14" height="14" rx="3" fill="#E11D48" />
  <text x="407" y="${legendY + 12}" font-family="${font}" font-size="13" fill="#CBD5E1">Відключення</text>

  <rect x="530" y="${legendY}" width="14" height="14" rx="3" fill="#1E293B" stroke="#475569" stroke-width="1" />
  <text x="552" y="${legendY + 12}" font-family="${font}" font-size="13" fill="#CBD5E1">Немає спільного світла</text>

  <text x="1152" y="${legendY + 12}" text-anchor="end" font-family="${font}" font-size="13" fill="#64748B">SvitloSync · Europe/Kyiv</text>
</svg>`;
}

export function renderSchedulePng(day: DayComparison, mode: 'full' | 'now' = 'full'): Buffer {
  const svg = buildScheduleSvg(day, mode);
  const resvg = new Resvg(svg, {
    fitTo: { mode: 'width', value: 1200 },
    font: {
      loadSystemFonts: true,
      defaultFontFamily: 'DejaVu Sans',
    },
  });
  const pngData = resvg.render();
  return pngData.asPng();
}
