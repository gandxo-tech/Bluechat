// Une seule série d'icônes : grille 24, trait 1.7, bouts ronds.
// Tout est dessiné ici. Aucun emoji, aucune image téléchargée.
const wrap = (body, extra = '') =>
  `<svg viewBox="0 0 24 24" aria-hidden="true" ${extra} fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${body}</svg>`;

export const icons = {
  // Navigation
  back: wrap('<path d="M14.5 5.5 8 12l6.5 6.5"/>'),
  next: wrap('<path d="M9.5 5.5 16 12l-6.5 6.5"/>'),
  close: wrap('<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>'),
  check: wrap('<path d="M5.5 12.5l4.5 4.5 8.5-9.5"/>'),
  plus: wrap('<path d="M12 5.5v13M5.5 12h13"/>'),
  more: wrap('<circle cx="6" cy="12" r="1.1" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.1" fill="currentColor" stroke="none"/><circle cx="18" cy="12" r="1.1" fill="currentColor" stroke="none"/>'),

  // Conversation
  send: wrap('<path d="M4.5 12 20 5l-5.2 7 5.2 7z"/>'),
  attach: wrap('<path d="M19.5 11.5 12 19a4.8 4.8 0 0 1-6.8-6.8l8-8a3.2 3.2 0 0 1 4.5 4.5l-8 8a1.7 1.7 0 0 1-2.4-2.4l7-7"/>'),
  photo: wrap('<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="9.8" r="1.6"/><path d="M4.2 17.2 9.5 12l3.6 3.6 2.6-2.2 4 3.8"/>'),
  camera: wrap('<path d="M3.5 8.5h3.2l1.6-2.3h7.4l1.6 2.3h3.2v11H3.5z"/><circle cx="12" cy="13.6" r="3.1"/>'),
  mic: wrap('<rect x="9.2" y="3" width="5.6" height="10.2" rx="2.8"/><path d="M5.8 11.4a6.2 6.2 0 0 0 12.4 0M12 17.6V21"/>'),
  file: wrap('<path d="M6 3.5h7l5 5v12H6z"/><path d="M13 3.5v5h5"/>'),
  reply: wrap('<path d="M9.5 6.5 4 11.5l5.5 5"/><path d="M4 11.5h9a6 6 0 0 1 6 6v1"/>'),
  copy: wrap('<rect x="8.5" y="8.5" width="11" height="12" rx="2.5"/><path d="M15.5 8.5v-2a2.5 2.5 0 0 0-2.5-2.5H7a2.5 2.5 0 0 0-2.5 2.5v8A2.5 2.5 0 0 0 7 17h1.5"/>'),
  search: wrap('<circle cx="11" cy="11" r="6.2"/><path d="M15.6 15.6 20 20"/>'),
  clock: wrap('<circle cx="12" cy="12" r="8.2"/><path d="M12 7.4V12l3 2"/>'),
  queue: wrap('<path d="M4.5 7.5h15M4.5 12h15M4.5 16.5h9"/>'),
  offline: wrap('<path d="M3.5 4.5l17 15"/><path d="M8.5 15.5a5 5 0 0 1 6-.4"/><path d="M5 12a11 11 0 0 1 3-1.9M16 10.1a11 11 0 0 1 3 1.9"/><path d="M12 19h.01"/>'),
  wifi: wrap('<path d="M4.5 9.5a12 12 0 0 1 15 0"/><path d="M7.5 13a8 8 0 0 1 9 0"/><path d="M10.5 16.4a4 4 0 0 1 3 0"/><path d="M12 19.5h.01"/>'),

  // Personnes et salons
  chat: wrap('<path d="M20.5 11.5a8 8 0 0 1-8 8H8.5L4 22v-4.6a8 8 0 0 1 3-10.6 8 8 0 0 1 4.5-1.3h1a8 8 0 0 1 8 6z"/>'),
  room: wrap('<path d="M5 4.5v15M12 4.5v15M19 4.5v15"/><path d="M8 8.5h1M15 8.5h1M8 14.5h1M15 14.5h1"/>'),
  contacts: wrap('<circle cx="11" cy="8.5" r="3.4"/><path d="M4.5 20c0-3.4 2.9-5.6 6.5-5.6s6.5 2.2 6.5 5.6"/><path d="M19.5 5.5v5M17 8h5"/>'),
  invite: wrap('<circle cx="9" cy="8.5" r="3.2"/><path d="M3 20c0-3.3 2.7-5.4 6-5.4 1.2 0 2.4.3 3.4.8"/><path d="M18 13.5v6M15 16.5h6"/>'),
  profile: wrap('<circle cx="12" cy="8" r="3.6"/><path d="M4.8 20.5c0-3.9 3.2-6.4 7.2-6.4s7.2 2.5 7.2 6.4"/>'),
  visibility: wrap('<path d="M2.5 12S6 6.5 12 6.5 21.5 12 21.5 12 18 17.5 12 17.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>'),
  visibilityOff: wrap('<path d="M3.5 4.5l17 15"/><path d="M9.2 7.3A9.6 9.6 0 0 1 12 6.5c6 0 9.5 5.5 9.5 5.5a17 17 0 0 1-2.6 3.2"/><path d="M6.6 8.6A16 16 0 0 0 2.5 12S6 17.5 12 17.5a9.4 9.4 0 0 0 3.4-.6"/><path d="M9.9 10.1a3 3 0 0 0 4.1 4.2"/>'),

  // Réglages et sécurité
  settings: wrap('<circle cx="12" cy="12" r="3.1"/><path d="M12 3.2v2.1M12 18.7v2.1M3.2 12h2.1M18.7 12h2.1M6.1 6.1l1.5 1.5M16.4 16.4l1.5 1.5M17.9 6.1l-1.5 1.5M7.6 16.4l-1.5 1.5"/>'),
  lock: wrap('<rect x="5" y="10.3" width="14" height="9.7" rx="2.4"/><path d="M8.6 10.3V8a3.4 3.4 0 0 1 6.8 0v2.3"/><circle cx="12" cy="15" r="1.2"/>'),
  unlock: wrap('<rect x="5" y="10.3" width="14" height="9.7" rx="2.4"/><path d="M8.6 10.3V8a3.4 3.4 0 0 1 6.4-1.5"/>'),
  shield: wrap('<path d="M12 3.5 19 6v6c0 4-3 7-7 8.5-4-1.5-7-4.5-7-8.5V6z"/><path d="M9 12l2.2 2.2 3.8-4.2"/>'),
  key: wrap('<circle cx="8.5" cy="15.5" r="3.5"/><path d="M11 13 20 4M16.5 7.5 19 10M14 5l2.5 2.5"/>'),
  backup: wrap('<path d="M4.5 13.5v4.2A2.3 2.3 0 0 0 6.8 20h10.4a2.3 2.3 0 0 0 2.3-2.3v-4.2"/><path d="M12 3.8v10.4M8 10.3l4 4 4-4"/>'),
  restore: wrap('<path d="M4.5 12a7.5 7.5 0 1 0 2.4-5.5"/><path d="M4.5 4.5v4.3h4.3"/><path d="M12 8.5v4l2.6 1.6"/>'),
  trash: wrap('<path d="M4.5 7h15M9.5 7V4.5h5V7M7 7l.9 12.5h8.2L17 7"/><path d="M10.5 10.5v5.5M13.5 10.5v5.5"/>'),
  phone: wrap('<rect x="6.5" y="2.5" width="11" height="19" rx="2.4"/><path d="M10.3 18.4h3.4"/>'),
  alert: wrap('<path d="M12 4 21 19.5H3z"/><path d="M12 9.5v4.2M12 16.6h.01"/>'),

  // Divers
  qr: wrap('<path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4z"/><path d="M14 14h2.2v2.2H14zM17.8 14H20v2.2h-2.2zM14 17.8h2.2V20H14zM17.8 17.8H20V20h-2.2z"/>'),
  share: wrap('<path d="M12 15.5V4M8 7.5 12 3.6l4 3.9"/><path d="M5 13v6.5h14V13"/>'),
  play: wrap('<path d="M8.5 5.8v12.4L19 12z"/>'),
  pause: wrap('<path d="M9 5.5v13M15 5.5v13"/>'),
  stop: wrap('<rect x="6.5" y="6.5" width="11" height="11" rx="2"/>'),
  pin: wrap('<path d="M12 3.5c3.3 0 6 2.6 6 5.9 0 4.2-6 11.1-6 11.1S6 13.6 6 9.4c0-3.3 2.7-5.9 6-5.9z"/><circle cx="12" cy="9.2" r="2.2"/>'),
  edit: wrap('<path d="M4.5 19.5h4L19 9a2.1 2.1 0 0 0-3-3L5.5 16.5z"/><path d="M15 7.5 17.5 10"/>'),
};

// Anciens noms conservés : un seul dessin, plusieurs appels possibles.
Object.assign(icons, {
  gear: icons.settings,
  clip: icons.attach,
  image: icons.photo,
  download: icons.backup,
  usersPlus: icons.invite,
  users: icons.contacts,
  eye: icons.visibility,
});

export const icon = (name, extra = '') => icons[name] ?? icons.alert;
