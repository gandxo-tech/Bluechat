import {
  b64u,
  createIdentityWithBackup,
  fromB64u,
  identityFromRaw,
  peerIdFromDhPub,
  textOf,
  utf8,
} from '../core/crypto.js?v=8';
import { Mesh } from '../core/mesh.js?v=8';
import { createTransport } from '../core/transport/index.js?v=8';
import * as media from '../core/media.js?v=8';
import * as store from '../core/store.js?v=8';
import * as vault from '../core/vault.js?v=8';
import { icon } from './icons.js?v=8';
import { renderOnboarding } from './onboarding.js?v=8';

const INVITE_PREFIX = 'blc1.';
const ROOM_PREFIX = 'blc2.';
const CODE_LENGTH = 6;

let self = null;
let mesh = null;
let contacts = [];
let rooms = [];
let peers = [];
let unread = new Map();
let previews = new Map();
let info = [];
let screen = { name: 'home' };
let tab = 'chats';
let draft = '';
let settings = null;
let transportLabel = 'initialisation…';
let pendingRaw = null;
let sending = false;
let markedConv = null;
const objectUrls = [];

const host = () => {
  const root = document.querySelector('#app');
  if (!root) throw new Error('#app introuvable');
  return root;
};

const escapeHtml = (value) =>
  String(value).replace(/[&<>"']/g, (character) => {
    switch (character) {
      case '&':
        return '&amp;';
      case '<':
        return '&lt;';
      case '>':
        return '&gt;';
      case '"':
        return '&quot;';
      default:
        return '&#39;';
    }
  });

const shortId = (peerId) => (peerId.match(/.{1,4}/g) ?? [peerId]).join(' ').toUpperCase();
const currentConv = () => (screen.room ? `room:${screen.room.id}` : screen.contact?.peerId ?? '');
const formatTime = (ts) => new Date(ts).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });

const avatarHtml = (row, size = '') => {
  if (row?.avatar) return `<span class="avatar ${size}"><img src="${row.avatar}" alt="" /></span>`;
  const letter = String(row?.alias ?? '?').slice(0, 1).toUpperCase();
  return `<span class="avatar ${size}">${escapeHtml(letter)}</span>`;
};

export async function boot() {
  settings = await store.getSettings();
  self = await store.getSelf();
  if (self) await refreshData();
  route();
}

async function refreshData() {
  contacts = await store.listContacts();
  rooms = await store.listRooms();
  unread = await store.unreadCounts();
}

function route() {
  if (!settings.onboarded) {
    renderOnboarding(host(), async () => {
      settings = await store.patchSettings({ onboarded: true });
      route();
    });
    return;
  }
  if (!self) {
    screen = { name: 'signup' };
    return render();
  }
  if (!settings.profile) {
    screen = { name: 'profile' };
    return render();
  }
  if (!settings.code) {
    screen = { name: 'code' };
    return render();
  }
  if (!vault.isUnlocked()) {
    screen = { name: 'lock' };
    return render();
  }
  if (!mesh) void startMesh();
  if (['signup', 'profile', 'code', 'lock', 'backup'].includes(screen.name)) screen = { name: 'home' };
  render();
  void handleIncomingLink();
}

async function startMesh() {
  if (!self || mesh) return;
  contacts = await store.listContacts();
  const transport = createTransport({ peerId: self.peerId, alias: publicAlias() });
  transportLabel = transport.label;
  mesh = new Mesh({ ...self, alias: publicAlias() }, transport);
  mesh.events = {
    onPeers: (list) => {
      peers = list;
      if (screen.name !== 'chat') render();
    },
    onMessage: () => void syncScreen(),
    onMessageState: () => void syncScreen(),
    onInfo: (line) => {
      info = [line, ...info].slice(0, 3);
      render();
    },
    onMedia: (record) => updateMediaUi(record),
    onUnread: (counts) => {
      unread = counts;
      if (screen.name !== 'chat') render();
    },
    onRooms: () => void refreshData().then(render),
    onContacts: () => void refreshData().then(render),
    onNotify: ({ title, body }) => void pushNotification(title, body),
  };
  await mesh.start();
  await mesh.flushPending();
  await refreshHome();
}

async function syncScreen() {
  if (screen.name === 'chat') {
    await refreshData();
    await fillThread(currentConv());
    return;
  }
  await refreshHome();
}

async function refreshHome() {
  await refreshData();
  previews = new Map();
  for (const contact of contacts) {
    const rows = await store.getMessages(contact.peerId);
    const last = rows[rows.length - 1];
    if (!last) continue;
    const body =
      last.kind === 'media' ? 'Pièce jointe' : ((await mesh?.readText(last)) ?? 'Message chiffré');
    previews.set(contact.peerId, { body, ts: last.ts });
  }
  render();
}

async function pushNotification(title, body) {
  if (settings?.notifications === false) return;
  if (document.visibilityState === 'visible' && document.hasFocus()) return;
  if (!('Notification' in window) || Notification.permission !== 'granted') return;
  try {
    const registration = await navigator.serviceWorker?.ready;
    registration?.active?.postMessage({ type: 'notify', title, body });
  } catch {
    // Sans service worker, la notification locale est simplement perdue.
  }
}

function askNotifications() {
  if (settings?.notifications === false) return;
  try {
    if ('Notification' in window && Notification.permission === 'default') {
      const pending = Notification.requestPermission();
      if (pending && typeof pending.catch === 'function') pending.catch(() => {});
    }
  } catch {
    // Refus ou API absente : l'app continue sans notification.
  }
}

// --- Invitations ----------------------------------------------------------
const inviteCode = (row) =>
  INVITE_PREFIX +
  b64u(utf8(JSON.stringify({ v: 1, a: publicAlias(row), x: b64u(row.dhPub), e: b64u(row.signPub) })));

// Ce que les autres voient de nous, selon la visibilité choisie.
function publicAlias(row = self) {
  const mode = settings?.visibility ?? 'visible';
  if (mode === 'invisible') return 'Contact Bluechat';
  if (mode === 'anonyme') return `Anonyme ${String(row.peerId ?? '').slice(0, 4).toUpperCase()}`;
  return row.alias;
}

const roomCode = (room) =>
  ROOM_PREFIX +
  b64u(
    utf8(
      JSON.stringify({
        v: 1,
        r: room.id,
        n: room.name,
        vis: room.visibility,
        o: room.owner,
        a: publicAlias(),
        x: b64u(self.dhPub),
        e: b64u(self.signPub),
      }),
    ),
  );

const shareLink = (code) => `${location.origin}${location.pathname}#add=${code}`;

async function handleIncomingLink() {
  const hash = location.hash || '';
  if (!hash.startsWith('#add=')) return;
  const code = decodeURIComponent(hash.slice(5));
  history.replaceState(null, '', location.pathname);
  await addFromInvite(code);
}

async function addFromInvite(raw) {
  const code = String(raw ?? '').trim();
  if (!code) return;
  if (code.startsWith(ROOM_PREFIX)) return joinRoom(code);

  try {
    if (!code.startsWith(INVITE_PREFIX)) throw new Error('ce code ne vient pas de Bluechat');
    const payload = JSON.parse(textOf(fromB64u(code.slice(INVITE_PREFIX.length))));
    if (typeof payload.x !== 'string' || typeof payload.e !== 'string') throw new Error('invitation incomplète');
    const dhPub = fromB64u(payload.x);
    const signPub = fromB64u(payload.e);
    if (dhPub.length !== 32 || signPub.length !== 32) throw new Error('clés invalides');

    const peerId = await peerIdFromDhPub(dhPub);
    if (peerId === self.peerId) throw new Error("c'est ta propre invitation");
    if (contacts.some((contact) => contact.peerId === peerId)) throw new Error('ce contact est déjà enregistré');

    const alias = String(payload.a ?? '').trim().slice(0, 24) || peerId.slice(0, 6).toUpperCase();
    await store.putContact({ peerId, alias, dhPub, signPub, at: Date.now() });
    await refreshData();
    info = [`${alias} ajouté`, ...info].slice(0, 3);
    screen = { name: 'home' };
    render();
  } catch (error) {
    info = [`Invitation refusée : ${error?.message ?? error}`, ...info].slice(0, 3);
    render();
  }
}

