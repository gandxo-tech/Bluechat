import {
  b64u,
  createIdentityWithBackup,
  fromB64u,
  identityFromRaw,
  peerIdFromDhPub,
  textOf,
  utf8,
} from '../core/crypto.js?v=11';
import { Mesh } from '../core/mesh.js?v=11';
import { createTransport } from '../core/transport/index.js?v=11';
import * as media from '../core/media.js?v=11';
import * as store from '../core/store.js?v=11';
import * as vault from '../core/vault.js?v=11';
import { icon } from './icons.js?v=11';
import { renderOnboarding } from './onboarding.js?v=11';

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
let settings = null;
let transportLabel = 'initialisation…';
let pendingRaw = null;
let sending = false;
let outbox = [];
let queueItems = [];
let threadRows = [];
let chatSearch = '';
let replyTo = null;
let recorder = null;
let recTimer = undefined;
let toastTimer = undefined;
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
  outbox = await store.listOutbox();
  queueItems = [];
  for (const row of outbox) {
    const message = await store.getMessage(row.id);
    queueItems.push({ id: row.id, to: row.to, conv: row.conv, ts: message?.ts ?? row.expiresAt, state: message?.state ?? 'queued' });
  }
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
      else updateNetLine();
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
    onRooms: () =>
      void refreshData().then(() => (screen.name === 'chat' ? refreshRoomScreen() : render())),
    onContacts: () => void refreshData().then(render),
    onNotify: ({ title, body }) => void pushNotification(title, body),
  };
  await mesh.start();
  await mesh.flushPending();
  await refreshHome();
}

// Le salon ouvert doit relire ses membres : une demande d'entrée arrive par le mesh.
async function refreshRoomScreen() {
  if (screen.room) {
    const fresh = await store.getRoom(screen.room.id);
    if (fresh) screen.room = fresh;
  }
  renderChat();
}

async function syncScreen() {
  if (screen.name === 'chat') {
    const conv = currentConv();
    // Un message arrivé dans la discussion ouverte est lu tout de suite.
    await mesh?.markRead(conv);
    await refreshData();
    await fillThread(conv);
    updateNetLine();
    return;
  }
  await refreshHome();
}

