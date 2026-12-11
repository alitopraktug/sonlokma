import express from 'express';
import { authErrorHandler } from '../auth/auth-http.js';

// Paket ağırlığı tutulmuyor; WRAP/Too Good To Go'nun kullandığı paket başına ortalama.
// Mobil bu değeri "yaklaşık" olarak gösterir. Gerçek ağırlık alanı gelince kaldırılır.
export const ESTIMATED_KG_PER_PACKAGE = 0.8;

const SAVED_TYPES = ['PURCHASE', 'CLAIM'];

export async function impactFor(db, userId) {
  const picked = await db.order.findMany({
    where: { userId, status: 'PICKED_UP', type: { in: SAVED_TYPES } },
    select: { quantity: true, totalPrice: true, package: { select: { originalPrice: true } } }
  });
  let packagesSaved = 0;
  let moneySaved = 0;
  for (const o of picked) {
    packagesSaved += o.quantity;
    moneySaved += Math.max(0, o.package.originalPrice * o.quantity - o.totalPrice);
  }
  const kgSaved = Math.round(packagesSaved * ESTIMATED_KG_PER_PACKAGE * 10) / 10;
  return { packagesSaved, kgSaved, moneySaved };
}

export function createUsersRouter(db, authenticate) {
  const router = express.Router();

  router.get('/', authenticate, async (req, res) => {
    const user = await db.user.findFirst({
      where: { id: req.user.id, deletedAt: null },
      select: { id: true, phone: true, name: true, email: true, role: true }
    });
    if (!user) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Tekrar giriş yapın.' });
    return res.json({ ...user, impact: await impactFor(db, user.id) });
  });

  // KVKK: siparişler muhasebe için kalır, kişisel alanlar anonimleştirilir,
  // tüm oturumlar ve cihaz kayıtları silinir. Erişim token'ı da deletedAt yüzünden reddedilir.
  router.delete('/', authenticate, async (req, res) => {
    const id = req.user.id;
    await db.$transaction([
      db.refreshSession.deleteMany({ where: { userId: id } }),
      db.pushDevice.deleteMany({ where: { userId: id } }),
      db.user.update({
        where: { id },
        data: { deletedAt: new Date(), phone: null, phoneVerified: false, name: null, email: null }
      })
    ]);
    return res.status(204).end();
  });

  router.use(authErrorHandler);
  return router;
}
