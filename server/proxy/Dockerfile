FROM node:20-alpine

WORKDIR /app

COPY server.mjs ./server.mjs

RUN addgroup -S privy && adduser -S privy -G privy
USER privy

EXPOSE 8080

CMD ["node", "server.mjs"]
