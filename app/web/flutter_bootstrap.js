{{flutter_js}}
{{flutter_build_config}}

{
  // Here, not in index.html: the page's content policy refuses inline scripts.
  // Missing from a page of the version before, met during a deploy: the app must start all the same.
  const stuck = document.getElementById('stuck');
  if (stuck) {
    stuck.querySelector('p').textContent = 'Ça bloque\u00a0?';
    stuck.querySelector('button').textContent = 'Recharger';
    stuck.querySelector('button').addEventListener('click', () => location.reload());
  }
  const showStuck = () => stuck?.removeAttribute('hidden');
  // A load that failed (a deploy in the middle of it) or an app that stopped before its first frame
  // would leave the bar moving for ever; a first opening on a slow 3G connection takes about 20 s.
  const stuckTimer = setTimeout(showStuck, 30000);
  window.addEventListener('flutter-first-frame', () => {
    clearTimeout(stuckTimer);
    document.getElementById('loading')?.remove();
  }, { once: true });

  // Flutter's own service worker only removes itself: given no settings, its loader leaves ours alone.
  _flutter.loader.load().catch(showStuck);

  // sw.js keeps the app's files, for the app to open without a connection. Absent from a page that
  // is not served over HTTPS, localhost aside.
  const workers = navigator.serviceWorker;
  const loaded = () => [location.href, ...performance.getEntriesByType('resource').map((entry) => entry.name)];

  // Opens the version the server has now (lib/data/web_version_web.dart). The worker fetches it
  // first: a mere reload on a slow connection would open the one kept again.
  window.openLatest = async () => {
    const worker = workers?.controller;
    if (worker) {
      await new Promise((resolve) => {
        const { port1, port2 } = new MessageChannel();
        port1.onmessage = resolve;
        // A connection lost, or a worker the browser stopped, must not hold the member.
        setTimeout(resolve, 60000);
        worker.postMessage({ keep: loaded() }, [port2]);
      });
    }
    location.reload();
  };
  if (workers) {
    // A first visit: the worker comes after the files, and has to be told which to keep.
    const firstVisit = !workers.controller;
    workers.register('sw.js');
    window.addEventListener('flutter-first-frame', async () => {
      if (!firstVisit) return;
      const { active } = await workers.ready;
      active.postMessage({ keep: loaded() });
    }, { once: true });
  }
}