async function joinRoom(code) {
  try {
    const payload = JSON.parse(textOf(fromB64u(code.slice(ROOM_PREFIX.length))));
    if (!payload.r || !payload.o) throw new Error('lien de salon incomplet');
    const dhPub = fromB64u(payload.x);
    const signPub = fromB64u(payload.e);
    const ownerId = await peerIdFromDhPub(dhPub);
    if (ownerId !== payload.o) throw new Error('lien de salon incohérent');

    if (!contacts.some((contact) => contact.peerId === ownerId)) {
      await store.putContact({
        peerId: ownerId,
        alias: String(payload.a ?? 'Organisateur').slice(0, 24),
        dhPub,
        signPub,
        at: Date.now(),
      });
    }

    let room = await store.getRoom(payload.r);
    if (!room) {
      room = {
        id: payload.r,
        name: String(payload.n ?? 'Salon').slice(0, 40),
        visibility: payload.vis === 'public' ? 'public' : 'private',
        members: [ownerId],
        owner: ownerId,
        at: Date.now(),
      };
      await store.putRoom(room);
    } else if (!room.members.includes(ownerId)) {
      room = { ...room, members: [...room.members, ownerId] };
      await store.putRoom(room);
    }

    await refreshData();
    if (mesh) await mesh.sendJoinRequest(room);
    screen = { name: 'chat', room };
    render();
  } catch (error) {
    info = [`Salon refusé : ${error.message}`, ...info].slice(0, 3);
    render();
  }
}

// --- Notifications locales ------------------------------------------------
function notifyState() {
  if (settings?.notifications === false) return 'Notifications locales désactivées sur cet appareil.';
  if (!('Notification' in window)) return 'Notifications non prises en charge par ce navigateur.';
  if (Notification.permission === 'granted') return 'Notifications locales activées.';
  if (Notification.permission === 'denied') return 'Notifications bloquées dans les réglages du navigateur.';
  return 'Notifications locales en attente d’autorisation.';
}

// --- Rendu ---------------------------------------------------------------
function render() {
  if (!settings?.onboarded) return;
  // Une feuille ouverte (QR, invitation, estimation) ne doit pas être
  // détruite par un rafraîchissement de présence ou un message qui arrive.
  if (document.querySelector('dialog[open]')) return;
  // Une discussion ouverte n'est pas reconstruite : le champ de saisie et le
  // défilement restent stables. Les messages arrivent par fillThread.
  if (screen.name !== 'chat') delete host().dataset.conv;
  else if (host().dataset.conv === currentConv() && document.querySelector('#thread')) return;
  switch (screen.name) {
    case 'signup':
      return renderSignup();
    case 'profile':
      return renderProfile();
    case 'code':
      return renderCode();
    case 'backup':
      return renderBackup();
    case 'lock':
      return renderLock();
    case 'chat':
      return renderChat();
    case 'settings':
      return renderSettings();
    case 'newroom':
      return renderNewRoom();
    case 'addcontact':
      return renderAddContact();
    case 'scan':
      return renderScan();
    case 'install':
      return renderInstall();
    case 'codechange':
      return renderCodeChange();
    case 'profile-edit':
      return renderProfileEdit();
    default:
      return renderHome();
  }
}

function renderSignup() {
  host().innerHTML = `
    <main class="onboarding">
      <div class="logo" aria-hidden="true">
        <svg viewBox="0 0 48 48" role="presentation">
          <path d="M24 5v38" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".55" />
          <path d="M24 10l10 8-10 8-10-8z" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
          <path d="M24 26l10 8-10 8-10-8z" fill="currentColor" fill-opacity=".18" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
        </svg>
      </div>
      <h1>Choisis ton <span>pseudo</span></h1>
      <p class="lede">Un seul pseudo suffit. Aucun email, aucun mot de passe. Ton identité se crée dans ce téléphone.</p>
      <form id="create" class="stack">
        <label for="alias">Pseudo</label>
        <input id="alias" name="alias" maxlength="24" placeholder="Ex. Exaucé" autocomplete="nickname" required />
        <button type="submit">Continuer</button>
      </form>
      <p class="fine">Les clés privées sont générées ici et ne sortent jamais de l'appareil.</p>
    </main>
  `;

  host().querySelector('#create')?.addEventListener('submit', (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    const alias = String(new FormData(form).get('alias') ?? '').trim();
    if (!alias) return;
    void (async () => {
      const { identity, raw } = await createIdentityWithBackup();
      const row = { id: 'self', alias: alias.slice(0, 24), bio: '', avatar: '', ...identity };
      await store.putSelf(row);
      self = row;
      pendingRaw = raw;
      screen = { name: 'profile' };
      render();
    })();
  });
}

function renderProfile() {
  const row = self;
  host().innerHTML = `
    <header class="top">
      <div class="brand">Ton <span>profil</span></div>
      <span class="pill">${escapeHtml(row.alias)}</span>
    </header>
    <main class="home">
      <section class="card profile-card">
        <div class="avatar-picker">
          <div id="avatar-preview">${avatarHtml(row, 'xl')}</div>
          <div class="stack">
            <label class="ghost-label" for="photo">${icon('image')} Choisir une photo</label>
            <input id="photo" type="file" accept="image/*" hidden />
            <p class="hint">Recadrée en carré et réduite. Elle reste dans ce téléphone.</p>
          </div>
        </div>
      </section>
      <section class="card">
        <div class="card-head"><h2>Bio</h2><span class="counter" id="bio-count">0 / 150</span></div>
        <textarea id="bio" rows="3" maxlength="150" placeholder="Une phrase pour te présenter.">${escapeHtml(row.bio ?? '')}</textarea>
      </section>
      <button id="save-profile">Continuer</button>
    </main>
  `;

  const preview = host().querySelector('#avatar-preview');
  const bio = host().querySelector('#bio');
  const counter = host().querySelector('#bio-count');
  let avatar = row.avatar ?? '';

  counter.textContent = `${(row.bio ?? '').length} / 150`;
  bio?.addEventListener('input', () => {
    counter.textContent = `${bio.value.length} / 150`;
  });

  host().querySelector('#photo')?.addEventListener('change', (event) => {
    const file = event.target.files?.[0];
    if (!file) return;
    void (async () => {
      avatar = await squareAvatar(file, 160);
      if (preview) preview.innerHTML = `<span class="avatar xl"><img src="${avatar}" alt="" /></span>`;
    })();
  });

  host().querySelector('#save-profile')?.addEventListener('click', () => {
    void (async () => {
      const next = { ...self, avatar, bio: String(bio?.value ?? '').slice(0, 150) };
      await store.putSelf(next);
      self = next;
      settings = await store.patchSettings({ profile: true });
      screen = { name: 'code' };
      render();
    })();
  });
}

async function squareAvatar(file, size) {
  const bitmap = await createImageBitmap(file);
  const side = Math.min(bitmap.width, bitmap.height);
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  canvas.getContext('2d')?.drawImage(
    bitmap,
    (bitmap.width - side) / 2,
    (bitmap.height - side) / 2,
    side,
    side,
    0,
    0,
    size,
    size,
  );
  return canvas.toDataURL('image/jpeg', 0.72);
}

function pinInput(id, label) {
  return `
    <label for="${id}">${label}</label>
    <input id="${id}" class="pin" inputmode="numeric" autocomplete="off" maxlength="${CODE_LENGTH}"
      pattern="[0-9]*" placeholder="••••••" />
  `;
}

function renderCode() {
  host().innerHTML = `
    <main class="onboarding">
      <div class="badge-icon">${icon('lock')}</div>
      <h1>Protège <span>l'historique</span></h1>
      <p class="lede">Ce code ouvre l'app et déverrouille tes messages. Sans lui, l'historique reste illisible.</p>
      <form id="set-code" class="stack">
        ${pinInput('code', 'Code à 6 chiffres')}
        ${pinInput('code2', 'Répète le code')}
        <p class="hint" id="code-error"></p>
        <button type="submit">Enregistrer le code</button>
      </form>
    </main>
  `;

  host().querySelectorAll('.pin').forEach((input) => {
    input.addEventListener('input', () => {
      input.value = input.value.replace(/\D/g, '').slice(0, CODE_LENGTH);
    });
  });

  host().querySelector('#set-code')?.addEventListener('submit', (event) => {
    event.preventDefault();
    const first = host().querySelector('#code')?.value ?? '';
    const second = host().querySelector('#code2')?.value ?? '';
    const error = host().querySelector('#code-error');
    if (first.length !== CODE_LENGTH) {
      if (error) error.textContent = 'Le code doit contenir 6 chiffres.';
      return;
    }
    if (first !== second) {
      if (error) error.textContent = 'Les deux codes ne sont pas identiques.';
      return;
    }
    void (async () => {
      await vault.setCode(first);
      // La copie chiffrée des clés rend la sauvegarde possible plus tard.
      if (pendingRaw) {
        try {
          await store.patchSettings({ keybox: await vault.sealIdentity(pendingRaw) });
        } catch {
          // Sans cette copie, seul le fichier créé maintenant restera possible.
        }
      }
      settings = await store.getSettings();
      const passkey = await vault.passkeySupported();
      screen = { name: 'backup' };
      settings = await store.patchSettings({ passkeyAvailable: passkey });
      render();
    })();
  });
}

