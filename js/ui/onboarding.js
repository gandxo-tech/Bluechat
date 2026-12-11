import { icon } from './icons.js?v=11';

// Trois slides, au premier lancement, avant toute identité.
// Chaque illustration est une scène dessinée dans le code, aux couleurs du projet.
const SLIDES = [
  {
    title: 'De téléphone en téléphone',
    text: 'Ton message traverse la rue, saute d’une main à l’autre, et arrive. Aucun câble, aucun serveur, aucune connexion.',
    art: `<svg viewBox="0 0 320 200" role="presentation" aria-hidden="true">
      <g>
        <path class="draw" pathLength="1" d="M6 170h308" />
        <path class="draw" pathLength="1" d="M24 170V54h76v116" />
        <path class="draw" pathLength="1" d="M220 170V72h80v98" />
      </g>
      <g class="rise" style="--d:420ms">
        <path class="win" d="M40 78h16v16H40zM68 78h16v16H68zM40 108h16v16H40zM68 108h16v16H68z" />
        <path class="win" d="M236 94h16v16h-16zM264 94h16v16h-16zM236 124h16v16h-16zM264 124h16v16h-16z" />
      </g>
      <g class="rise" style="--d:300ms" transform="translate(104 98) rotate(-7)">
        <rect class="draw" pathLength="1" x="0" y="0" width="44" height="70" rx="10" />
        <path class="soft" d="M15 9h14" />
      </g>
      <g class="rise" style="--d:380ms" transform="translate(178 98) rotate(7)">
        <rect class="draw" pathLength="1" x="0" y="0" width="44" height="70" rx="10" />
        <path class="soft" d="M15 9h14" />
      </g>
      <g class="rise" style="--d:700ms">
        <path class="trail" d="M138 94c14-26 30-26 44 0" />
      </g>
      <g transform="translate(140 84)">
        <g class="msg">
          <rect class="paper" x="-11" y="-8" width="22" height="16" rx="3" />
          <path class="paper-line" d="M-7 -4 0 1l7-5" />
        </g>
      </g>
    </svg>`,
  },
  {
    title: 'Sans réseau, sans compte',
    text: 'Pas de barre de réseau, pas d’email, pas d’inscription. Ton téléphone capte le message quand un autre passe à portée.',
    art: `<svg viewBox="0 0 320 200" role="presentation" aria-hidden="true">
      <path class="draw" pathLength="1" d="M6 172h308" />
      <g class="rise" style="--d:420ms">
        <path class="draw" pathLength="1" d="M268 172V70M268 70 246 104M268 70 290 104M268 104l-14 28M268 104l14 28" />
        <path class="soft" d="M246 78l44 34M290 78l-44 34" />
      </g>
      <g class="rise" style="--d:260ms" transform="translate(96 74)">
        <rect class="draw" pathLength="1" x="0" y="0" width="50" height="82" rx="11" />
        <path class="soft" d="M18 11h14" />
        <path class="soft" d="M17 64h16" />
      </g>
      <g class="rise" style="--d:560ms" transform="translate(-4 -16)">
        <path class="paper-fill" d="M40 34h74a8 8 0 0 1 8 8v28a8 8 0 0 1-8 8H72l-12 10V78H40a8 8 0 0 1-8-8V42a8 8 0 0 1 8-8z" />
        <path class="soft" d="M46 50h54M46 62h32" />
      </g>
      <g class="rise" style="--d:720ms">
        <path class="trail" d="M118 84c16 8 22 20 24 34" />
      </g>
    </svg>`,
  },
  {
    title: 'Un pseudo, c’est tout',
    text: 'Tu écris un nom, et l’identité naît dans ce téléphone. Tes clés restent ici. Ton pseudo n’est qu’une étiquette.',
    art: `<svg viewBox="0 0 320 200" role="presentation" aria-hidden="true">
      <g class="rise" style="--d:200ms" transform="translate(112 30)">
        <rect class="draw" pathLength="1" x="0" y="0" width="96" height="140" rx="16" />
        <path class="soft" d="M40 10h16" />
      </g>
      <g class="rise" style="--d:380ms">
        <rect class="box" x="126" y="54" width="68" height="26" rx="8" />
        <path class="drawn" d="M136 67h32" />
        <path class="caret" d="M176 60v14" />
      </g>
      <g class="rise" style="--d:620ms">
        <circle class="box" cx="160" cy="124" r="24" />
        <circle class="soft" cx="160" cy="116" r="6" />
        <path class="soft" d="M150 134c2-6 6-9 10-9s8 3 10 9" />
      </g>
      <g class="rise" style="--d:820ms">
        <path class="drawn" d="M160 96v4" />
      </g>
      <g class="rise" style="--d:900ms">
        <circle class="box" cx="188" cy="86" r="9" />
        <path class="draw" pathLength="1" d="M184 86l3 3 5-6" />
      </g>
    </svg>`,
  },
];

const LOGO = `<svg viewBox="0 0 48 48" role="presentation">
  <path d="M24 5v38" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".55" />
  <path d="M24 10l10 8-10 8-10-8z" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
  <path d="M24 26l10 8-10 8-10-8z" fill="currentColor" fill-opacity=".18" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
</svg>`;

export function renderOnboarding(host, done) {
  let index = 0;
  let busy = false;

  const draw = () => {
    const slide = SLIDES[index];
    const last = index === SLIDES.length - 1;

    host.innerHTML = `
      <main class="onboarding slides">
        <div class="brand-row">
          <div class="logo small" aria-hidden="true">${LOGO}</div>
          <button class="ghost link" data-slide="skip">Passer</button>
        </div>
        <section class="slide" aria-live="polite">
          <div class="art scene scene-${index + 1}">${slide.art}</div>
          <p class="step">${String(index + 1).padStart(2, '0')} / ${String(SLIDES.length).padStart(2, '0')}</p>
          <h1>${slide.title}</h1>
          <p class="lede">${slide.text}</p>
        </section>
        <div class="dots" aria-hidden="true">
          ${SLIDES.map((_, dot) => `<span class="dot ${dot === index ? 'on' : ''}"></span>`).join('')}
        </div>
        <div class="slide-actions">
          ${index > 0 ? `<button class="ghost" data-slide="prev">${icon('back')} Retour</button>` : '<span></span>'}
          <button class="next" data-slide="next">${last ? 'Créer mon pseudo' : `Suivant ${icon('next')}`}</button>
        </div>
      </main>
    `;

    // L'animation d'entrée part après la pose du DOM.
    const section = host.querySelector('.slide');
    if (section) requestAnimationFrame(() => section.classList.add('in'));

    host.querySelectorAll('[data-slide]').forEach((element) => {
      element.addEventListener('click', () => {
        const action = element.dataset.slide;
        if (action === 'skip' || (action === 'next' && index === SLIDES.length - 1)) {
          done();
          return;
        }
        if (busy) return;
        if (action === 'next') go(index + 1);
        if (action === 'prev') go(index - 1);
      });
    });
  };

  // Sortie douce, puis nouvelle scène : la transition reste courte.
  const go = (next) => {
    const section = host.querySelector('.slide');
    const target = Math.max(0, Math.min(next, SLIDES.length - 1));
    if (!section || target === index) return;
    busy = true;
    section.classList.add('leaving');
    window.setTimeout(() => {
      index = target;
      busy = false;
      draw();
    }, 170);
  };

  draw();
}
