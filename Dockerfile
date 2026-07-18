# MavensFly web — Coolify/Docker deployment.
# Stage 1 builds the Flutter web release exactly like CI does;
# stage 2 serves it with nginx (SPA fallback + sane caching).
FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /app
COPY . .
RUN flutter pub get \
 && flutter build web --release --no-web-resources-cdn

FROM nginx:alpine
COPY --from=build /app/build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