function renderBackup() {
  host().innerHTML = `
    <main class="onboarding">
      <div class="badge-icon">${icon('key')}</div>
      <h1>Sauvegarde <span>facultative</span></h1>
      <p class="lede">Pour changer de téléphone, crée un fichier de secours chiffré par une phrase que tu choisis.</p>
      <div class="warn">${icon('alert')}<p>Sans cette sauvegarde, effacer les données de l'app signifie un nouveau pseudo et la perte des contacts. Aucun serveur ne peut te rendre ton identité.</p></div>
      <form id="backup" class="stack">
        <label for="phrase">Ta phrase (8 caractères minimum)</label>
        <input id="phrase" type="password" autocomplete="new-password" placeholder="Une phrase à toi, pas une liste de mots" />
        <button type="submit">Créer le fichier de secours</button>
        <button type="button" class="ghost" id="skip-backup">Passer — je garde ce téléphone</button>
      </form>
      <p class="hint" id="backup-msg"></p>
    </main>
  `;

  const finish = async () => {
    await store.patchSettings({ profile: true });
    settings = await store.getSettings();
    pendingRaw = null;
    await refreshData();
    screen = { name: 'home' };
    await startMesh();
    void askNotifications();
    void refreshHome();
  };

  host().querySelector('#skip-backup')?.addEventListener('click', () => void finish());

  host().querySelector('#backup')?.addEventListener('submit', (event) => {
    event.preventDefault();
    const phrase = host().querySelector('#phrase')?.value ?? '';
    void (async () => {
      try {
        if (!pendingRaw) throw new Error('identité déjà engagée : sauvegarde impossible sur cet appareil');
        const payload = {
          v: 1,
          alias: self.alias,
          bio: self.bio ?? '',
          avatar: self.avatar ?? '',
          dh: b64u(pendingRaw.dh),
          sign: b64u(pendingRaw.sign),
          dhPub: b64u(pendingRaw.dhPub),
          signPub: b64u(pendingRaw.signPub),
        };
        const box = await vault.wrapWithPhrase(utf8(JSON.stringify(payload)), phrase);
        download(`bluechat-${self.alias.toLowerCase().replace(/\s+/g, '-')}.bluechat`, JSON.stringify(box));
        await store.patchSettings({ backup: true });
        pendingRaw = null;
        await finish();
      } catch (error) {
        const message = host().querySelector('#backup-msg');
        if (message) message.textContent = String(error.message ?? error);
      }
    })();
  });
}

function download(name, text) {
  const blob = new Blob([text], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = name;
  anchor.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 2000);
}

function renderLock() {
  const hasPasskey = Boolean(settings.passkey);
  host().innerHTML = `
    <main class="onboarding lock">
      <div class="badge-icon">${icon('lock')}</div>
      <h1>Bluechat est <span>verrouillé</span></h1>
      <p class="lede">Entre ton code pour déverrouiller l'historique de ${escapeHtml(self?.alias ?? 'ce téléphone')}.</p>
      <form id="unlock" class="stack">
        ${pinInput('code', 'Code à 6 chiffres')}
        <button type="submit">Déverrouiller</button>
        ${hasPasskey ? `<button type="button" class="ghost" id="passkey">${icon('shield')} Utiliser l'empreinte</button>` : ''}
      </form>
      <p class="hint" id="lock-error"></p>
      <div class="lock-foot">
        <button type="button" class="ghost link" id="restore">Restaurer une sauvegarde</button>
        <input id="restore-file" type="file" accept=".bluechat,application/json" hidden />
        <label class="ghost-label" for="restore-phrase" hidden id="phrase-label">Phrase de sauvegarde</label>
        <input id="restore-phrase" type="password" placeholder="Phrase de sauvegarde" hidden />
      </div>
    </main>
  `;

  const input = host().querySelector('#code');
  input?.addEventListener('input', () => {
    input.value = input.value.replace(/\D/g, '').slice(0, CODE_LENGTH);
    if (input.value.length === CODE_LENGTH) host().querySelector('#unlock')?.requestSubmit();
  });

  const showError = (message) => {
    const error = host().querySelector('#lock-error');
    if (error) error.textContent = message;
  };

  host().querySelector('#unlock')?.addEventListener('submit', (event) => {
    event.preventDefault();
    void (async () => {
      const code = host().querySelector('#code')?.value ?? '';
      const result = await vault.unlockWithCode(code);
      if (!result.ok) {
        showError(result.error ?? 'code refusé');
        if (input) input.value = '';
        return;
      }
      await afterUnlock();
    })();
  });

  host().querySelector('#passkey')?.addEventListener('click', () => {
    void (async () => {
      try {
        const result = await vault.unlockWithPasskey();
        if (!result.ok) return showError(result.error ?? 'empreinte refusée');
        await afterUnlock();
      } catch (error) {
        showError(String(error.message ?? error));
      }
    })();
  });

  host().querySelector('#restore')?.addEventListener('click', () => {
    host().querySelector('#restore-file')?.click();
  });

  host().querySelector('#restore-file')?.addEventListener('change', (event) => {
    const file = event.target.files?.[0];
    if (!file) return;
    for (const id of ['#restore-phrase', '#phrase-label']) {
      host().querySelector(id)?.removeAttribute('hidden');
    }
    const phrase = host().querySelector('#restore-phrase');
    phrase?.addEventListener('change', () => {
      void (async () => {
        try {
          await restoreFromFile(file, phrase.value);
        } catch {
          showError('sauvegarde illisible : phrase incorrecte ?');
        }
      })();
    });
  });
}

async function afterUnlock() {
  await mesh?.flushPending();
  await startMesh();
  screen = { name: 'home' };
  void askNotifications();
  await refreshHome();
  void handleIncomingLink();
}

function renderHome() {
  const totalUnread = [...unread.values()].reduce((sum, value) => sum + value, 0);
  const reachable = peers.filter((peerId) => peerId !== self.peerId);
  const logHtml = info.length
    ? `<ul class="log">${info.map((line) => `<li>${escapeHtml(line)}</li>`).join('')}</ul>`
    : '';

  host().innerHTML = `
    <header class="top">
      <div class="brand">Blue<span>chat</span></div>
      <div class="top-actions">
        <span class="pill ${reachable.length ? 'on' : ''}">${reachable.length} à portée</span>
        <button class="ghost icon" data-act="settings" aria-label="Réglages">${icon('gear')}</button>
      </div>
    </header>
    <nav class="tabs" role="tablist">
      <button class="tab ${tab === 'chats' ? 'on' : ''}" data-tab="chats">Discussions${totalUnread ? `<span class="badge">${totalUnread}</span>` : ''}</button>
      <button class="tab ${tab === 'rooms' ? 'on' : ''}" data-tab="rooms">Salons${rooms.length ? `<span class="badge soft">${rooms.length}</span>` : ''}</button>
      <button class="tab ${tab === 'contacts' ? 'on' : ''}" data-tab="contacts">Contacts</button>
    </nav>
    <main class="home">
      ${installed() ? '' : installCardHtml()}
      ${logHtml}
      ${tab === 'chats' ? chatsHtml(peers) : tab === 'rooms' ? roomsHtml() : contactsHtml()}
      <p class="hint center">${escapeHtml(transportLabel)}</p>
    </main>
    <div class="fab-row">
      <button class="ghost icon" data-act="add-contact" aria-label="Ajouter un contact">${icon('usersPlus')}</button>
      <button class="ghost icon" data-act="my-code" aria-label="Mon invitation">${icon('qr')}</button>
      <button data-act="new-room">${icon('plus')} Nouveau salon</button>
    </div>
    <dialog id="sheet"></dialog>
  `;

  wireCommon();
  host().querySelectorAll('[data-tab]').forEach((element) => {
    element.addEventListener('click', () => {
      tab = element.dataset.tab;
      render();
    });
  });
}

const installed = () =>
  window.matchMedia?.('(display-mode: standalone)').matches === true || window.navigator.standalone === true;

const installCardHtml = () => `
  <section class="card install-card">
    <div class="install-row">
      <span class="install-icon" aria-hidden="true">${icon('phone')}</span>
      <div class="conv-body">
        <strong>Installer Bluechat</strong>
        <small>Plein écran, sans barre d'adresse, et utilisable hors ligne.</small>
      </div>
    </div>
    <button class="ghost" data-act="install">Installer</button>
  </section>`;

function renderInstall() {
  const promptReady = Boolean(window.__installPrompt);
  const idevice = /iPad|iPhone|iPod/.test(navigator.userAgent);
  const steps = promptReady
    ? 'Appuie sur le bouton ci-dessous, puis confirme l’installation.'
    : idevice
      ? 'Ouvre le menu Partager de Safari, puis choisis « Sur l’écran d’accueil ».'
      : 'Ouvre le menu de ton navigateur, puis choisis « Installer l’application » ou « Ajouter à l’écran d’accueil ».';

  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Installer Bluechat</strong><span class="status">Application</span></div>
    </header>
    <main class="home">
      <section class="card">
        <div class="install-row">
          <span class="install-icon large" aria-hidden="true">${icon('phone')}</span>
          <div class="conv-body">
            <strong>Sur ton téléphone</strong>
            <small class="hint">Bluechat s’ouvre comme une application : plein écran, sans barre d’adresse.</small>
          </div>
        </div>
        <p class="hint">${steps}</p>
        ${promptReady ? `<button data-act="do-install">Installer maintenant</button>` : ''}
        <p class="hint" id="install-msg"></p>
      </section>
      <section class="card">
        <div class="card-head"><h2>Ce que tu gardes</h2></div>
        <p class="hint">Ton pseudo, ta photo, tes contacts et tes messages restent sur l’appareil. L’application installée démarre plus vite et continue de fonctionner sans réseau.</p>
      </section>
    </main>
  `;

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'home' };
    render();
  });

  host().querySelector('[data-act="do-install"]')?.addEventListener('click', () => {
    void (async () => {
      const message = host().querySelector('#install-msg');
      const prompt = window.__installPrompt;
      if (!prompt) {
        if (message) message.textContent = 'L’invitation n’est plus disponible. Utilise le menu du navigateur.';
        return;
      }
      prompt.prompt();
      const choice = await prompt.userChoice;
      window.__installPrompt = null;
      if (message) {
        message.textContent =
          choice.outcome === 'accepted' ? 'Installation lancée.' : 'Installation refusée. Tu peux réessayer plus tard.';
      }
    })();
  });
}

