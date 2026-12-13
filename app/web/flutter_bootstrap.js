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

  _flutter.loader.load({
    serviceWorkerSettings: {
      serviceWorkerVersion: {{flutter_service_worker_version}},
    },
  }).catch(showStuck);
}
