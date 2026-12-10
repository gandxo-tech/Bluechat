import { icon } from './icons.js?v=4';

// Trois slides, au premier lancement, avant toute identité.
const SLIDES = [
  {
    title: 'Discute sans internet',
    text: "Bluechat n'a besoin ni de réseau ni de serveur. Les messages voyagent directement d'un téléphone à l'autre, en Bluetooth.",
    art: `<svg viewBox="0 0 240 140" role="presentation" aria-hidden="true">
      <rect x="26" y="30" width="52" height="80" rx="10" fill="none" stroke="currentColor" stroke-width="2.4"/>
      <rect x="162" y="30" width="52" height="80" rx="10" fill="none" stroke="currentColor" stroke-width="2.4"/>
      <path d="M92 62c16-14 40-14 56 0" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".9"/>
      <path d="M97 76c13-10 33-10 46 0" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".6"/>
      <path d="M103 89c9-6 22-6 31 0" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".35"/>
    </svg>`,
  },
  {
    title: 'Chaque téléphone relaie',
    text: "Si ton correspondant est trop loin, un autre téléphone à portée transmet le message à ta place. Le contenu reste chiffré : le relais ne peut pas le lire.",
    art: `<svg viewBox="0 0 240 140" role="presentation" aria-hidden="true">
      <circle cx="44" cy="74" r="16" fill="none" stroke="currentColor" stroke-width="2.4"/>
      <circle cx="120" cy="52" r="12" fill="none" stroke="currentColor" stroke-width="2.4" opacity=".7"/>
      <circle cx="120" cy="100" r="12" fill="none" stroke="currentColor" stroke-width="2.4" opacity=".45"/>
      <circle cx="196" cy="74" r="16" fill="none" stroke="currentColor" stroke-width="2.4"/>
      <path d="M60 74h36M132 52l52 14M132 100l52-14" stroke="currentColor" stroke-width="2" stroke-dasharray="5 6" opacity=".7"/>
    </svg>`,
  },
  {
    title: 'Un pseudo suffit',
    text: "Pas d'email, pas de mot de passe, pas de compte à créer ailleurs. Tes clés naissent dans ce téléphone et n'en sortent jamais. Ton pseudo n'est qu'une étiquette.",
    art: `<svg viewBox="0 0 240 140" role="presentation" aria-hidden="true">
      <rect x="70" y="26" width="100" height="88" rx="14" fill="none" stroke="currentColor" stroke-width="2.4"/>
      <circle cx="120" cy="60" r="14" fill="none" stroke="currentColor" stroke-width="2.4"/>
      <path d="M94 96c4-11 13-16 26-16s22 5 26 16" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/>
      <path d="M180 40h14v14M46 100h14v14" stroke="currentColor" stroke-width="2" opacity=".4"/>
    </svg>`,
  },
];

export function renderOnboarding(host, done) {
  let index = 0;

  const draw = () => {
    const slide = SLIDES[index];
    host.innerHTML = `
      <main class="onboarding slides">
        <div class="brand-row">
          <div class="logo small" aria-hidden="true">
            <svg viewBox="0 0 48 48" role="presentation">
              <path d="M24 5v38" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".55" />
              <path d="M24 10l10 8-10 8-10-8z" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
              <path d="M24 26l10 8-10 8-10-8z" fill="currentColor" fill-opacity=".18" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
            </svg>
          </div>
          <button class="ghost link" data-slide="skip">Passer</button>
        </div>
        <section class="slide">
          <div class="art">${slide.art}</div>
          <h1>${slide.title}</h1>
          <p class="lede">${slide.text}</p>
        </section>
        <div class="dots" role="tablist" aria-label="Étapes">
          ${SLIDES.map((_, dot) => `<span class="dot ${dot === index ? 'on' : ''}"></span>`).join('')}
        </div>
        <div class="slide-actions">
          ${index > 0 ? `<button class="ghost" data-slide="prev">${icon('back')} Retour</button>` : '<span></span>'}
          <button data-slide="next">${index === SLIDES.length - 1 ? 'Commencer' : 'Suivant'}</button>
        </div>
      </main>
    `;

    host.querySelectorAll('[data-slide]').forEach((element) => {
      element.addEventListener('click', () => {
        const action = element.dataset.slide;
        if (action === 'skip' || (action === 'next' && index === SLIDES.length - 1)) {
          done();
          return;
        }
        if (action === 'next') index = Math.min(index + 1, SLIDES.length - 1);
        if (action === 'prev') index = Math.max(index - 1, 0);
        draw();
      });
    });
  };

  draw();
}