function chatsHtml(peerList) {
  if (!contacts.length) {
    return `<section class="card"><p class="empty">Aucune conversation.<br /><span class="hint">Ajoute quelqu'un avec son lien ou son QR.</span></p></section>`;
  }
  const rows = contacts
    .map((contact) => {
      const online = peerList.includes(contact.peerId);
      const count = unread.get(contact.peerId) ?? 0;
      const preview = previews.get(contact.peerId);
      return `
        <button class="conv" data-act="open" data-peer="${contact.peerId}">
          ${avatarHtml(contact)}
          <span class="conv-body">
            <strong>${escapeHtml(contact.alias)}</strong>
            <small>${preview ? escapeHtml(preview.body.slice(0, 46)) : online ? 'à portée' : 'hors de portée'}</small>
          </span>
          ${count ? `<span class="badge">${count}</span>` : `<span class="dot ${online ? 'on' : ''}"></span>`}
        </button>`;
    })
    .join('');
  return `<section class="card"><div class="card-head"><h2>Discussions</h2></div>${rows}</section>`;
}

function roomsHtml() {
  if (!rooms.length) {
    return `<section class="card"><p class="empty">Aucun salon.<br /><span class="hint">Crée un salon public, ou rejoins-en un avec un lien.</span></p></section>`;
  }
  const rows = rooms
    .map((room) => {
      const count = unread.get(`room:${room.id}`) ?? 0;
      return `
        <button class="conv" data-act="open-room" data-room="${room.id}">
          <span class="avatar">${escapeHtml(room.name.slice(0, 1).toUpperCase())}</span>
          <span class="conv-body">
            <strong>${escapeHtml(room.name)}</strong>
            <small>${room.members.length} membre${room.members.length > 1 ? 's' : ''} · ${room.visibility === 'public' ? 'public' : 'privé'}</small>
          </span>
          ${count ? `<span class="badge">${count}</span>` : '<span class="dot"></span>'}
        </button>`;
    })
    .join('');
  return `<section class="card"><div class="card-head"><h2>Salons</h2></div>${rows}</section>`;
}

function contactsHtml() {
  if (!contacts.length) {
    return `<section class="card"><p class="empty">Aucun contact.<br /><span class="hint">Échange un lien ou un QR pour commencer.</span></p></section>`;
  }
  const rows = contacts
    .map(
      (contact) => `
      <div class="peer">
        ${avatarHtml(contact)}
        <div class="peer-id">
          <strong>${escapeHtml(contact.alias)}</strong>
          <code>${escapeHtml(shortId(contact.peerId))}</code>
        </div>
        <button class="ghost" data-act="open" data-peer="${contact.peerId}">Ouvrir</button>
      </div>`,
    )
    .join('');
  return `<section class="card"><div class="card-head"><h2>Contacts</h2><span class="hint">${contacts.length}</span></div>${rows}</section>`;
}

function wireCommon() {
  host().querySelectorAll('[data-act]').forEach((element) => {
    element.addEventListener('click', () => {
      const action = element.dataset.act;
      if (action === 'settings') {
        screen = { name: 'settings' };
        render();
      }
      if (action === 'add-contact') {
        screen = { name: 'addcontact' };
        render();
      }
      if (action === 'new-room') {
        screen = { name: 'newroom' };
        render();
      }
      if (action === 'install') {
        screen = { name: 'install' };
        render();
      }
      if (action === 'my-code') {
        void showMyCode();
      }
      if (action === 'open') {
        const contact = contacts.find((candidate) => candidate.peerId === element.dataset.peer);
        if (!contact) return;
        screen = { name: 'chat', contact };
        render();
      }
      if (action === 'open-room') {
        const room = rooms.find((candidate) => candidate.id === element.dataset.room);
        if (!room) return;
        screen = { name: 'chat', room };
        render();
      }
    });
  });
}

