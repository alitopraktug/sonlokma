import { URL } from 'node:url';

export function assertPaymentTestDatabase() {
  const url = new URL(process.env.DATABASE_URL);
  if (process.env.NODE_ENV !== 'test' ||
      !['postgres:', 'postgresql:'].includes(url.protocol) ||
      !['localhost', '127.0.0.1'].includes(url.hostname) ||
      url.pathname !== '/sonlokma_test' || url.search || url.hash) {
    throw new Error('Payment integration tests require a local sonlokma_test database');
  }
}