async function refreshHome() {
  await refreshData();
  previews = new Map();
  const conversations = [
    ...contacts.map((contact) => ({ conv: contact.peerId })),
    ...rooms.map((room) => ({ conv: `room:${room.id}` })),
  ];
  for (const entry of conversations) {
    const rows = await store.getMessages(entry.conv);
    const last = rows[rows.length - 1];
    if (!last) continue;
    let body;
    if (last.deleted) body = 'Message supprimé';
    else if (last.kind === 'media') body = (await store.getMedia(last.mediaId))?.name ?? 'Pièce jointe';
    else body = (await mesh?.readText(last)) ?? 'Message chiffré';
    previews.set(entry.conv, { body, ts: last.ts });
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
            <label class="ghost-label" for="photo">${icon('photo')} Choisir une photo</label>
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
      ${netCardHtml()}
      ${installed() ? '' : installCardHtml()}
      ${queueCardHtml()}
      ${logHtml}
      ${tab === 'chats' ? chatsHtml(peers) : tab === 'rooms' ? roomsHtml() : contactsHtml()}
      <p class="hint center">${escapeHtml(transportLabel)}</p>
    </main>
    <div class="fab-row">
      <button class="ghost icon" data-act="add-contact" aria-label="Ajouter un contact">${icon('contacts')}</button>
      <button class="ghost icon" data-act="my-code" aria-label="Mon invitation">${icon('qr')}</button>
      <button data-act="new-room">${icon('room')} Nouveau salon</button>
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
            <small>${previews.get(`room:${room.id}`) ? escapeHtml(previews.get(`room:${room.id}`).body.slice(0, 46)) : `${room.members.length + 1} membre${room.members.length + 1 > 1 ? 's' : ''} · ${room.visibility === 'public' ? 'public' : 'privé'}`}</small>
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
    ? `${room.members.length + 1} membre${room.members.length + 1 > 1 ? 's' : ''} · ${room.visibility === 'public' ? 'public' : 'privé'}`
    : online
      ? 'à portée'
      : 'hors de portée';
  const waiting = outbox.filter((row) => row.conv === conv).length;

  objectUrls.splice(0).forEach((url) => URL.revokeObjectURL(url));

  host().innerHTML = `
    <header class="top chat-top">
      <button class="ghost icon" data-act="back" aria-label="Retour">${icon('back')}</button>
      <div class="who">
        <strong>${escapeHtml(title)}</strong>
        <span class="status"><span class="dot ${online ? 'on' : ''}"></span>${escapeHtml(subtitle)}</span>
      </div>
      <button class="ghost icon" data-act="chat-search" aria-label="Rechercher dans la conversation">${icon('search')}</button>
      <button class="ghost icon" data-act="chat-invite" aria-label="Invitation">${icon('invite')}</button>
    </header>
    <main class="chat">
      ${room ? requestsHtml(room) : ''}
      <p class="net-line ${online ? '' : 'off'}" id="net-line">
        ${icon(online ? 'wifi' : 'offline')}
        <span>${online ? 'À portée : les messages partent directement.' : 'Hors ligne : les messages attendent un porteur.'}${waiting ? ` ${waiting} en attente.` : ''}</span>
      </p>
      <form id="searchbar" class="chat-search" ${chatSearch ? '' : 'hidden'}>
        <input id="search-input" type="search" placeholder="Chercher dans la conversation" value="${escapeHtml(chatSearch)}" autocomplete="off" />
        <span class="hint" id="search-count"></span>
        <button type="button" class="ghost icon" data-act="search-close" aria-label="Fermer la recherche">${icon('close')}</button>
      </form>
      <div id="thread" class="thread"><p class="empty">Chargement…</p></div>
      <div id="reply-bar" class="reply-bar" ${replyTo ? '' : 'hidden'}>
        <span class="reply-icon">${icon('reply')}</span>
        <div class="reply-body"><strong id="reply-name">${escapeHtml(replyTo?.alias ?? '')}</strong><span id="reply-text">${escapeHtml(replyTo?.body ?? '')}</span></div>
        <button type="button" class="ghost icon" data-act="reply-off" aria-label="Annuler la réponse">${icon('close')}</button>
      </div>
      <div id="rec-bar" class="rec-bar" hidden>
        <span class="rec-dot"></span>
        <span id="rec-time">0:00</span>
        <span class="hint">Note vocale en cours…</span>
        <button type="button" class="ghost icon" data-act="rec-cancel" aria-label="Annuler l’enregistrement">${icon('trash')}</button>
        <button type="button" class="icon-solid" data-act="rec-stop" aria-label="Envoyer la note vocale">${icon('check')}</button>
      </div>
      <form id="composer" class="composer">
        <button type="button" class="ghost icon" data-act="attach" aria-label="Joindre une photo ou un fichier">${icon('attach')}</button>
        <button type="button" class="ghost icon" data-act="record" aria-label="Note vocale">${icon('mic')}</button>
        <textarea id="msg" rows="1" placeholder="Message chiffré…" maxlength="2000">${escapeHtml(storedDraft(conv))}</textarea>
        <button type="submit" aria-label="Envoyer">${icon('send')}</button>
      </form>
      <input id="file" type="file" hidden />
      <input id="camera" type="file" accept="image/*" capture="environment" hidden />
    </main>
    <dialog id="sheet"></dialog>
  `;

  host().querySelector('[data-act="back"]')?.addEventListener('click', () => {
    screen = { name: 'home' };
    replyTo = null;
    chatSearch = '';
    void refreshHome();
  });

  host().querySelector('[data-act="chat-invite"]')?.addEventListener('click', () => {
    if (room) void showRoomInvite(room);
    else void showMyCode();
  });

  host().querySelector('[data-act="chat-search"]')?.addEventListener('click', () => {
    const bar = host().querySelector('#searchbar');
    if (!bar) return;
    if (bar.hasAttribute('hidden')) {
      bar.removeAttribute('hidden');
      host().querySelector('#search-input')?.focus();
      return;
    }
    chatSearch = '';
    bar.setAttribute('hidden', '');
    void fillThread(conv);
  });

  host().querySelector('#search-input')?.addEventListener('input', (event) => {
    chatSearch = event.target.value;
    void fillThread(conv);
  });

  host().querySelector('[data-act="search-close"]')?.addEventListener('click', () => {
    chatSearch = '';
    const bar = host().querySelector('#searchbar');
    if (bar) bar.setAttribute('hidden', '');
    void fillThread(conv);
  });

  host().querySelector('[data-act="reply-off"]')?.addEventListener('click', () => {
    replyTo = null;
    showReplyBar();
  });

  const textarea = host().querySelector('#msg');
  const form = host().querySelector('#composer');
  const grow = () => {
    if (!textarea) return;
    textarea.style.height = 'auto';
    textarea.style.height = `${Math.min(textarea.scrollHeight, 120)}px`;
  };
  grow();
  textarea?.addEventListener('input', () => {
    saveDraft(conv, textarea.value);
    grow();
  });
  textarea?.addEventListener('keydown', (event) => {
    if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
      event.preventDefault();
      form?.requestSubmit();
    }
  });

  form?.addEventListener('submit', (event) => {
    event.preventDefault();
    const body = textarea?.value.trim() ?? '';
    if (!body || !mesh || sending) return;
    if (room && !room.members.length) {
      toast('Ce salon n’a pas encore de membre : invite quelqu’un avec le bouton d’invitation.');
      return;
    }
    const quoted = replyTo;
    sending = true;
    if (textarea) textarea.value = '';
    saveDraft(conv, '');
    grow();
    replyTo = null;
    showReplyBar();
    void (async () => {
      try {
        if (room) await mesh.sendRoomText(room, body, quoted);
        else await mesh.sendText(contact, body, null, true, quoted);
      } catch (error) {
        if (textarea) textarea.value = body;
        saveDraft(conv, body);
        toast(`Envoi impossible : ${error.message ?? error}`);
      } finally {
        sending = false;
        await refreshData();
        updateNetLine();
        await fillThread(conv);
      }
    })();
  });

  host().querySelector('[data-act="attach"]')?.addEventListener('click', () => openAttach());

  host().querySelector('[data-act="record"]')?.addEventListener('click', () => {
    if (recorder) {
      try {
        recorder.rec.stop();
      } catch {
        void stopRecording();
      }
      return;
    }
    void startRecording();
  });
  host().querySelector('[data-act="rec-stop"]')?.addEventListener('click', () => {
    try {
      recorder?.rec.stop();
    } catch {
      void stopRecording();
    }
  });
  host().querySelector('[data-act="rec-cancel"]')?.addEventListener('click', () => cancelRecording());

  host().querySelector('#file')?.addEventListener('change', (event) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (file && contact) void confirmMedia(file, contact, {});
  });
  host().querySelector('#camera')?.addEventListener('change', (event) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (file && contact) void confirmMedia(file, contact, {});
  });

  host().querySelector('#thread')?.addEventListener('click', (event) => {
    const button = event.target.closest('[data-act="msg-menu"]');
    if (!button) return;
    const row = threadRows.find((candidate) => candidate.id === button.dataset.id);
    if (row) void openMessageMenu(row);
  });

  host().querySelectorAll('[data-act="accept-join"]').forEach((element) => {
    element.addEventListener('click', () => {
      void (async () => {
        const fresh = room ? await store.getRoom(room.id) : null;
        const request = fresh?.pending?.find((item) => item.peerId === element.dataset.peer);
        if (!fresh || !request || !mesh) return;
        const next = await mesh.acceptJoin(fresh, request);
        screen = { name: 'chat', room: next };
        await refreshData();
        renderChat();
      })();
    });
  });

  host().querySelectorAll('[data-act="refuse-join"]').forEach((element) => {
    element.addEventListener('click', () => {
      void (async () => {
        const fresh = room ? await store.getRoom(room.id) : null;
        if (!fresh || !mesh) return;
        const next = await mesh.refuseJoin(fresh, element.dataset.peer);
        screen = { name: 'chat', room: next };
        await refreshData();
        renderChat();
      })();
    });
  });

  // Toujours marquer lu : un message arrivé pendant l'absence doit compter.
  void mesh?.markRead(conv);
  void fillThread(conv);
}