function renderChat() {
  const room = screen.room;
  const contact = screen.contact;
  const conv = room ? `room:${room.id}` : contact.peerId;
  host().dataset.conv = conv;
  const online = room ? room.members.some((peerId) => peers.includes(peerId)) : peers.includes(contact.peerId);
  const title = room ? room.name : contact.alias;
  const subtitle = room
    ? `${room.members.length} membre${room.members.length > 1 ? 's' : ''} · ${room.visibility === 'public' ? 'public' : 'privé'}`
    : online
      ? 'à portée'
      : 'hors de portée';

  objectUrls.splice(0).forEach((url) => URL.revokeObjectURL(url));

  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who">
        <strong>${escapeHtml(title)}</strong>
        <span class="status"><span class="dot ${online ? 'on' : ''}"></span>${escapeHtml(subtitle)}</span>
      </div>
      <button class="ghost icon" data-act="chat-invite" aria-label="Invitation">${icon('share')}</button>
    </header>
    <main class="chat">
      <div id="thread" class="thread"><p class="empty">Chargement…</p></div>
      <form id="composer" class="composer">
        <button type="button" class="ghost icon" data-act="attach" aria-label="Joindre un fichier">${icon('clip')}</button>
        <input id="msg" placeholder="Message chiffré…" autocomplete="off" maxlength="2000" value="${escapeHtml(draft)}" />
        <button type="submit" aria-label="Envoyer">${icon('send')}</button>
      </form>
      <input id="file" type="file" hidden />
    </main>
    <dialog id="sheet"></dialog>
  `;

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'home' };
    draft = '';
    void refreshHome();
  });

  host().querySelector('[data-act="chat-invite"]')?.addEventListener('click', () => {
    if (room) void showRoomInvite(room);
    else void showMyCode();
  });

  const input = host().querySelector('#msg');
  input?.addEventListener('input', () => {
    draft = input.value;
  });

  host().querySelector('#composer')?.addEventListener('submit', (event) => {
    event.preventDefault();
    const body = host().querySelector('#msg')?.value.trim() ?? '';
    if (!body || !mesh || sending) return;
    sending = true;
    draft = '';
    void (async () => {
      try {
        if (room) await mesh.sendRoomText(room, body);
        else await mesh.sendText(contact, body);
      } catch (error) {
        info = [`Envoi impossible : ${error.message ?? error}`, ...info].slice(0, 3);
      } finally {
        sending = false;
        await fillThread(conv);
      }
    })();
  });

  host().querySelector('[data-act="attach"]')?.addEventListener('click', () => {
    if (room) {
      info = ['Les pièces jointes passent pour l’instant par une discussion privée.', ...info].slice(0, 3);
      render();
      return;
    }
    host().querySelector('#file')?.click();
  });

  host().querySelector('#file')?.addEventListener('change', (event) => {
    const file = event.target.files?.[0];
    if (file) void confirmMedia(file, contact);
    event.target.value = '';
  });

  if (markedConv !== conv) {
    markedConv = conv;
    void mesh?.markRead(conv);
  }
  void fillThread(conv);
}

async function fillThread(conv) {
  const box = document.querySelector('#thread');
  if (!box) return;
  const rows = await store.getMessages(conv);
  const html = [];
  for (const row of rows) {
    if (row.kind === 'media') {
      const record = await store.getMedia(row.mediaId);
      html.push(`
        <div class="bubble ${row.dir} media" data-media="${escapeHtml(row.mediaId)}" data-dir="${row.dir}">
          <div class="file-slot"><div class="bar"><i style="width:0%"></i></div><span class="media-state">en cours…</span></div>
          <span class="meta">${formatTime(row.ts)}${row.dir === 'out' ? ` · ${stateLabel(row.state)}` : ''}</span>
        </div>`);
      if (record) updateMediaElement(row.mediaId, record);
      continue;
    }
    const body = (await mesh?.readText(row)) ?? 'Message chiffré';
    html.push(`
      <div class="bubble ${row.dir}" data-id="${row.id}">
        <p>${escapeHtml(body)}</p>
        <span class="meta">${formatTime(row.ts)}${row.dir === 'out' ? ` · ${stateLabel(row.state)}` : ''}</span>
      </div>`);
  }
  // Un rendu a pu remplacer la liste pendant l'attente : on reprend l'élément vivant.
  const live = document.querySelector('#thread');
  if (!live) return;
  live.innerHTML = html.length
    ? html.join('')
    : `<p class="empty">Aucun message.<br /><span class="hint">Écris le premier : il partira de téléphone en téléphone.</span></p>`;
  live.scrollTop = live.scrollHeight;
  await hydrateMedia();
}

function stateLabel(state) {
  if (state === 'delivered') return 'remis';
  if (state === 'received') return 'arrivé';
  if (state === 'sending') return 'envoi…';
  if (state === 'failed') return 'échec';
  return 'envoyé';
}

async function hydrateMedia() {
  for (const element of document.querySelectorAll('[data-media]')) {
    const record = await store.getMedia(element.dataset.media);
    if (record) updateMediaElement(element.dataset.media, record);
  }
}

async function updateMediaElement(id, record) {
  const element = document.querySelector(`[data-media="${id}"]`);
  if (!element) return;
  const slot = element.querySelector('.file-slot');
  if (!slot) return;

  if (record.state === 'sending' || record.state === 'receiving' || record.state === 'ready') {
    const done = record.dir === 'in' ? record.have : record.sent;
    const pct = record.chunks ? Math.round((done / record.chunks) * 100) : 0;
    slot.innerHTML = `
      <div class="file-card">
        <div class="file-row">${icon('file')}<span>${escapeHtml(record.name)}</span></div>
        <div class="bar"><i style="width:${pct}%"></i></div>
        <div class="file-foot"><span class="media-state">${record.state === 'receiving' ? 'réception' : 'envoi'} ${pct} %</span><span>${media.sizeLabel(record.size)}</span></div>
      </div>`;
    return;
  }

  if (record.state === 'failed') {
    slot.innerHTML = `
      <div class="file-card">
        <div class="file-row">${icon('alert')}<span>${escapeHtml(record.name)}</span></div>
        <div class="file-foot"><span class="media-state">échec</span><span>${media.sizeLabel(record.size)}</span></div>
      </div>`;
    return;
  }

  if (slot.dataset.ready === '1') return;
  slot.dataset.ready = '1';
  try {
    const blob = await media.assemble(record);
    const url = URL.createObjectURL(blob);
    objectUrls.push(url);
    if (record.mime.startsWith('image/')) {
      slot.innerHTML = `<img class="attach-img" src="${url}" alt="${escapeHtml(record.name)}" />`;
    } else if (record.mime.startsWith('video/')) {
      slot.innerHTML = `<video class="attach-img" src="${url}" controls playsinline></video>`;
    } else if (record.mime.startsWith('audio/')) {
      slot.innerHTML = `<audio class="attach-audio" src="${url}" controls></audio>`;
    } else {
      slot.innerHTML = `<a class="file-card" href="${url}" download="${escapeHtml(record.name)}">
        <div class="file-row">${icon('file')}<span>${escapeHtml(record.name)}</span></div>
        <div class="file-foot"><span>${media.sizeLabel(record.size)}</span><span class="linkish">${icon('download')} ouvrir</span></div>
      </a>`;
    }
  } catch (error) {
    slot.innerHTML = `<div class="file-card"><div class="file-row">${icon('alert')}<span>${escapeHtml(record.name)}</span></div><div class="file-foot"><span class="media-state">illisible : ${escapeHtml(String(error.message ?? error))}</span></div></div>`;
  }
}

function updateMediaUi(record) {
  void updateMediaElement(record.id, record);
}

async function confirmMedia(file, contact) {
  const estimate = media.estimate(file.size);
  const sheet = document.querySelector('#sheet');
  if (!sheet) return;
  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
    <h2>Envoyer ce fichier</h2>
    <div class="file-card">
      <div class="file-row">${icon(file.type.startsWith('image/') ? 'image' : 'file')}<span>${escapeHtml(file.name)}</span></div>
      <div class="file-foot"><span>${media.sizeLabel(file.size)}</span><span>${estimate.chunks} morceaux</span></div>
    </div>
    <div class="warn">${icon('clock')}<p>Par Bluetooth, le transfert prend environ <strong>${estimate.label}</strong>. Les deux téléphones doivent rester à portée pendant l'envoi.</p></div>
    <button id="send-media">Envoyer maintenant</button>
  `;
  sheet.showModal();
  sheet.querySelector('#send-media')?.addEventListener('click', () => {
    sheet.close();
    void (async () => {
      try {
        const record = await media.createOutgoing(file, contact.peerId);
        await mesh.sendMedia(contact, record);
        await fillThread(contact.peerId);
      } catch (error) {
        info = [`Pièce jointe refusée : ${error.message ?? error}`, ...info].slice(0, 3);
        render();
      }
    })();
  });
}

const VISIBILITY = {
  visible: {
    label: 'Visible',
    hint: 'Ton pseudo part avec tes invitations et tes salons. Tes contacts te reconnaissent.',
  },
  invisible: {
    label: 'Invisible',
    hint: 'Les liens et les salons portent le nom « Contact Bluechat ». Tu restes joignable, sans donner ton pseudo.',
  },
  anonyme: {
    label: 'Anonyme',
    hint: 'Un nom neutre dérivé de ton identifiant te remplace : Anonyme XXXX. Tu changes de nom sans changer d’identité.',
  },
};

const visibilityMode = () => (VISIBILITY[settings?.visibility] ? settings.visibility : 'visible');

