// Draws the first pages of a PDF receipt in the browser, with pdf.js: the app shows them, and
// reads them as it reads a photo. Its files come from the server, beside this one
// (scripts/ocr-files.sh). Called by app/lib/data/receipt_device_web.dart.
(() => {
  const dir = new URL('pdfjs/', document.currentScript.src).href;
  // As many as the scanner of an Android phone takes in a row (receipt_device_io.dart).
  const MAX_PAGES = 20;
  // The longest side of a page drawn, in pixels: an A4 invoice stays readable, and Tesseract reads it.
  const SIDE = 2000;
  let pdfjs;

  async function start() {
    const lib = await import(`${dir}pdf.min.mjs`);
    lib.GlobalWorkerOptions.workerSrc = `${dir}pdf.worker.min.mjs`;
    return lib;
  }

  window.receiptPdfPages = async (bytes) => {
    pdfjs ??= start();
    let lib;
    try {
      lib = await pdfjs;
    } catch (e) {
      pdfjs = undefined;
      throw e;
    }
    const loading = lib.getDocument({
      // pdf.js hands its data over to its worker: the app keeps its own.
      data: bytes.slice(),
      standardFontDataUrl: `${dir}standard_fonts/`,
      wasmUrl: `${dir}wasm/`,
      iccUrl: `${dir}iccs/`,
      // The page's policy allows no eval.
      isEvalSupported: false,
    });
    try {
      const pdf = await loading.promise;
      const pages = [];
      for (let number = 1; number <= Math.min(pdf.numPages, MAX_PAGES); number++) {
        const page = await pdf.getPage(number);
        const size = page.getViewport({ scale: 1 });
        const viewport = page.getViewport({ scale: SIDE / Math.max(size.width, size.height) });
        const canvas = document.createElement('canvas');
        canvas.width = Math.round(viewport.width);
        canvas.height = Math.round(viewport.height);
        await page.render({ canvas, viewport }).promise;
        const jpeg = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.85));
        pages.push(new Uint8Array(await jpeg.arrayBuffer()));
      }
      return pages;
    } finally {
      await loading.destroy();
    }
  };
})();
