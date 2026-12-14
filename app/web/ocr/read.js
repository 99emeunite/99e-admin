// Reads the text of a receipt's photo in the browser, with Tesseract.js: the photo goes nowhere.
// Its files come from the server, beside this one (scripts/ocr-files.sh). Called by
// app/lib/data/receipt_device_web.dart.
(() => {
  const dir = new URL('.', document.currentScript.src).href;
  // Larger, a phone's photo takes Tesseract tens of seconds and reads no better.
  const MAX_SIDE = 2000;
  let worker;

  async function start() {
    await new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = `${dir}tesseract.min.js`;
      script.onload = resolve;
      script.onerror = () => reject(new Error('ocr_unavailable'));
      document.head.append(script);
    });
    const started = await Tesseract.createWorker('fra', Tesseract.OEM.LSTM_ONLY, {
      workerPath: `${dir}worker.min.js`,
      corePath: dir.slice(0, -1),
      langPath: dir.slice(0, -1),
      workerBlobURL: false,
    });
    // One block of text, each line read across its whole width: Tesseract's own layout analysis
    // drops the column of amounts, at the right of their labels.
    await started.setParameters({ tessedit_pageseg_mode: Tesseract.PSM.SINGLE_BLOCK });
    return started;
  }

  window.readReceiptText = async (bytes) => {
    worker ??= start();
    let ready;
    try {
      ready = await worker;
    } catch (e) {
      worker = undefined;
      throw e;
    }
    const photo = await createImageBitmap(new Blob([bytes]));
    const scale = Math.min(1, MAX_SIDE / Math.max(photo.width, photo.height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(photo.width * scale);
    canvas.height = Math.round(photo.height * scale);
    canvas.getContext('2d').drawImage(photo, 0, 0, canvas.width, canvas.height);
    photo.close();
    return (await ready.recognize(canvas)).data.text;
  };
})();
