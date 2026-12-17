(() => {
  'use strict';
  const setup = globalThis.maisGasPushConfig;
  const sdk = 'https://www.gstatic.com/firebasejs/13.0.0/';
  let messaging;
  let subscription;
  let active = false;
  let generation = 0;
  const workerScope = '/firebase-cloud-messaging-push-scope';
  const workerPath = '/firebase-messaging-sw.js';

  async function waitForWorker(registration) {
    if (registration.active?.state === 'activated') return;
    const worker = registration.installing || registration.waiting || registration.active;
    if (!worker) throw new Error('no-worker');
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => finish(reject, new Error('worker-timeout')), 10000);
      function finish(callback, value) {
        clearTimeout(timer);
        worker.removeEventListener('statechange', onState);
        callback(value);
      }
      function onState() {
        if (worker.state === 'activated') finish(resolve);
        else if (worker.state === 'redundant') finish(reject, new Error('worker-failed'));
      }
      worker.addEventListener('statechange', onState);
      onState();
    });
  }
  const supported = Boolean(setup && isSecureContext && 'Notification' in window &&
    'PushManager' in window && 'serviceWorker' in navigator);

  async function init() {
    if (messaging) return messaging;
    const [app, push] = await Promise.all([
      import(sdk + 'firebase-app.js'), import(sdk + 'firebase-messaging.js'),
    ]);
    if (!await push.isSupported()) throw new Error('unsupported');
    const client = push.getMessaging(app.initializeApp(setup.firebase, 'maisgas-push'));
    messaging = {client, push};
    return messaging;
  }

  async function token(requestPermission) {
    if (!supported) return 'unsupported';
    const run = ++generation;
    // Ask during the user's click, before any network request.
    const permission = requestPermission ? await Notification.requestPermission() : Notification.permission;
    if (permission !== 'granted') return permission;
    const {client, push} = await init();
    if (run !== generation) return 'cancelled';
    // A separate scope avoids replacing Flutter's offline service worker.
    const worker = await navigator.serviceWorker.register(workerPath, {
      scope: workerScope, updateViaCache: 'none',
    });
    await waitForWorker(worker);
    if (run !== generation) return 'cancelled';
    const value = await push.getToken(client, {vapidKey: setup.vapidKey, serviceWorkerRegistration: worker});
    if (!value) throw new Error('token');
    if (run !== generation) return 'cancelled';
    if (!subscription) {
      subscription = push.onMessage(client, (message) => {
        if (!active || !document.hasFocus() || !message.notification?.title) return;
        void worker.showNotification(message.notification.title, {
          body: message.notification.body, icon: '/icons/Icon-192.png',
          tag: message.messageId,
        }).catch(() => {});
      });
    }
    return value;
  }

  async function stop() {
    active = false;
    ++generation;
    if (messaging) {
      await messaging.push.deleteToken(messaging.client);
    } else if (supported) {
      const worker = await navigator.serviceWorker.getRegistration(workerScope);
      if (worker && new URL(worker.scope).pathname === workerScope) {
        const {client, push} = await init();
        await push.deleteToken(client);
      }
    }
    return true;
  }
  globalThis.maisGasPush = {
    supported, permission: () => supported ? Notification.permission : 'unsupported',
    token, stop, setActive: (value) => { active = value === true; },
  };
})();
