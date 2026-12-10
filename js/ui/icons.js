// Icônes SVG uniquement : aucun emoji dans l'interface.
const wrap = (body, extra = '') =>
  `<svg viewBox="0 0 24 24" aria-hidden="true" ${extra} fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${body}</svg>`;

export const icons = {
  back: wrap('<path d="M15 5l-7 7 7 7"/>'),
  next: wrap('<path d="M9 5l7 7-7 7"/>'),
  plus: wrap('<path d="M12 5v14M5 12h14"/>'),
  chat: wrap('<path d="M21 12a8 8 0 0 1-8 8H8l-4 3v-6a8 8 0 0 1 8-9h1a8 8 0 0 1 8 4z"/>'),
  users: wrap('<circle cx="9" cy="8" r="3.2"/><path d="M3 20c0-3.3 2.7-5.4 6-5.4s6 2.1 6 5.4"/><path d="M16 5.5a3 3 0 0 1 0 5.6M17 20c0-2.2-.7-3.9-2-5"/>'),
  contacts: wrap('<circle cx="12" cy="8" r="3.4"/><path d="M5 20c0-3.7 3.1-6 7-6s7 2.3 7 6"/>'),
  gear: wrap('<circle cx="12" cy="12" r="3"/><path d="M12 3v2.2M12 18.8V21M3 12h2.2M18.8 12H21M6 6l1.6 1.6M16.4 16.4 18 18M18 6l-1.6 1.6M7.6 16.4 6 18"/>'),
  lock: wrap('<rect x="5" y="10.5" width="14" height="9.5" rx="2.5"/><path d="M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/><circle cx="12" cy="15" r="1.2"/>'),
  unlock: wrap('<rect x="5" y="10.5" width="14" height="9.5" rx="2.5"/><path d="M8.5 10.5V8a3.5 3.5 0 0 1 6.6-1.6"/>'),
  camera: wrap('<path d="M4 8.5h3l1.6-2.2h6.8L17 8.5h3v11H4z"/><circle cx="12" cy="13.5" r="3.2"/>'),
  share: wrap('<path d="M12 15V4M8 7.5 12 4l4 3.5"/><path d="M5 13v6.5h14V13"/>'),
  qr: wrap('<path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4z"/><path d="M14 14h2v2h-2zM18 14h2v2h-2zM14 18h2v2h-2zM18 18h2v2h-2z"/>'),
  clip: wrap('<path d="M20 11.5 12 19.5a5 5 0 0 1-7-7l8-8a3.4 3.4 0 0 1 4.8 4.8l-8 8a1.8 1.8 0 0 1-2.6-2.6l7.2-7.2"/>'),
  send: wrap('<path d="M4 12 20 5l-5 7 5 7z" fill="currentColor" stroke="none"/>'),
  check: wrap('<path d="M5 13l5 5 9-11"/>'),
  close: wrap('<path d="M6 6l12 12M18 6 6 18"/>'),
  image: wrap('<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.6"/><path d="M4 17l5-5 4 4 3-2.5 4 3.5"/>'),
  file: wrap('<path d="M6 3.5h7l5 5v12H6z"/><path d="M13 3.5v5h5"/>'),
  download: wrap('<path d="M12 4v11M8 11.5l4 4 4-4"/><path d="M5 19.5h14"/>'),
  shield: wrap('<path d="M12 3.5 19 6v6c0 4-3 7-7 8.5-4-1.5-7-4.5-7-8.5V6z"/><path d="M9 12l2.2 2.2L15.5 10"/>'),
  key: wrap('<circle cx="8.5" cy="15.5" r="3.5"/><path d="M11 13 20 4M16.5 7.5 19 10M14 5l2.5 2.5"/>'),
  trash: wrap('<path d="M5 7h14M9 7V4.5h6V7M7 7l1 13h8l1-13"/>'),
  refresh: wrap('<path d="M20 12a8 8 0 1 1-2.6-5.9"/><path d="M20 4v4.5h-4.5"/>'),
  usersPlus: wrap('<circle cx="9" cy="8" r="3.2"/><path d="M3 20c0-3.3 2.7-5.4 6-5.4 1.3 0 2.5.3 3.5.9"/><path d="M18 14v6M15 17h6"/>'),
  eye: wrap('<path d="M2.5 12S6 6.5 12 6.5 21.5 12 21.5 12 18 17.5 12 17.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>'),
  clock: wrap('<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>'),
  phone: wrap('<rect x="6.5" y="2.5" width="11" height="19" rx="2.5"/><path d="M10.5 18.5h3"/>'),
  alert: wrap('<path d="M12 4 21 19.5H3z"/><path d="M12 9.5v4.2M12 16.6v.1"/>'),
};

export const icon = (name, extra = '') => icons[name] ?? '';
