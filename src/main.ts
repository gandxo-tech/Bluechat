import './style.css';
import { boot } from './ui/app';

void boot().catch((error: unknown) => {
  const root = document.querySelector<HTMLDivElement>('#app');
  if (root) {
    root.innerHTML = `<main class="onboarding"><h1>Bluechat</h1><p class="lede">Ce navigateur n'a pas pu démarrer la messagerie.</p><p class="fine">${String(error)}</p></main>`;
  }
});

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    void navigator.serviceWorker.register('/sw.js').catch(() => {
      // Sans service worker l'app tourne quand même, seule l'installation est perdue.
    });
  });
}
