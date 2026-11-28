# The API only (server/). Railway builds this from the repo root; the iOS app in app/ is ignored.
FROM node:24-alpine
WORKDIR /srv
COPY server/package.json server/package-lock.json ./
RUN npm ci --omit=dev
COPY server/ ./
CMD ["node", "server.ts"]
