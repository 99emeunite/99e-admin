// The browser's camera, for the receipts: a phone's back camera, or a computer's webcam. The
// member takes one photo per receipt, or per page of one invoice ([pages]), as many as they want,
// then ends. Drawn over the app, which waits for window.takeReceiptPhotos(pages) to resolve:
// { photos }, each a JPEG, none if the member gives up, or { photos: [], error } when the camera does not open.
(() => {
  const style = `
    .receipt-camera { position: fixed; inset: 0; z-index: 10000; display: flex; flex-direction: column;
      background: #000; color: #fff; font: 16px system-ui, sans-serif; }
    .receipt-camera video { flex: 1; min-height: 0; width: 100%; object-fit: contain; }
    .receipt-camera .hint { position: absolute; top: 0; left: 0; right: 0; margin: 0; text-align: center;
      padding: max(12px, env(safe-area-inset-top)) 16px 12px; background: rgba(0, 0, 0, 0.45); }
    .receipt-camera .flash { position: absolute; inset: 0; background: #fff; opacity: 0; pointer-events: none;
      transition: opacity 0.25s; }
    .receipt-camera .flash.on { opacity: 0.7; transition: none; }
    .receipt-camera .bar { display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; gap: 12px;
      padding: 16px 16px max(16px, env(safe-area-inset-bottom)); }
    .receipt-camera button { font: inherit; color: #fff; background: none; border: 0; cursor: pointer;
      min-height: 48px; padding: 0 12px; border-radius: 24px; }
    .receipt-camera button:focus-visible { outline: 3px solid #8fd19e; outline-offset: 2px; }
    .receipt-camera .cancel { justify-self: start; }
    .receipt-camera .done { background: #2e6b3f; font-weight: 600; padding: 0 20px; }
    .receipt-camera .done:disabled { background: #3a3a3a; color: #999; cursor: default; }
    .receipt-camera .shutter { width: 76px; height: 76px; padding: 0; border-radius: 50%; border: 4px solid #fff;
      background: #fff; box-shadow: inset 0 0 0 4px #000; }
    .receipt-camera .shutter:active { background: #ddd; }
    .receipt-camera .end { justify-self: end; display: flex; align-items: center; gap: 12px; }
    .receipt-camera .shots { position: relative; }
    .receipt-camera .shots[hidden] { display: none; }
    .receipt-camera .shots img { display: block; width: 44px; height: 44px; object-fit: cover; border-radius: 6px;
      border: 2px solid #fff; }
    .receipt-camera .shots span { position: absolute; top: -8px; right: -8px; min-width: 22px; height: 22px;
      padding: 0 4px; box-sizing: border-box; border-radius: 11px; background: #2e6b3f; font-size: 13px;
      font-weight: 600; line-height: 22px; text-align: center; }
  `;
  const make = (tag, props = {}) => Object.assign(document.createElement(tag), props);

  // Why getUserMedia failed, as the app tells it.
  const trouble = (error) =>
    error?.name === 'NotAllowedError' || error?.name === 'SecurityError'
      ? 'denied'
      : error?.name === 'NotFoundError' || error?.name === 'OverconstrainedError'
        ? 'missing'
        : 'failed';

  window.takeReceiptPhotos = async (pages) => {
    // Over plain HTTP, or in an old browser, there is no camera to ask for.
    if (!navigator.mediaDevices?.getUserMedia) return { photos: [], error: 'failed' };
    let stream;
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        audio: false,
        video: { facingMode: { ideal: 'environment' }, width: { ideal: 1920 }, height: { ideal: 1080 } },
      });
    } catch (error) {
      return { photos: [], error: trouble(error) };
    }

    if (!document.getElementById('receipt-camera-style')) {
      document.head.append(make('style', { id: 'receipt-camera-style', textContent: style }));
    }
    const overlay = make('div', { className: 'receipt-camera' });
    overlay.setAttribute('role', 'dialog');
    overlay.setAttribute('aria-modal', 'true');
    overlay.setAttribute('aria-label', pages ? 'Photo des pages de la facture' : 'Photo des tickets');
    const video = make('video', { autoplay: true, muted: true, playsInline: true, srcObject: stream });
    const hint = make('p', {
      className: 'hint',
      textContent: pages
        ? 'Une photo par page de la facture : cadrez la page entière, à plat et bien éclairée.'
        : 'Cadrez le ticket entier, à plat et bien éclairé.',
    });
    const flash = make('div', { className: 'flash' });
    const cancel = make('button', { type: 'button', className: 'cancel', textContent: 'Annuler' });
    const shutter = make('button', { type: 'button', className: 'shutter' });
    shutter.setAttribute('aria-label', 'Prendre la photo');
    const thumb = make('img', { alt: '' });
    const count = make('span');
    const shots = make('div', { className: 'shots', hidden: true });
    shots.append(thumb, count);
    const done = make('button', { type: 'button', className: 'done', textContent: 'Terminer', disabled: true });
    const end = make('div', { className: 'end' });
    end.append(shots, done);
    const bar = make('div', { className: 'bar' });
    bar.append(cancel, shutter, end);
    overlay.append(video, hint, flash, bar);
    document.body.append(overlay);
    video.play().catch(() => {});
    shutter.focus();

    const photos = [];
    let thumbUrl = null;
    return new Promise((resolve) => {
      const close = (taken) => {
        stream.getTracks().forEach((track) => track.stop());
        overlay.remove();
        if (thumbUrl) URL.revokeObjectURL(thumbUrl);
        resolve({ photos: taken });
      };
      let shooting = false;
      shutter.addEventListener('click', async () => {
        // Before its first frame, the camera has nothing to give.
        if (shooting || !video.videoWidth) return;
        shooting = true;
        const canvas = make('canvas', { width: video.videoWidth, height: video.videoHeight });
        canvas.getContext('2d').drawImage(video, 0, 0);
        flash.classList.add('on');
        requestAnimationFrame(() => requestAnimationFrame(() => flash.classList.remove('on')));
        const blob = await new Promise((done) => canvas.toBlob(done, 'image/jpeg', 0.92));
        photos.push(new Uint8Array(await blob.arrayBuffer()));
        if (thumbUrl) URL.revokeObjectURL(thumbUrl);
        thumbUrl = URL.createObjectURL(blob);
        thumb.src = thumbUrl;
        count.textContent = photos.length;
        shots.hidden = false;
        shots.setAttribute('aria-label', photos.length === 1 ? '1 photo prise' : `${photos.length} photos prises`);
        done.disabled = false;
        shooting = false;
      });
      cancel.addEventListener('click', () => close([]));
      done.addEventListener('click', () => close(photos));
      overlay.addEventListener('keydown', (event) => {
        // The app below would take them too.
        event.stopPropagation();
        if (event.key === 'Escape') close([]);
      });
      // A camera unplugged, or taken back by the system, ends what it gave.
      stream.getVideoTracks()[0]?.addEventListener('ended', () => close(photos));
    });
  };
})();