function renderSettings() {
  const mode = visibilityMode();
  const notifOn = settings.notifications !== false;
  const permission = 'Notification' in window ? Notification.permission : 'absent';

  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Réglages</strong><span class="status">${escapeHtml(self.alias)}</span></div>
    </header>
    <main class="home">
      <section class="card">
        <div class="profile-line">${avatarHtml(self, 'lg')}
          <div class="conv-body"><strong>${escapeHtml(self.alias)}</strong><small>${escapeHtml(shortId(self.peerId))}</small></div>
          <button class="ghost" data-act="edit-profile">Modifier</button>
        </div>
        <p class="hint">${self.bio ? escapeHtml(self.bio) : 'Pas de bio.'}</p>
      </section>

      <section class="card">
        <div class="card-head"><h2>Visibilité</h2><span class="hint">${VISIBILITY[mode].label}</span></div>
        <div class="choices">
          ${Object.entries(VISIBILITY)
            .map(
              ([value, entry]) => `
            <label class="choice"><input type="radio" name="visibility" value="${value}" ${value === mode ? 'checked' : ''} />
              <span><strong>${entry.label}</strong><small>${entry.hint}</small></span>
            </label>`,
            )
            .join('')}
        </div>
        <p class="hint" id="vis-msg">Visibilité « ${VISIBILITY[mode].label} » enregistrée sur cet appareil.</p>
      </section>

      <section class="card">
        <div class="card-head"><h2>Notifications</h2>
          <label class="switch"><input type="checkbox" id="notif" role="switch" ${notifOn ? 'checked' : ''} aria-label="Notifications locales" /><span></span></label>
        </div>
        <p class="hint" id="notif-msg">${escapeHtml(notifyState())}</p>
        ${permission === 'default' ? '<button class="ghost" data-act="ask-notif">Autoriser dans le navigateur</button>' : ''}
      </section>

      <section class="card">
        <div class="card-head"><h2>Sécurité</h2></div>
        <button class="ghost" data-act="change-code">${icon('key')} Changer le code d’accès</button>
        <button class="ghost" data-act="passkey">${icon('shield')} ${settings.passkey ? 'Empreinte activée' : 'Ajouter l’empreinte du téléphone'}</button>
        ${settings.passkey ? '<button class="ghost" data-act="drop-passkey">Retirer l’empreinte</button>' : ''}
        <button class="ghost" data-act="lock">${icon('lock')} Verrouiller maintenant</button>
        <p class="hint" id="settings-msg"></p>
      </section>

      <section class="card">
        <div class="card-head"><h2>Sauvegarde</h2></div>
        <p class="hint" id="backup-state">${settings.backup ? 'Un fichier de secours a déjà été créé. Tu peux en refaire un à tout moment.' : 'Aucune sauvegarde : si tu effaces les données, ton identité est perdue.'}</p>
        <button class="ghost" data-act="backup-now">${icon('key')} Créer un fichier de secours</button>
        <button class="ghost" data-act="restore-now">${icon('download')} Restaurer une sauvegarde</button>
      </section>

      <section class="card">
        <div class="card-head"><h2>Application</h2></div>
        <button class="ghost" data-act="install">${icon('phone')} Installer Bluechat</button>
        <button class="ghost danger" data-act="wipe">${icon('trash')} Effacer cet appareil</button>
        <p class="hint" id="wipe-msg"></p>
      </section>
    </main>
    <dialog id="sheet"></dialog>
  `;

  const on = (action, handler) =>
    host().querySelector(`[data-act="${action}"]`)?.addEventListener('click', handler);
  const say = (id, text) => {
    const element = host().querySelector(id);
    if (element) element.textContent = text;
  };

  on('back', () => {
    screen = { name: 'home' };
    render();
  });

  on('edit-profile', () => {
    screen = { name: 'profile-edit' };
    render();
  });

  host().querySelectorAll('input[name="visibility"]').forEach((input) => {
    input.addEventListener('change', () => {
      void (async () => {
        const value = input.value;
        settings = await store.patchSettings({ visibility: value });
        if (mesh) mesh.self.alias = publicAlias();
        render();
        say('#vis-msg', `Visibilité « ${VISIBILITY[value].label} » enregistrée sur cet appareil.`);
      })();
    });
  });

  host().querySelector('#notif')?.addEventListener('change', (event) => {
    void (async () => {
      const wanted = event.target.checked;
      // L'interrupteur est enregistré tout de suite : il ne reste jamais
      // dans un état qui contredit le réglage.
      settings = await store.patchSettings({ notifications: wanted });
      render();
      if (!wanted) {
        say('#notif-msg', 'Notifications locales désactivées.');
        return;
      }
      say('#notif-msg', 'Autorisation demandée au navigateur…');
      const state = await askNotificationPermission();
      if (state !== 'granted') {
        settings = await store.patchSettings({ notifications: false });
        render();
      }
      const reason = {
        absent: 'Ce navigateur ne gère pas les notifications.',
        denied: 'Le navigateur bloque les notifications : autorise-les dans ses réglages.',
        default: 'Autorisation refusée : tu peux réessayer avec le bouton.',
        granted: 'Notifications locales activées : elles arrivent quand l’onglet est en arrière-plan.',
      };
      say('#notif-msg', reason[state] ?? notifyState());
    })();
  });

  on('ask-notif', () => {
    void (async () => {
      say('#notif-msg', 'Autorisation demandée au navigateur…');
      const state = await askNotificationPermission();
      if (state === 'granted') settings = await store.patchSettings({ notifications: true });
      render();
      say(
        '#notif-msg',
        state === 'granted'
          ? 'Notifications locales activées : elles arrivent quand l’onglet est en arrière-plan.'
          : 'Le navigateur n’a pas donné l’autorisation.',
      );
    })();
  });

  on('change-code', () => {
    screen = { name: 'codechange' };
    render();
  });

  on('passkey', () => {
    void (async () => {
      try {
        if (settings.passkey) {
          say('#settings-msg', 'Empreinte déjà enregistrée pour ce téléphone.');
          return;
        }
        say('#settings-msg', 'Demande d’empreinte en cours…');
        const result = await vault.enrollPasskey(self.alias);
        if (!result.ok) {
          say('#settings-msg', result.error ?? 'empreinte indisponible');
          return;
        }
        settings = await store.getSettings();
        render();
        say('#settings-msg', 'Empreinte activée : elle ouvre l’app sans le code.');
      } catch (error) {
        say('#settings-msg', String(error.message ?? error));
      }
    })();
  });

  on('drop-passkey', () => {
    void (async () => {
      settings = await store.patchSettings({ passkey: null });
      render();
      say('#settings-msg', 'Empreinte retirée : seul le code ouvre maintenant l’app.');
    })();
  });

  on('lock', () => {
    vault.lockNow();
    screen = { name: 'lock' };
    render();
  });

  on('backup-now', () => {
    void (async () => {
      const sheet = host().querySelector('#sheet');
      if (!sheet) return;
      let raw = null;
      try {
        raw = await identityRaw();
      } catch {
        raw = null;
      }
      if (!raw) {
        say('#backup-state', 'Cet appareil garde une identité sans copie des clés : recrée un profil pour obtenir une sauvegarde.');
        return;
      }
      sheet.innerHTML = `
        <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
        <h2>Phrase de sauvegarde</h2>
        <p class="hint">Choisis une phrase d’au moins 8 caractères, et garde-la. Sans elle, le fichier reste illisible.</p>
        <input id="phrase-now" type="password" autocomplete="new-password" placeholder="8 caractères minimum" />
        <button id="make-backup">Créer le fichier</button>
        <p class="hint" id="backup-msg"></p>
      `;
      sheet.showModal();
      sheet.querySelector('#make-backup')?.addEventListener('click', () => {
        void (async () => {
          try {
            const phrase = sheet.querySelector('#phrase-now')?.value ?? '';
            const payload = {
              v: 1,
              alias: self.alias,
              bio: self.bio ?? '',
              avatar: self.avatar ?? '',
              dh: b64u(raw.dh),
              sign: b64u(raw.sign),
              dhPub: b64u(raw.dhPub),
              signPub: b64u(raw.signPub),
            };
            const box = await vault.wrapWithPhrase(utf8(JSON.stringify(payload)), phrase);
            download(`bluechat-${self.alias.toLowerCase().replace(/\s+/g, '-')}.bluechat`, JSON.stringify(box));
            await store.patchSettings({ backup: true });
            settings = await store.getSettings();
            sheet.close();
            render();
            say('#backup-state', 'Fichier de secours créé et téléchargé.');
          } catch (error) {
            const message = sheet.querySelector('#backup-msg');
            if (message) message.textContent = String(error.message ?? error);
          }
        })();
      });
    })();
  });

  on('restore-now', () => {
    const sheet = host().querySelector('#sheet');
    if (!sheet) return;
    sheet.innerHTML = `
      <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
      <h2>Restaurer une sauvegarde</h2>
      <p class="hint">Le fichier remplace l’identité de cet appareil. Tu devras choisir un nouveau code.</p>
      <input id="restore-pick" type="file" accept=".bluechat,application/json" />
      <input id="restore-phrase-now" type="password" placeholder="Phrase de sauvegarde" />
      <button id="restore-go">Restaurer</button>
      <p class="hint" id="restore-msg"></p>
    `;
    sheet.showModal();
    sheet.querySelector('#restore-go')?.addEventListener('click', () => {
      void (async () => {
        const file = sheet.querySelector('#restore-pick')?.files?.[0];
        const phrase = sheet.querySelector('#restore-phrase-now')?.value ?? '';
        if (!file) {
          const message = sheet.querySelector('#restore-msg');
          if (message) message.textContent = 'Choisis un fichier .bluechat.';
          return;
        }
        sheet.close();
        try {
          await restoreFromFile(file, phrase);
        } catch {
          say('#backup-state', 'Sauvegarde illisible : la phrase ne correspond pas à ce fichier.');
        }
      })();
    });
  });

  on('install', () => {
    screen = { name: 'install' };
    render();
  });

  on('wipe', () => {
    const sheet = host().querySelector('#sheet');
    if (!sheet) return;
    sheet.innerHTML = `
      <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
      <h2>Effacer cet appareil ?</h2>
      <p class="hint">Ton pseudo, tes contacts, tes messages et leurs clés disparaissent. Sans fichier de secours, aucun serveur ne peut les rendre.</p>
      <button class="danger" id="wipe-go">Effacer définitivement</button>
    `;
    sheet.showModal();
    sheet.querySelector('#wipe-go')?.addEventListener('click', () => {
      sheet.close();
      void (async () => {
        try {
          await mesh?.stop();
        } catch {
          // Un transport déjà arrêté ne doit pas bloquer l'effacement.
        }
        mesh = null;
        await store.wipe();
        vault.lockNow();
        location.replace(location.pathname);
      })();
    });
  });
}

// Quelles clés privées peuvent encore partir dans un fichier de secours.
async function identityRaw() {
  if (pendingRaw) return pendingRaw;
  return vault.readIdentityBox();
}

async function restoreFromFile(file, phrase) {
  const box = JSON.parse(await file.text());
  const bytes = await vault.unwrapWithPhrase(box, phrase);
  const payload = JSON.parse(textOf(bytes));
  const identity = await identityFromRaw({
    dh: fromB64u(payload.dh),
    sign: fromB64u(payload.sign),
    dhPub: fromB64u(payload.dhPub),
    signPub: fromB64u(payload.signPub),
  });
  await store.putSelf({
    id: 'self',
    alias: String(payload.alias ?? 'Retrouvé').slice(0, 24),
    bio: String(payload.bio ?? '').slice(0, 150),
    avatar: String(payload.avatar ?? ''),
    ...identity,
  });
  self = await store.getSelf();
  vault.lockNow();
  pendingRaw = null;
  await store.patchSettings({ code: null, profile: true, passkey: null, keybox: null, backup: false });
  settings = await store.getSettings();
  screen = { name: 'code' };
  render();
}

async function askNotificationPermission() {
  if (!('Notification' in window)) return 'absent';
  if (Notification.permission === 'granted') return 'granted';
  if (Notification.permission === 'denied') return 'denied';
  try {
    // Une invitation ignorée ne doit pas laisser l'écran en attente.
    const result = await Promise.race([
      Notification.requestPermission(),
      new Promise((resolve) => window.setTimeout(() => resolve('default'), 8000)),
    ]);
    return result === 'granted' ? 'granted' : result === 'denied' ? 'denied' : 'default';
  } catch {
    return 'denied';
  }
}

function renderCodeChange() {
  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Code d’accès</strong><span class="status">6 chiffres</span></div>
    </header>
    <main class="home">
      <section class="card stack">
        ${pinInput('old-code', 'Code actuel')}
        ${pinInput('new-code', 'Nouveau code')}
        ${pinInput('new-code2', 'Répète le nouveau code')}
        <p class="hint" id="code-error"></p>
        <button id="save-code">Changer le code</button>
        <p class="hint">L’historique et les fichiers sont rechiffrés avec le nouveau code. Le calcul prend quelques secondes.</p>
      </section>
    </main>
  `;

  host().querySelectorAll('.pin').forEach((input) => {
    input.addEventListener('input', () => {
      input.value = input.value.replace(/\D/g, '').slice(0, CODE_LENGTH);
    });
  });

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'settings' };
    render();
  });

  host().querySelector('#save-code')?.addEventListener('click', () => {
    void (async () => {
      const button = host().querySelector('#save-code');
      const error = host().querySelector('#code-error');
      const oldCode = host().querySelector('#old-code')?.value ?? '';
      const first = host().querySelector('#new-code')?.value ?? '';
      const second = host().querySelector('#new-code2')?.value ?? '';
      const fail = (text) => {
        if (error) error.textContent = text;
      };
      if (oldCode.length !== CODE_LENGTH) return fail('Entre ton code actuel.');
      if (first.length !== CODE_LENGTH) return fail('Le nouveau code doit contenir 6 chiffres.');
      if (first !== second) return fail('Les deux nouveaux codes ne sont pas identiques.');
      if (first === oldCode) return fail('Choisis un code différent de l’actuel.');
      if (button) {
        button.disabled = true;
        button.textContent = 'Changement…';
      }
      try {
        const check = await vault.unlockWithCode(oldCode);
        if (!check.ok) throw new Error(check.error ?? 'code actuel refusé');
        await vault.rekeyTo(first);
        settings = await store.getSettings();
        screen = { name: 'settings' };
        render();
        const message = host().querySelector('#settings-msg');
        if (message) message.textContent = 'Code changé : tout l’historique est relu avec le nouveau code.';
      } catch (failure) {
        if (error) error.textContent = String(failure.message ?? failure);
        if (button) {
          button.disabled = false;
          button.textContent = 'Changer le code';
        }
      }
    })();
  });
}

