import { writeFileSync } from 'node:fs';

const preview = process.env.VERCEL_ENV === 'preview' || process.env.MAISGAS_ISOLATED_PREVIEW === '1';
const raw = process.env[preview ? 'MAISGAS_STAGING_FIREBASE_WEB_CONFIG' : 'MAISGAS_FIREBASE_WEB_CONFIG'];
let config = null;
if (raw) {
  const { apiKey, projectId, messagingSenderId, appId, vapidKey } = JSON.parse(raw);
  if (!/^AIza[\w-]{35}$/.test(apiKey ?? '') ||
      !/^[a-z][a-z0-9-]{4,29}$/.test(projectId ?? '') ||
      !/^\d{6,20}$/.test(messagingSenderId ?? '') ||
      !new RegExp('^1:' + messagingSenderId + ':web:[a-f0-9]+$').test(appId ?? '') ||
      !/^B[\w-]{86}$/.test(vapidKey ?? '') ||
      (preview ? projectId === 'maisgas-440d8' : projectId !== 'maisgas-440d8')) {
    throw new Error('Configure as credenciais públicas de Firebase Web Push do ambiente correcto.');
  }
  config = {firebase:{apiKey,projectId,messagingSenderId,appId},vapidKey};
}
writeFileSync('build/web/gas-web-push-config.js', 'globalThis.maisGasPushConfig = ' + JSON.stringify(config) + ';\n');