const dayKey = (ts) => new Date(ts).toDateString();

function formatDay(ts) {
  if (dayKey(ts) === dayKey(Date.now())) return 'Aujourd’hui';
  if (dayKey(ts) === dayKey(Date.now() - 86400000)) return 'Hier';
  return new Date(ts).toLocaleDateString('fr-FR', { day: 'numeric', month: 'long', year: 'numeric' });
}

// Surligne sans laisser passer de HTML : chaque morceau est échappé.
function highlight(text, query) {
  const needle = query.trim();
  if (!needle) return escapeHtml(text);
  const pattern = new RegExp(needle.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'gi');
  let out = '';
  let last = 0;
  let match = pattern.exec(text);
  while (match) {
    out += escapeHtml(text.slice(last, match.index));
    out += `<mark>${escapeHtml(match[0])}</mark>`;
    last = match.index + match[0].length;
    if (match.index === pattern.lastIndex) pattern.lastIndex += 1;
    match = pattern.exec(text);
  }
  return out + escapeHtml(text.slice(last));
}

async function fillThread(conv) {
  const box = document.querySelector('#thread');
  if (!box) return;
  const query = chatSearch.trim();
  const rows = await store.getMessages(conv);
  threadRows = rows;
  const html = [];
  let lastDay = '';
  let matches = 0;
  for (const row of rows) {
    if (row.kind === 'media') {
      const record = await store.getMedia(row.mediaId);
      const name = record?.name ?? 'Pièce jointe';
      if (query && !name.toLowerCase().includes(query.toLowerCase())) continue;
      if (query) matches += 1;
      const day = dayKey(row.ts);
      if (day !== lastDay) {
        lastDay = day;
        html.push(`<div class="day"><span>${formatDay(row.ts)}</span></div>`);
      }
      html.push(`
        <div class="bubble ${row.dir} media" data-media="${escapeHtml(row.mediaId)}" data-dir="${row.dir}" data-id="${row.id}">
          <div class="file-slot"><div class="bar"><i style="width:0%"></i></div><span class="media-state">en cours…</span></div>
          <span class="meta">${formatTime(row.ts)}${row.dir === 'out' ? ` · ${stateLabel(row.state)}` : ''}</span>
          ${row.deleted ? '' : `<button type="button" class="bubble-menu" data-act="msg-menu" data-id="${row.id}" aria-label="Actions du message">${icon('more')}</button>`}
        </div>`);
      continue;
    }
    const view = row.deleted ? { body: 'Message supprimé', reply: null } : ((await mesh?.readMessage(row)) ?? null);
    const body = view?.body ?? 'Message chiffré';
    if (query && !body.toLowerCase().includes(query.toLowerCase())) continue;
    if (query) matches += 1;
    const day = dayKey(row.ts);
    if (day !== lastDay) {
      lastDay = day;
      html.push(`<div class="day"><span>${formatDay(row.ts)}</span></div>`);
    }
    html.push(`
      <div class="bubble ${row.dir} ${row.deleted ? 'gone' : ''}" data-id="${row.id}">
        ${view?.reply ? `<blockquote class="quoted"><strong>${escapeHtml(view.reply.alias ?? '')}</strong><span>${escapeHtml(view.reply.body ?? '')}</span></blockquote>` : ''}
        <p>${row.deleted ? 'Message supprimé' : highlight(body, query)}</p>
        <span class="meta">${formatTime(row.ts)}${row.dir === 'out' ? ` · ${stateLabel(row.state)}` : ''}</span>
        ${row.deleted ? '' : `<button type="button" class="bubble-menu" data-act="msg-menu" data-id="${row.id}" aria-label="Actions du message">${icon('more')}</button>`}
      </div>`);
  }
  // Un rendu a pu remplacer la liste pendant l'attente : on reprend l'élément vivant.
  const live = document.querySelector('#thread');
  if (!live) return;
  live.innerHTML = html.length
    ? html.join('')
    : query
      ? `<p class="empty">Aucun message ne contient « ${escapeHtml(query)} ».</p>`
      : `<p class="empty">Aucun message.<br /><span class="hint">Écris le premier : il partira de téléphone en téléphone.</span></p>`;
  live.scrollTop = live.scrollHeight;
  const count = document.querySelector('#search-count');
  if (count) count.textContent = query ? `${matches} résultat${matches > 1 ? 's' : ''}` : '';
  await hydrateMedia();
}

