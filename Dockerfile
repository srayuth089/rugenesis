FROM alpine:3.25 AS build
RUN apk add --no-cache build-base curl curl-dev openssl-dev ncurses-dev linux-headers zlib-dev libsigc++3-dev
WORKDIR /build
ARG JOBS=2
RUN set -eu; for pkg in libtorrent rtorrent; do \
      curl -fsSL --retry 3 "https://github.com/rakshasa/rtorrent/releases/download/v0.16.32/$pkg-0.16.32.tar.gz" -o "$pkg.tar.gz"; \
    done; \
    echo "61600ffd7c05f78c9e08bef5b977a043ca6695b430f46fb91c4de73f885d9b06  libtorrent.tar.gz" | sha256sum -c -; \
    echo "9e974d3580efa29294d8351bb8bd7c6aada84820e056affdd907114c2924bc55  rtorrent.tar.gz" | sha256sum -c -; \
    tar -xzf libtorrent.tar.gz; tar -xzf rtorrent.tar.gz
RUN cd libtorrent-0.16.32 && ./configure --disable-debug --enable-aligned && make -j"$JOBS" && make install-strip
RUN cd rtorrent-0.16.32 && ./configure --disable-debug --with-xmlrpc-tinyxml2 --with-ncurses && make -j"$JOBS" && make install-strip
RUN curl -fsSL --retry 3 https://github.com/Novik/ruTorrent/archive/refs/tags/v5.3.30.tar.gz -o web.tar.gz \
    && echo "1152ed14d4a83f8c19a38ed81e34678c2ce7ee2548251bc1ffc99775a638c8d9  web.tar.gz" | sha256sum -c - \
    && mkdir web && tar -xzf web.tar.gz -C web --strip-components=1 \
    && cd web && rm -rf .git* conf/users plugins/geoip share tests

# Retain the base image's nginx, PHP, plugin helpers and s6 supervision.
FROM crazymax/rtorrent-rutorrent@sha256:e4667da47a43ad304caca26a80e205540076dcae2cc57ff1fb39de272d09974e
RUN mv /var/www/rutorrent/plugins/geoip2 /tmp/geoip2 && rm -rf /var/www/rutorrent /usr/local/lib/libtorrent.*
COPY --from=build /usr/local/lib/libtorrent.so* /usr/local/lib/
COPY --from=build /usr/local/bin/rtorrent /usr/local/bin/
COPY --from=build /usr/local/share/rtorrent/ /usr/local/share/rtorrent/
COPY --from=build --chown=nobody:nogroup /build/web/ /var/www/rutorrent/
RUN mv /tmp/geoip2 /var/www/rutorrent/plugins/geoip2 && rtorrent -h 2>&1 | grep 'version 0.16.32'
RUN curl -fsSL --retry 3 https://publicsuffix.org/list/public_suffix_list.dat -o /tmp/psl \
    && grep -q '^// VERSION:' /tmp/psl && mv /tmp/psl /var/www/rutorrent/php/public_suffix_list.dat
LABEL org.opencontainers.image.version="5.3.30-0.16.32"
