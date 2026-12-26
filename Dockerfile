# 1. Build the Flutter web app.
# The pipeline compiles it on its runner instead, with the same command, and gives its app/build as
# the build context "web" (deliver.yml): that folder then stands for this stage, whose 2 GB image
# its image build never fetches. Hence --output /web: where that folder has the compiled app.
ARG FLUTTER_IMAGE=ghcr.io/cirruslabs/flutter:stable
FROM ${FLUTTER_IMAGE} AS web
WORKDIR /src
COPY app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get
COPY app ./
# --wasm: Chrome and Edge get the app compiled to WebAssembly, which starts twice as fast on a phone;
# Flutter's loader gives the others (Safari, Firefox, older browsers) the JavaScript build, built alongside.
# The commit, for the app to tell when the server has another version (lib/data/web_version.dart).
ARG REVISION=""
RUN flutter build web --release --wasm --no-web-resources-cdn --dart-define=REVISION="$REVISION" --output /web

# 2. What the web app reads receipts with, in the browser: npm packages locked in
# ocr/package-lock.json, served with the app since its page loads nothing from elsewhere.
FROM node:22-alpine AS ocr
WORKDIR /src
COPY ocr ./ocr
COPY scripts/ocr-files.sh ./scripts/
RUN scripts/ocr-files.sh /ocr

# 3. Server: Node only, no npm dependency.
FROM node:22-alpine
# Fixes published for Alpine packages since the base image was built.
RUN apk upgrade --no-cache

# The commit the image is built from, shown by /api/auth/status (the pipeline checks it after a deploy).
ARG REVISION=""
ENV NODE_ENV=production \
    PORT=3000 \
    DATA_DIR=/data \
    REVISION=${REVISION}

WORKDIR /srv
# The server last: a change to it alone rebuilds no layer above, so its build fetches neither
# stage (Flutter's image is 2 GB).
COPY --from=ocr /ocr ./app/build/web/ocr
COPY --from=web /web ./app/build/web
COPY package.json ./
COPY server ./server
COPY scripts ./scripts

RUN mkdir -p /data && chown node:node /data
USER node
VOLUME ["/data"]
EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1:3000/api/auth/status >/dev/null || exit 1

CMD ["node", "--disable-warning=ExperimentalWarning", "server/index.js"]