function stateLabel(state) {
  if (state === 'queued') return 'en attente d’un porteur';
  if (state === 'delivered') return 'remis';
  if (state === 'read') return 'lu';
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
    const caption = `<div class="file-foot"><span class="file-name">${escapeHtml(record.name)}</span><span>${media.sizeLabel(record.size)}${record.duration ? ` · ${media.durationLabel(record.duration)}` : ''}</span></div>`;
    if (record.mime.startsWith('image/')) {
      slot.innerHTML = `<img class="attach-img" src="${url}" alt="${escapeHtml(record.name)}" />${caption}`;
    } else if (record.mime.startsWith('video/')) {
      slot.innerHTML = `<video class="attach-img" src="${url}" controls playsinline></video>${caption}`;
    } else if (record.mime.startsWith('audio/')) {
      slot.innerHTML = `<div class="voice"><span class="voice-badge">${icon('mic')}</span><audio class="attach-audio" src="${url}" controls></audio></div>${caption}`;
    } else {
      slot.innerHTML = `<a class="file-card" href="${url}" download="${escapeHtml(record.name)}">
        <div class="file-row">${icon('file')}<span>${escapeHtml(record.name)}</span></div>
        <div class="file-foot"><span>${media.sizeLabel(record.size)}</span><span class="linkish">${icon('backup')} ouvrir</span></div>
      </a>`;
    }
  } catch (error) {
    slot.innerHTML = `<div class="file-card"><div class="file-row">${icon('alert')}<span>${escapeHtml(record.name)}</span></div><div class="file-foot"><span class="media-state">illisible : ${escapeHtml(String(error.message ?? error))}</span></div></div>`;
  }
}

