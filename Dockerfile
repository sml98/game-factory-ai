FROM node:24.22.3-bookworm-slim@sha256:873f586f3794f52281bd039bf02c048a0be08fde619338f9941bad1eb6b34530 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts
COPY . .
RUN npm run tools:install && npm run build && npm prune --omit=dev --ignore-scripts

FROM node:24.22.3-bookworm-slim@sha256:873f586f3794f52281bd039bf02c048a0be08fde619338f9941bad1eb6b34530
WORKDIR /app
COPY --from=build /app /app
RUN install -d -o node -g node -m 0700 /var/lib/factory
ENV FACTORY_DATA=/var/lib/factory
ENV FACTORY_HOST=0.0.0.0
ENV PORT=4173
USER node
EXPOSE 4173
CMD ["node","apps/api/server.ts"]
