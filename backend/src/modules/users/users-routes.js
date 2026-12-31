import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { lockActiveUser } from './user-lock.js';

const SAVED_TYPES = ['PURCHASE', 'CLAIM'];

export async function impactFor(db, userId) {
  const picked = await db.order.findMany({
    where: { userId, status: 'PICKED_UP', type: { in: SAVED_TYPES } },
    select: { type: true, quantity: true, totalPrice: true, originalUnitPrice: true }
  });
  let packagesSaved = 0;
  let moneySaved = 0;
  for (const o of picked) {
    packagesSaved += o.quantity;
    // Yalnız satın almada ve sipariş anındaki normal fiyat kayıtlıysa; güncel paket fiyatı kullanılmaz.
    if (o.type === 'PURCHASE' && o.originalUnitPrice != null) {
      moneySaved += Math.max(0, o.originalUnitPrice * o.quantity - o.totalPrice);
    }
  }
  // Ağırlık ve CO₂ tahmini bilerek yok: paket ağırlığı tutulmuyor, uydurma sayı göstermiyoruz.
  return { packagesSaved, moneySaved };
}

export function createUsersRouter(db, authenticate) {
  const router = express.Router();

  router.get('/', authenticate, async (req, res) => {
    const user = await db.user.findFirst({
      where: { id: req.user.id, deletedAt: null },
      select: { id: true, phone: true, phoneVerified: true, contactPhone: true, loginEmail: true, name: true, email: true, role: true }
    });
    if (!user) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Tekrar giriş yapın.' });
    if (user.role === 'BUSINESS') {
      const statuses = await db.business.groupBy({
        by: ['status'], where: { ownerId: user.id }
      });
      user.businessStatus = ['APPROVED', 'PENDING', 'REJECTED']
        .find(status => statuses.some(row => row.status === status)) ?? null;
    }
    return res.json({ ...user, impact: await impactFor(db, user.id) });
  });

  const profileSelect = { id: true, phone: true, phoneVerified: true, contactPhone: true, loginEmail: true, name: true, email: true, role: true };
  const patchInput = z.object({
    name: z.string().trim().min(1).max(80).optional(),
    email: z.email().max(254).nullable().optional(),
    contactPhone: z.string().regex(/^\+905[0-9]{9}$/).optional()
  }).strict();

  router.patch('/', authenticate, express.json({ limit: '4kb' }), async (req, res) => {
    const parsed = patchInput.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ code: 'VALIDATION_ERROR', message: 'Profil bilgisi geçersiz.' });
    }
    const user = await db.$transaction(async tx => {
      // UPDATE yapılacağı için baştan FOR UPDATE: iki eşzamanlı PATCH SHARE'den yükseltmeye
      // çalışıp kilitlenmesin (deadlock).
      if (!await lockActiveUser(tx, req.user.id, 'update')) return null;
      return tx.user.update({ where: { id: req.user.id }, data: parsed.data, select: profileSelect });
    });
    if (!user) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Tekrar giriş yapın.' });
    return res.json(user);
  });

  // KVKK: siparişler muhasebe için kalır, kişisel alanlar anonimleştirilir,
  // tüm oturumlar ve cihaz kayıtları silinir. Erişim token'ı da deletedAt yüzünden reddedilir.
  router.delete('/', authenticate, async (req, res) => {
    const id = req.user.id;
    const deleted = await db.$transaction(async tx => {
      // Aktiflik transaction içinde, kilitle kontrol edilir: aynı anda iki silme ya da
      // silmeyle yarışan yenileme/cihaz kaydı/profil güncellemesi tutarsız durum bırakmaz.
      if (!await lockActiveUser(tx, id, 'update')) return false;
      await tx.refreshSession.deleteMany({ where: { userId: id } });
      await tx.pushDevice.deleteMany({ where: { userId: id } });
      await tx.user.update({
        where: { id },
        data: { deletedAt: new Date(), phone: null, contactPhone: null, phoneVerified: false, loginEmail: null, name: null, email: null }
      });
      return true;
    });
    if (!deleted) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Tekrar giriş yapın.' });
    return res.status(204).end();
  });

  router.use(authErrorHandler);
  return router;
}
