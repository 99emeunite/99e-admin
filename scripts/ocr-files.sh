#!/bin/sh
# Copies what the web app reads receipts with (Tesseract.js, its WebAssembly cores, its French data)
# and draws PDF receipts with (pdf.js) beside the built app: the page loads scripts and data from the
# server alone.
#   scripts/ocr-files.sh [app/build/web/ocr]
set -eu
cd "$(dirname "$0")/.."
dest="${1:-app/build/web/ocr}"
npm ci --prefix ocr --ignore-scripts --omit=optional --no-audit --no-fund
mkdir -p "$dest"
modules=ocr/node_modules
# The worker picks the core the browser can run; each embeds its WebAssembly. LSTM only, as the data.
cp "$modules"/tesseract.js/dist/tesseract.min.js "$modules"/tesseract.js/dist/tesseract.min.js.LICENSE.txt \
  "$modules"/tesseract.js/dist/worker.min.js "$modules"/tesseract.js/dist/worker.min.js.LICENSE.txt \
  "$modules"/tesseract.js-core/tesseract-core-lstm.wasm.js \
  "$modules"/tesseract.js-core/tesseract-core-simd-lstm.wasm.js \
  "$modules"/tesseract.js-core/tesseract-core-relaxedsimd-lstm.wasm.js \
  "$modules"/@tesseract.js-data/fra/4.0.0_best_int/fra.traineddata.gz \
  "$dest"/
# The build for browsers a few years old, as the app's own JavaScript build serves them. Fonts a PDF
# names without carrying them, decoders of the images scanned PDFs hold, colour profiles.
mkdir -p "$dest"/pdfjs
cp "$modules"/pdfjs-dist/legacy/build/pdf.min.mjs "$modules"/pdfjs-dist/legacy/build/pdf.worker.min.mjs \
  "$modules"/pdfjs-dist/LICENSE "$dest"/pdfjs/
cp -R "$modules"/pdfjs-dist/standard_fonts "$modules"/pdfjs-dist/wasm "$modules"/pdfjs-dist/iccs "$dest"/pdfjs/
