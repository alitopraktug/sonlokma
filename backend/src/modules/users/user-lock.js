// Kullanıcı satırına kilit: hesap silme FOR UPDATE alır; yenileme, cihaz kaydı ve profil
// güncellemesi FOR SHARE alır. Silme sürerken diğerleri bekler, silme bitince satır artık
// aktif olmadığı için (deletedAt dolu) boş döner ve işlem yapılmaz.
export async function lockActiveUser(tx, userId, mode = 'share') {
  const rows = mode === 'update'
    ? await tx.$queryRaw`SELECT id FROM "User" WHERE id = ${userId}::uuid AND "deletedAt" IS NULL FOR UPDATE`
    : await tx.$queryRaw`SELECT id FROM "User" WHERE id = ${userId}::uuid AND "deletedAt" IS NULL FOR SHARE`;
  return rows.length === 1;
}