function renderProfileEdit() {
  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Mon profil</strong><span class="status">pseudo, photo, bio</span></div>
    </header>
    <main class="home">
      <section class="card">
        <div class="avatar-picker">
          <div id="avatar-preview">${avatarHtml(self, 'xl')}</div>
          <div class="stack">
            <label class="ghost-label" for="photo">${icon('image')} Changer la photo</label>
            <input id="photo" type="file" accept="image/*" hidden />
            <p class="hint">Recadrée en carré et réduite. Elle reste dans ce téléphone.</p>
          </div>
        </div>
      </section>
      <section class="card stack">
        <label for="alias">Pseudo</label>
        <input id="alias" maxlength="24" autocomplete="nickname" value="${escapeHtml(self.alias)}" />
        <label for="bio">Bio</label>
        <textarea id="bio" rows="3" maxlength="150">${escapeHtml(self.bio ?? '')}</textarea>
        <p class="hint">Ton identifiant ne change pas. Les contacts qui t’ont déjà ajouté gardent l’ancien nom.</p>
        <p class="hint" id="profile-msg"></p>
        <button id="save-profile-edit">Enregistrer</button>
      </section>
    </main>
  `;

  const preview = host().querySelector('#avatar-preview');
  let avatar = self.avatar ?? '';

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'settings' };
    render();
  });

  host().querySelector('#photo')?.addEventListener('change', (event) => {
    const file = event.target.files?.[0];
    if (!file) return;
    void (async () => {
      avatar = await squareAvatar(file, 160);
      if (preview) preview.innerHTML = `<span class="avatar xl"><img src="${avatar}" alt="" /></span>`;
    })();
  });

  host().querySelector('#save-profile-edit')?.addEventListener('click', () => {
    void (async () => {
      const alias = String(host().querySelector('#alias')?.value ?? '').trim().slice(0, 24);
      const message = host().querySelector('#profile-msg');
      if (!alias) {
        if (message) message.textContent = 'Le pseudo ne peut pas rester vide.';
        return;
      }
      const next = { ...self, alias, bio: String(host().querySelector('#bio')?.value ?? '').slice(0, 150), avatar };
      await store.putSelf(next);
      self = next;
      if (mesh) mesh.self.alias = publicAlias();
      screen = { name: 'settings' };
      render();
    })();
  });
}

function renderNewRoom() {
  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Nouveau salon</strong><span class="status">public ou sur invitation</span></div>
    </header>
    <main class="home">
      <section class="card stack">
        <label for="room-name">Nom du salon</label>
        <input id="room-name" maxlength="40" placeholder="Ex. Voisins de Fidjrossè" />
        <div class="choices">
          <label class="choice"><input type="radio" name="vis" value="public" checked /><span><strong>Public</strong><small>Toute personne qui a le lien peut entrer.</small></span></label>
          <label class="choice"><input type="radio" name="vis" value="private" /><span><strong>Privé</strong><small>Seules les personnes que tu ajoutes entrent.</small></span></label>
        </div>
        <button id="create-room">Créer le salon</button>
        <p class="hint" id="room-msg"></p>
      </section>
      <section class="card stack">
        <div class="card-head"><h2>Rejoindre avec un lien</h2></div>
        <textarea id="room-code" rows="3" placeholder="blc2.…" spellcheck="false"></textarea>
        <button class="ghost" id="join-room">Rejoindre</button>
      </section>
    </main>
  `;

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'home' };
    render();
  });

  host().querySelector('#create-room')?.addEventListener('click', () => {
    void (async () => {
      const name = (host().querySelector('#room-name')?.value ?? '').trim();
      const visibility = host().querySelector('input[name="vis"]:checked')?.value ?? 'public';
      if (!name) {
        const message = host().querySelector('#room-msg');
        if (message) message.textContent = 'Donne un nom au salon.';
        return;
      }
      const room = {
        id: `r_${Math.random().toString(16).slice(2, 10)}${Math.random().toString(16).slice(2, 6)}`,
        name: name.slice(0, 40),
        visibility,
        members: [],
        owner: self.peerId,
        at: Date.now(),
      };
      await store.putRoom(room);
      await refreshData();
      screen = { name: 'chat', room };
      render();
    })();
  });

  host().querySelector('#join-room')?.addEventListener('click', () => {
    void joinRoom(host().querySelector('#room-code')?.value ?? '');
  });
}

