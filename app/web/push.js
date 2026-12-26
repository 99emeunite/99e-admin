// This browser's subscription to its push service, by which the server's notifications reach it
// with the app closed (lib/data/push_device_web.dart); sw.js shows them.
(() => {
  // Not in a page served without HTTPS, nor in Safari on an iPhone until the app is on the home screen.
  window.pushSupported = () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;

  const manager = async () => (await navigator.serviceWorker.ready).pushManager;
  const told = (subscription) => {
    if (!subscription) return null;
    const { endpoint, keys } = subscription.toJSON();
    return JSON.stringify({ endpoint, p256dh: keys.p256dh, auth: keys.auth });
  };

  // { endpoint, p256dh, auth } as JSON, null for a browser that has not subscribed.
  window.pushSubscription = async () => told(await (await manager()).getSubscription());

  // Asks the member first: null if they refuse. [key] is the server's, in base64url.
  window.pushSubscribe = async (key) => {
    if ((await Notification.requestPermission()) !== 'granted') return null;
    const push = await manager();
    // A subscription made under another key, of a server set up anew, cannot be subscribed again.
    await (await push.getSubscription())?.unsubscribe();
    const bytes = Uint8Array.from(atob(key.replaceAll('-', '+').replaceAll('_', '/')), (c) => c.charCodeAt(0));
    return told(await push.subscribe({ userVisibleOnly: true, applicationServerKey: bytes }));
  };

  window.pushUnsubscribe = async () => {
    await (await (await manager()).getSubscription())?.unsubscribe();
  };
})();