function updateMediaUi(record) {
  void updateMediaElement(record.id, record);
}

async function confirmMedia(file, contact, meta = {}) {
  const estimate = media.estimate(file.size);
  const sheet = document.querySelector('#sheet');
  if (!sheet) return;
  const url = URL.createObjectURL(file);
  const kind = file.type.startsWith('image/')
    ? 'image'
    : file.type.startsWith('audio/')
      ? 'audio'
      : file.type.startsWith('video/')
        ? 'video'
        : 'file';
  const preview =
    kind === 'image'
      ? `<img class="attach-img preview" src="${url}" alt="${escapeHtml(file.name)}" />`
      : kind === 'audio'
        ? `<audio class="attach-audio" src="${url}" controls></audio>`
        : kind === 'video'
          ? `<video class="attach-img preview" src="${url}" controls playsinline></video>`
          : '';
  const duration = meta.duration ? ` · ${media.durationLabel(meta.duration)}` : '';
  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
    <h2>${meta.voice ? 'Envoyer cette note vocale' : 'Envoyer ce fichier'}</h2>
    ${preview}
    <div class="file-card">
      <div class="file-row">${icon(kind === 'image' ? 'photo' : kind === 'audio' ? 'mic' : kind === 'video' ? 'camera' : 'file')}<span class="file-name">${escapeHtml(file.name)}</span></div>
      <div class="file-foot"><span>${media.sizeLabel(file.size)}${duration}</span><span>${estimate.chunks} morceaux</span></div>
    </div>
    ${meta.voice ? '' : `<div class="warn">${icon('clock')}<p>Par Bluetooth, le transfert prend environ <strong>${estimate.label}</strong>. Les deux téléphones doivent rester à portée pendant l’envoi.</p></div>`}
    <button id="send-media">Envoyer maintenant</button>
    <p class="hint" id="media-msg"></p>
  `;
  sheet.showModal();
  sheet.addEventListener('close', () => URL.revokeObjectURL(url), { once: true });
  sheet.querySelector('#send-media')?.addEventListener('click', () => {
    const button = sheet.querySelector('#send-media');
    const message = sheet.querySelector('#media-msg');
    if (button) {
      button.disabled = true;
      button.textContent = 'Préparation…';
    }
    void (async () => {
      try {
        const record = await media.createOutgoing(file, contact.peerId, meta);
        sheet.close();
        await mesh.sendMedia(contact, record);
        await refreshData();
        await fillThread(contact.peerId);
        updateNetLine();
      } catch (error) {
        const reason = `Pièce jointe refusée : ${error.message ?? error}`;
        if (message) message.textContent = reason;
        else info = [reason, ...info].slice(0, 3);
        if (button) {
          button.disabled = false;
          button.textContent = 'Envoyer maintenant';
        }
      }
    })();
  });
}

// --- Aides du chat -------------------------------------------------------
function toast(text) {
  let element = document.querySelector('#toast');
  if (!element) {
    element = document.createElement('div');
    element.id = 'toast';
    element.className = 'toast';
    element.setAttribute('role', 'status');
    document.body.append(element);
  }
  element.textContent = text;
  element.classList.add('on');
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => element.classList.remove('on'), 2600);
}

const draftKey = (conv) => `bluechat:draft:${conv}`;

function storedDraft(conv) {
  try {
    return localStorage.getItem(draftKey(conv)) ?? '';
  } catch {
    return '';
  }
}

function saveDraft(conv, value) {
  try {
    if (value) localStorage.setItem(draftKey(conv), value);
    else localStorage.removeItem(draftKey(conv));
  } catch {
    // Sans stockage local, le brouillon reste seulement à l'écran.
  }
}

function netCardHtml() {
  const reachable = peers.filter((peerId) => peerId !== self.peerId);
  const waiting = outbox.length;
  if (reachable.length) {
    return `<section class="card net-card on">
      <span class="net-icon">${icon('wifi')}</span>
      <div class="conv-body"><strong>${reachable.length} téléphone${reachable.length > 1 ? 's' : ''} à portée</strong><small>${waiting ? `${waiting} message${waiting > 1 ? 's' : ''} en attente d’un porteur.` : 'Les messages partent directement.'}</small></div>
    </section>`;
  }
  return `<section class="card net-card off">
    <span class="net-icon">${icon('offline')}</span>
    <div class="conv-body"><strong>Hors ligne</strong><small>${waiting ? `${waiting} message${waiting > 1 ? 's' : ''} gardé${waiting > 1 ? 's' : ''} ici. Rien n’est perdu : ils partiront dès qu’un autre téléphone passera à portée.` : 'Aucun autre téléphone à portée. Tu peux écrire : tout reste ici.'}</small></div>
  </section>`;
}

function queueCardHtml() {
  if (!queueItems.length) return '';
  const rows = queueItems
    .slice(0, 8)
    .map((item) => {
      const alias = contacts.find((contact) => contact.peerId === item.to)?.alias ?? shortId(item.to);
      return `<div class="queue-row"><span class="queue-dot"></span><div class="conv-body"><strong>${escapeHtml(alias)}</strong><small>${formatTime(item.ts)} · ${stateLabel(item.state)}</small></div></div>`;
    })
    .join('');
  return `<section class="card">
    <div class="card-head"><h2>File d’attente</h2><span class="hint">${queueItems.length}</span></div>
    ${rows}
    <p class="hint">Ces messages restent chiffrés sur l’appareil jusqu’à leur remise.</p>
  </section>`;
}

function requestsHtml(room) {
  if (!room || room.owner !== self.peerId || !room.pending?.length) return '';
  const rows = room.pending
    .map(
      (request) => `<div class="peer">
        <span class="avatar">${escapeHtml(String(request.alias ?? '?').slice(0, 1).toUpperCase())}</span>
        <div class="peer-id"><strong>${escapeHtml(request.alias)}</strong><code>${escapeHtml(shortId(request.peerId))}</code></div>
        <div class="row-actions">
          <button class="ghost" data-act="accept-join" data-peer="${escapeHtml(request.peerId)}">${icon('check')} Entrer</button>
          <button class="ghost danger" data-act="refuse-join" data-peer="${escapeHtml(request.peerId)}" aria-label="Refuser">${icon('close')}</button>
        </div>
      </div>`,
    )
    .join('');
  return `<section class="card requests">
    <div class="card-head"><h2>Demandes d’entrée</h2><span class="hint">${room.pending.length}</span></div>
    ${rows}
  </section>`;
}

function updateNetLine() {
  const line = document.querySelector('#net-line');
  if (!line) return;
  const room = screen.room;
  const contact = screen.contact;
  const conv = currentConv();
  const online = room
    ? room.members.some((peerId) => peers.includes(peerId))
    : Boolean(contact && peers.includes(contact.peerId));
  const waiting = outbox.filter((row) => row.conv === conv).length;
  line.classList.toggle('off', !online);
  line.innerHTML = `${icon(online ? 'wifi' : 'offline')}<span>${online ? 'À portée : les messages partent directement.' : 'Hors ligne : les messages attendent un porteur.'}${waiting ? ` ${waiting} en attente.` : ''}</span>`;
}

function showReplyBar() {
  const bar = document.querySelector('#reply-bar');
  if (!bar) return;
  bar.hidden = !replyTo;
  if (!replyTo) return;
  const name = document.querySelector('#reply-name');
  const text = document.querySelector('#reply-text');
  if (name) name.textContent = replyTo.alias;
  if (text) text.textContent = replyTo.body;
}

function senderName(row) {
  if (row.dir === 'out') return self.alias;
  return contacts.find((contact) => contact.peerId === row.sender)?.alias ?? 'Contact';
}

async function openMessageMenu(row) {
  const sheet = document.querySelector('#sheet');
  if (!sheet) return;
  const view = row.kind === 'media' ? null : await mesh?.readMessage(row);
  const body = row.deleted ? '' : (view?.body ?? '');
  const label = row.kind === 'media' ? 'Pièce jointe' : body;
  const options = [];
  if (!row.deleted) options.push(`<button class="ghost" data-choice="reply">${icon('reply')} Répondre</button>`);
  if (body) options.push(`<button class="ghost" data-choice="copy">${icon('copy')} Copier</button>`);
  if (row.dir === 'out' && !row.deleted) {
    options.push(`<button class="ghost danger" data-choice="all">${icon('trash')} Supprimer pour tous</button>`);
  }
  options.push(`<button class="ghost danger" data-choice="me">${icon('trash')} Supprimer pour moi</button>`);
  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
    <h2>${row.dir === 'out' ? 'Ton message' : 'Message reçu'}</h2>
    <p class="quote-line">${escapeHtml(label.slice(0, 140) || 'Message')}</p>
    <div class="sheet-actions">${options.join('')}</div>
  `;
  sheet.showModal();
  sheet.querySelectorAll('[data-choice]').forEach((element) => {
    element.addEventListener('click', () => {
      const choice = element.dataset.choice;
      sheet.close();
      void (async () => {
        if (choice === 'reply') {
          replyTo = { id: row.id, alias: senderName(row), body: label.slice(0, 120) };
          showReplyBar();
          document.querySelector('#msg')?.focus();
          return;
        }
        if (choice === 'copy') {
          try {
            await navigator.clipboard.writeText(body);
            toast('Message copié.');
          } catch {
            toast('Copie impossible dans ce navigateur.');
          }
          return;
        }
        if (choice === 'me') {
          await store.deleteMessage(row.id);
          threadRows = threadRows.filter((candidate) => candidate.id !== row.id);
          await refreshData();
          await fillThread(currentConv());
          updateNetLine();
          toast('Message supprimé pour toi.');
          return;
        }
        if (choice === 'all') {
          try {
            await mesh.deleteForAll(screen.contact ?? null, row);
            await refreshData();
            await fillThread(currentConv());
            updateNetLine();
            toast('Message supprimé pour tous.');
          } catch (error) {
            toast(`Suppression impossible : ${error.message ?? error}`);
          }
        }
      })();
    });
  });
}