function renderAddContact() {
  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Ajouter un contact</strong><span class="status">lien ou QR, jamais par un serveur</span></div>
    </header>
    <main class="home">
      ${info.length ? `<ul class="log">${info.map((line) => `<li>${escapeHtml(line)}</li>`).join('')}</ul>` : ''}
      <section class="card stack">
        <div class="card-head"><h2>Mon lien personnel</h2></div>
        <p class="hint">Envoie ce lien à quelqu'un : il t'ajoute directement dans son Bluechat.</p>
        <div class="row-actions">
          <button class="ghost" data-act="copy-link">${icon('share')} Copier le lien</button>
          <button class="ghost" data-act="show-qr">${icon('qr')} Mon QR</button>
        </div>
      </section>
      <section class="card stack">
        <div class="card-head"><h2>Son invitation</h2></div>
        <textarea id="invite" rows="3" placeholder="blc1.… ou blc2.…" spellcheck="false"></textarea>
        <div class="row-actions">
          <button data-act="add-code">Ajouter</button>
          <button class="ghost" data-act="scan">${icon('camera')} Scanner un QR</button>
        </div>
      </section>
      <p class="hint" id="add-msg"></p>
    </main>
    <dialog id="sheet"></dialog>
  `;

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'home' };
    render();
  });
  host().querySelector('[data-act="scan"]')?.addEventListener('click', () => {
    screen = { name: 'scan' };
    render();
  });
  host().querySelector('[data-act="show-qr"]')?.addEventListener('click', () => void showMyCode());
  host().querySelector('[data-act="copy-link"]')?.addEventListener('click', () => {
    void navigator.clipboard?.writeText(shareLink(inviteCode(self)));
    const message = host().querySelector('#add-msg');
    if (message) message.textContent = 'Lien copié.';
  });
  host().querySelector('[data-act="add-code"]')?.addEventListener('click', () => {
    void addFromInvite(host().querySelector('#invite')?.value ?? '');
  });
}

function renderScan() {
  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who"><strong>Scanner un QR</strong><span class="status">caméra arrière</span></div>
    </header>
    <main class="home">
      <section class="card scan-card">
        <video id="scan-video" playsinline muted></video>
        <p class="hint" id="scan-msg">Place le QR dans le cadre.</p>
      </section>
    </main>
  `;

  let stream = null;
  let stopped = false;
  const stop = () => {
    stopped = true;
    stream?.getTracks().forEach((track) => track.stop());
  };

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    stop();
    screen = { name: 'addcontact' };
    render();
  });

  void (async () => {
    const message = host().querySelector('#scan-msg');
    if (!('BarcodeDetector' in window)) {
      if (message) message.textContent = 'Ce navigateur ne sait pas lire un QR. Copie le lien à la place.';
      return;
    }
    try {
      stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' } });
      const video = host().querySelector('#scan-video');
      if (!video) return;
      video.srcObject = stream;
      await video.play();
      const detector = new window.BarcodeDetector({ formats: ['qr_code'] });
      const tick = async () => {
        if (stopped) return;
        try {
          const codes = await detector.detect(video);
          if (codes.length) {
            const value = codes[0].rawValue ?? '';
            stop();
            await addFromInvite(value.replace(/^.*#add=/, ''));
            return;
          }
        } catch {
          // Trame illisible : on réessaie.
        }
        window.setTimeout(tick, 400);
      };
      tick();
    } catch (error) {
      if (message) message.textContent = `Caméra indisponible : ${error.message ?? error}`;
    }
  })();
}

async function showMyCode() {
  const sheet = document.querySelector('#sheet');
  if (!sheet) return;
  const code = inviteCode(self);
  const link = shareLink(code);
  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
    <h2>Mon invitation</h2>
    ${qrImage(code)}
    <textarea rows="3" readonly spellcheck="false">${escapeHtml(code)}</textarea>
    <button id="copy-code">Copier le lien</button>
    <p class="hint">Fais scanner ce QR, ou envoie le lien. Rien ne passe par internet.</p>
  `;
  sheet.showModal();
  sheet.querySelector('#copy-code')?.addEventListener('click', () => {
    void navigator.clipboard?.writeText(link);
    const button = sheet.querySelector('#copy-code');
    if (button) button.textContent = 'Lien copié';
  });
}

async function showRoomInvite(room) {
  const sheet = document.querySelector('#sheet');
  if (!sheet) return;
  if (room.owner !== self.peerId) {
    sheet.innerHTML = `
      <form method="dialog" class="sheet-close"><button class="ghost icon">${icon('close')}</button></form>
      <h2>Salon « ${escapeHtml(room.name)} »</h2>
      <p class="hint">Seul le créateur peut partager un lien d'entrée. Tu peux inviter un contact depuis tes discussions.</p>
    `;
    sheet.showModal();
    return;
  }

  const code = roomCode(room);
  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost icon">${icon('close')}</button></form>
    <h2>Inviter dans « ${escapeHtml(room.name)} »</h2>
    ${qrImage(code)}
    <textarea rows="3" readonly spellcheck="false">${escapeHtml(code)}</textarea>
    <button id="copy-room">Copier le lien du salon</button>
    <p class="hint">${room.visibility === 'public' ? 'Toute personne avec ce lien peut entrer.' : 'Le lien fonctionne, mais un salon privé n’accepte que les personnes déjà connues de toi.'}</p>
  `;
  sheet.showModal();
  sheet.querySelector('#copy-room')?.addEventListener('click', () => {
    void navigator.clipboard?.writeText(code);
    const button = sheet.querySelector('#copy-room');
    if (button) button.textContent = 'Lien copié';
  });
}

function qrImage(code) {
  if (typeof globalThis.qrcode !== 'function') return '';
  try {
    const qr = globalThis.qrcode(0, 'L');
    qr.addData(code);
    qr.make();
    return `<img class="qr" src="${qr.createDataURL(5, 3)}" alt="QR d'invitation Bluechat" />`;
  } catch {
    return '';
  }
}
