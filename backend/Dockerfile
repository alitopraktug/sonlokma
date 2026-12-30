FROM node:22-bookworm-slim AS base
RUN apt-get update \
    && apt-get install -y --no-install-recommends openssl ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app

FROM base AS dependencies
COPY package.json package-lock.json ./
COPY prisma/schema.prisma ./prisma/schema.prisma
RUN PRISMA_SKIP_POSTINSTALL_GENERATE=true npm ci --no-audit --no-fund \
    && ./node_modules/.bin/prisma generate

FROM base AS migrate
COPY --from=dependencies /app/node_modules ./node_modules
COPY prisma ./prisma
USER node
CMD ["./node_modules/.bin/prisma", "migrate", "deploy"]

FROM dependencies AS production-dependencies
# Messaging does not use the optional Firestore and Storage clients.
RUN npm prune --omit=dev --omit=peer --omit=optional --no-audit --no-fund \
    && rm -rf node_modules/prisma node_modules/.bin/prisma \
    && node -e "const app = require('firebase-admin/app').initializeApp({ projectId: 'demo-local' }); require('firebase-admin/messaging').getMessaging(app)"

FROM base AS runtime
# Build and migration stages retain their tooling. The runtime starts Node directly.
RUN rm -rf /usr/local/lib/node_modules /opt/yarn-v* \
    && rm -f /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
        /usr/local/bin/yarn /usr/local/bin/yarnpkg
ENV NODE_ENV=production
COPY package.json ./
COPY --from=production-dependencies /app/node_modules ./node_modules
COPY src ./src
COPY --from=contract /openapi.draft.yaml /api-contract/openapi.draft.yaml
USER node
EXPOSE 3000
CMD ["node", "src/server.js"]
