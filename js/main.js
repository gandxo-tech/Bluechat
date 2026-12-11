import { boot } from './ui/app.js?v=11';

void boot().catch((error) => {
  const root = document.querySelector('#app');
  if (root) {
    root.innerHTML = `<main class="onboarding"><h1>Bluechat</h1><p class="lede">Ce navigateur n'a pas pu démarrer la messagerie.</p><p class="fine">${String(error)}</p></main>`;
  }
});

// L'invitation native à installer est gardée pour l'écran d'installation.
window.addEventListener('beforeinstallprompt', (event) => {
  event.preventDefault();
  window.__installPrompt = event;
});
window.addEventListener('appinstalled', () => {
  window.__installPrompt = null;
});

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    void navigator.serviceWorker.register('/sw.js').catch(() => {
      // Sans service worker l'app tourne quand même, seule l'installation est perdue.
    });
  });
}
