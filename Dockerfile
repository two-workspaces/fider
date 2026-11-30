# Fider's own image, pinned to a release. The wrapper adds the Railway entrypoint: checked
# variables, the board and its administrator created from variables on the first boot,
# tenant sign-up off, and a helper that writes emails to the deploy logs until Mailgun or
# SMTP is set, or shows a notice page instead of a crash loop. psql does the first-boot
# seeding. Files people upload are kept in Postgres (Fider's default), so the app service
# needs no volume.

# upgrade: skip
FROM golang:1.26-alpine AS helper
WORKDIR /src
COPY railway-helper/ .
RUN CGO_ENABLED=0 go build -trimpath -ldflags='-s -w' -o /railway-helper .

FROM getfider/fider:v0.41.0
RUN apt-get update \
    && apt-get install -y --no-install-recommends postgresql-client \
    && rm -rf /var/lib/apt/lists/*
COPY --from=helper /railway-helper /usr/local/bin/railway-helper
COPY --chmod=0755 railway-entrypoint.sh /usr/local/bin/railway-entrypoint.sh
WORKDIR /app
ENTRYPOINT ["/usr/local/bin/railway-entrypoint.sh"]
CMD []
