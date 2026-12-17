/* global firebase */
'use strict';
importScripts('/gas-web-push-config.js');
if (self.maisGasPushConfig) {
  self.addEventListener('notificationclick', (event) => {
    event.stopImmediatePropagation();
    event.notification.close();
    event.waitUntil((async () => {
      const windows = await self.clients.matchAll({type: 'window', includeUncontrolled: true});
      const existing = windows.find((tab) => {
        const url = new URL(tab.url);
        return url.origin === self.location.origin && !url.pathname.startsWith('/admin');
      });
      if (existing) return existing.focus();
      return self.clients.openWindow('/');
    })());
  });
  importScripts(
    'https://www.gstatic.com/firebasejs/13.0.0/firebase-app-compat.js',
    'https://www.gstatic.com/firebasejs/13.0.0/firebase-messaging-compat.js',
  );
  firebase.initializeApp(self.maisGasPushConfig.firebase);
  // FCM displays notification payloads in the background. Do not display twice.
  firebase.messaging();
}
