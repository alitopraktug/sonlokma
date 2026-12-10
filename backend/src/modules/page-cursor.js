import { Buffer } from 'node:buffer';
import { z } from 'zod';

const cursor = z.tuple([z.iso.datetime(), z.guid()]);
export const pageCursor = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/).transform((value, ctx) => {
  try {
    const result = cursor.safeParse(JSON.parse(Buffer.from(value, 'base64url').toString('utf8')));
    if (result.success) return { time: new Date(result.data[0]), id: result.data[1] };
  } catch (error) {
    if (!(error instanceof SyntaxError)) throw error;
  }
  ctx.addIssue({ code: 'custom', message: 'Geçersiz sayfa imleci.' });
  return z.NEVER;
}).optional();

export function cursorPage(rows, limit, dateField) {
  const items = rows.slice(0, limit);
  const last = items.at(-1);
  const nextCursor = rows.length > limit
    ? Buffer.from(JSON.stringify([last[dateField].toISOString(), last.id])).toString('base64url')
    : null;
  return { items, nextCursor };
}

export const pageLimit = z.string().regex(/^\d{1,3}$/).transform(Number)
  .pipe(z.number().int().min(1).max(100)).default(20);