function openAttach() {
  if (!screen.contact) {
    toast('Les pièces jointes passent par une discussion privée.');
    return;
  }
  const sheet = document.querySelector('#sheet');
  if (!sheet) return;
  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost icon" aria-label="Fermer">${icon('close')}</button></form>
    <h2>Joindre</h2>
    <div class="attach-grid">
      <button class="ghost" data-pick="photo">${icon('photo')}<span>Photo</span></button>
      <button class="ghost" data-pick="camera">${icon('camera')}<span>Caméra</span></button>
      <button class="ghost" data-pick="file">${icon('file')}<span>Fichier</span></button>
    </div>
    <p class="hint">Choisis d’abord : tu vois un aperçu avant l’envoi. Le fichier est chiffré ici.</p>
  `;
  sheet.showModal();
  sheet.querySelectorAll('[data-pick]').forEach((element) => {
    element.addEventListener('click', () => {
      const pick = element.dataset.pick;
      sheet.close();
      if (pick === 'camera') {
        document.querySelector('#camera')?.click();
        return;
      }
      const input = document.querySelector('#file');
      if (!input) return;
      input.accept = pick === 'photo' ? 'image/*' : '';
      input.click();
    });
  });
}

const clockLabel = (seconds) => `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;

async function startRecording() {
  if (recorder) return;
  if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder !== 'function') {
    toast('Ce navigateur ne sait pas enregistrer une note vocale.');
    return;
  }
  try {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
    const chunks = [];
    const rec = new MediaRecorder(stream);
    recorder = { rec, stream, chunks, started: Date.now(), cancelled: false };
    rec.ondataavailable = (event) => {
      if (event.data && event.data.size) chunks.push(event.data);
    };
    rec.onstop = () => void stopRecording();
    rec.start();
    const bar = document.querySelector('#rec-bar');
    const composer = document.querySelector('#composer');
    if (bar) bar.hidden = false;
    if (composer) composer.classList.add('recording');
    recTimer = window.setInterval(() => {
      const element = document.querySelector('#rec-time');
      if (element && recorder) element.textContent = clockLabel(Math.round((Date.now() - recorder.started) / 1000));
    }, 500);
  } catch (error) {
    toast(`Micro indisponible : ${error.message ?? error}`);
  }
}

