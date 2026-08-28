## Multi-stage Dockerfile for production image
## - Build stage includes native build deps for better-sqlite3
## - Final stage runs as non-root `node` user on slim runtime

FROM node:22-alpine AS build

WORKDIR /app

# Install build dependencies required by better-sqlite3 and native addons
RUN apk add --no-cache python3 make g++ libc6-compat linux-headers

COPY package*.json ./
RUN npm ci --production=false

COPY . .
RUN npm run build


FROM node:22-alpine AS runtime

WORKDIR /app

# Create non-root node user (alpine node image already has 'node' user)
RUN addgroup -S app && adduser -S -G app -h /app app || true

# Copy built app and production deps from build stage
COPY --from=build /app/package*.json ./
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/.next ./.next
COPY --from=build /app/public ./public
COPY --from=build /app/next.config.mjs ./
COPY --from=build /app/middleware.ts ./
COPY --from=build /app/lib ./lib
COPY --from=build /app/app ./app
COPY --from=build /app/pages ./pages
COPY --from=build /app/scripts ./scripts

ENV NODE_ENV=production
EXPOSE 3000

# Healthcheck hits the built API route
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
	CMD wget -qO- http://localhost:3000/api/health || exit 1

# Run as non-root
USER node

CMD ["node", "./node_modules/.bin/next", "start"]