async function stopRecording() {
  const current = recorder;
  if (!current) return;
  recorder = null;
  if (recTimer !== undefined) window.clearInterval(recTimer);
  recTimer = undefined;
  const bar = document.querySelector('#rec-bar');
  const composer = document.querySelector('#composer');
  if (bar) bar.hidden = true;
  if (composer) composer.classList.remove('recording');
  current.stream.getTracks().forEach((track) => track.stop());
  if (current.cancelled) return;
  const duration = Math.max(1, Math.round((Date.now() - current.started) / 1000));
  if (!current.chunks.length) {
    toast('Note vocale vide : rien n’a été envoyé.');
    return;
  }
  const type = current.rec.mimeType || 'audio/webm';
  const extension = type.includes('ogg') ? 'ogg' : type.includes('mp4') ? 'm4a' : 'webm';
  const stamp = new Date().toISOString().slice(11, 19).replace(/:/g, '');
  const file = new File(current.chunks, `note-vocale-${stamp}.${extension}`, { type });
  const contact = screen.contact;
  if (!contact) {
    toast('Les notes vocales passent par une discussion privée.');
    return;
  }
  await confirmMedia(file, contact, { duration, voice: true });
}

function cancelRecording() {
  if (!recorder) return;
  recorder.cancelled = true;
  try {
    recorder.rec.stop();
  } catch {
    void stopRecording();
  }
}

const VISIBILITY = {
  visible: {
    label: 'Visible',
    icon: 'visibility',
    hint: 'Ton pseudo part avec tes invitations et tes salons. Tes contacts te reconnaissent.',
  },
  invisible: {
    label: 'Invisible',
    icon: 'visibilityOff',
    hint: 'Les liens et les salons portent le nom « Contact Bluechat ». Tu restes joignable, sans donner ton pseudo.',
  },
  anonyme: {
    label: 'Anonyme',
    icon: 'profile',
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
              <span class="choice-icon">${icon(entry.icon)}</span>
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
        <button class="ghost" data-act="change-code">${icon('lock')} Changer le code d’accès</button>
        <button class="ghost" data-act="passkey">${icon('shield')} ${settings.passkey ? 'Empreinte activée' : 'Ajouter l’empreinte du téléphone'}</button>
        ${settings.passkey ? '<button class="ghost" data-act="drop-passkey">Retirer l’empreinte</button>' : ''}
        <button class="ghost" data-act="lock">${icon('lock')} Verrouiller maintenant</button>
        <p class="hint" id="settings-msg"></p>
      </section>

      <section class="card">
        <div class="card-head"><h2>Sauvegarde</h2></div>
        <p class="hint" id="backup-state">${settings.backup ? 'Un fichier de secours a déjà été créé. Tu peux en refaire un à tout moment.' : 'Aucune sauvegarde : si tu effaces les données, ton identité est perdue.'}</p>
        <button class="ghost" data-act="backup-now">${icon('backup')} Créer un fichier de secours</button>
        <button class="ghost" data-act="restore-now">${icon('restore')} Restaurer une sauvegarde</button>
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
            <label class="ghost-label" for="photo">${icon('photo')} Changer la photo</label>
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
