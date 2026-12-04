import QRCode from 'qrcode';
import { b64u, createIdentity, fromB64u, peerIdFromDhPub, textOf, utf8 } from '../core/crypto';
import { Mesh } from '../core/mesh';
import { createTransport } from '../core/transport';
import * as store from '../core/store';

type Screen = { name: 'home' } | { name: 'chat'; peerId: string };

const INVITE_PREFIX = 'blc1.';

let self: store.SelfRow | null = null;
let mesh: Mesh | null = null;
let contacts: store.ContactRow[] = [];
let peers: string[] = [];
let info: string[] = [];
let screen: Screen = { name: 'home' };
let draft = '';
let transportLabel = 'initialisation…';
let sending = false;

function host(): HTMLDivElement {
  const root = document.querySelector<HTMLDivElement>('#app');
  if (!root) throw new Error('#app introuvable');
  return root;
}

const escapeHtml = (value: string): string =>
  value.replace(/[&<>"']/g, (character) => {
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

const shortId = (peerId: string): string =>
  (peerId.match(/.{1,4}/g) ?? [peerId]).join(' ').toUpperCase();

const formatTime = (ts: number): string =>
  new Date(ts).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });

const stateLabel = (state: store.MessageState): string => {
  if (state === 'delivered') return 'remis';
  if (state === 'received') return 'reçu';
  if (state === 'sending') return 'envoi…';
  return 'en attente';
};

const inviteCode = (row: store.SelfRow): string =>
  INVITE_PREFIX +
  b64u(
    utf8(
      JSON.stringify({
        v: 1,
        a: row.alias,
        x: b64u(row.dhPub),
        e: b64u(row.signPub),
      }),
    ),
  );

export async function boot(): Promise<void> {
  const stored = await store.getSelf();
  if (stored) {
    self = stored;
    await startMesh();
  }
  render();
}

async function startMesh(): Promise<void> {
  if (!self) return;
  contacts = await store.listContacts();
  const transport = createTransport({ peerId: self.peerId, alias: self.alias });
  transportLabel = transport.label;
  mesh = new Mesh(self, transport);
  mesh.events = {
    onPeers: (list) => {
      peers = list;
      render();
    },
    onMessage: () => {
      render();
    },
    onInfo: (line) => {
      info = [line, ...info].slice(0, 3);
      render();
    },
  };
  await mesh.start();
}

function render(): void {
  if (!self) {
    renderOnboarding();
    return;
  }
  if (screen.name === 'chat') renderChat(screen.peerId);
  else renderHome();
}

function renderOnboarding(): void {
  host().innerHTML = `
    <main class="onboarding">
      <div class="logo" aria-hidden="true">
        <svg viewBox="0 0 48 48" role="presentation">
          <path d="M24 5v38" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" opacity=".55" />
          <path d="M24 10l10 8-10 8-10-8z" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
          <path d="M24 26l10 8-10 8-10-8z" fill="currentColor" fill-opacity=".18" stroke="currentColor" stroke-width="2.4" stroke-linejoin="round" />
        </svg>
      </div>
      <h1>Blue<span>chat</span></h1>
      <p class="lede">Discuter sans internet. Chaque téléphone relaie, tout est chiffré de bout en bout.</p>
      <form id="create" class="stack">
        <label for="alias">Nom affiché</label>
        <input id="alias" name="alias" maxlength="24" placeholder="Ex. Exaucé" autocomplete="nickname" required />
        <button type="submit">Créer mon identité</button>
      </form>
      <p class="fine">Les clés privées sont générées ici et ne sortent jamais de l'appareil.</p>
    </main>
  `;

  host()
    .querySelector<HTMLFormElement>('#create')
    ?.addEventListener('submit', (event) => {
      event.preventDefault();
      const form = event.currentTarget as HTMLFormElement;
      const alias = String(new FormData(form).get('alias') ?? '').trim();
      if (!alias) return;
      void (async () => {
        const identity = await createIdentity();
        const row: store.SelfRow = { id: 'self', alias: alias.slice(0, 24), ...identity };
        await store.putSelf(row);
        self = row;
        await startMesh();
        render();
      })();
    });
}

function renderHome(): void {
  const row = self;
  if (!row) return;
  const known = new Map(contacts.map((contact) => [contact.peerId, contact]));
  const reachable = peers.filter((peerId) => peerId !== row.peerId);

  const logHtml = info.length
    ? `<ul class="log">${info.map((line) => `<li>${escapeHtml(line)}</li>`).join('')}</ul>`
    : '';

  const reachableHtml = reachable.length
    ? reachable
        .map((peerId) => {
          const contact = known.get(peerId);
          return `
            <div class="peer">
              <div class="peer-id">
                <strong>${escapeHtml(contact?.alias ?? 'Appareil inconnu')}</strong>
                <code>${escapeHtml(shortId(peerId))}</code>
              </div>
              ${
                contact
                  ? `<button class="ghost" data-open="${peerId}">Ouvrir</button>`
                  : '<span class="hint">ajoute son code</span>'
              }
            </div>`;
        })
        .join('')
    : `<p class="empty">Personne à portée pour l'instant.<br /><span class="hint">Les messages attendent dans la file et partiront dès qu'un relais passe.</span></p>`;

  const conversationsHtml = contacts.length
    ? contacts
        .map((contact) => {
          const online = peers.includes(contact.peerId);
          return `
            <button class="conv" data-open="${contact.peerId}">
              <span class="avatar">${escapeHtml(contact.alias.slice(0, 1).toUpperCase())}</span>
              <span class="conv-body">
                <strong>${escapeHtml(contact.alias)}</strong>
                <small>${online ? 'à portée' : 'hors de portée'}</small>
              </span>
              <span class="dot ${online ? 'on' : ''}"></span>
            </button>`;
        })
        .join('')
    : `<p class="empty">Aucune conversation.<br /><span class="hint">Échange une invitation pour en ouvrir une.</span></p>`;

  host().innerHTML = `
    <header class="top">
      <div class="brand">Blue<span>chat</span></div>
      <div class="top-actions">
        <span class="pill ${reachable.length ? 'on' : ''}">${reachable.length} à portée</span>
        <button id="my-code" class="ghost">Mon code</button>
      </div>
    </header>
    <main class="home">
      ${logHtml}
      <section class="card">
        <div class="card-head">
          <h2>À portée</h2>
          <span class="hint">${escapeHtml(transportLabel)}</span>
        </div>
        ${reachableHtml}
      </section>
      <section class="card">
        <div class="card-head"><h2>Conversations</h2></div>
        ${conversationsHtml}
      </section>
      <section class="card">
        <div class="card-head"><h2>Ajouter par invitation</h2></div>
        <form id="add-form" class="stack">
          <textarea id="invite" rows="3" placeholder="blc1.…" spellcheck="false"></textarea>
          <button type="submit">Ajouter le contact</button>
        </form>
        <p class="hint">L'invitation circule de main à main : elle ne passe par aucun serveur.</p>
      </section>
      <footer class="foot">
        <code>${escapeHtml(shortId(row.peerId))}</code>
        <span class="hint">ton identifiant public</span>
      </footer>
    </main>
    <dialog id="sheet"></dialog>
  `;

  const root = host();
  root.querySelector('#my-code')?.addEventListener('click', () => {
    void showCode();
  });
  root.querySelector<HTMLFormElement>('#add-form')?.addEventListener('submit', (event) => {
    event.preventDefault();
    const form = event.currentTarget as HTMLFormElement;
    const code = String(new FormData(form).get('invite') ?? '');
    void addFromInvite(code).finally(() => {
      form.reset();
    });
  });
  root.querySelectorAll<HTMLElement>('[data-open]').forEach((element) => {
    element.addEventListener('click', () => openChat(element.dataset['open'] ?? ''));
  });
}

function openChat(peerId: string): void {
  if (!peerId) return;
  if (!contacts.some((contact) => contact.peerId === peerId)) return;
  screen = { name: 'chat', peerId };
  draft = '';
  render();
}

function renderChat(peerId: string): void {
  const contact = contacts.find((candidate) => candidate.peerId === peerId);
  const online = peers.includes(peerId);
  const alias = contact?.alias ?? shortId(peerId);

  host().innerHTML = `
    <header class="top chat-top">
      <button id="back" class="ghost icon" aria-label="Retour">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
      </button>
      <div class="who">
        <strong>${escapeHtml(alias)}</strong>
        <span class="status ${online ? 'on' : ''}"><span class="dot ${online ? 'on' : ''}"></span>${online ? 'à portée' : 'hors de portée'}</span>
      </div>
      <button id="chat-code" class="ghost icon" aria-label="Code d'invitation">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h2v2h-2zM18 14h2v2h-2zM14 18h2v2h-2zM18 18h2v2h-2z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/></svg>
      </button>
    </header>
    <main class="chat">
      <div id="thread" class="thread"><p class="empty">Chargement…</p></div>
      <form id="composer" class="composer">
        <input id="msg" placeholder="Message chiffré…" autocomplete="off" maxlength="2000" value="${escapeHtml(draft)}" />
        <button type="submit" aria-label="Envoyer">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12l16-7-5 7 5 7z" fill="currentColor"/></svg>
        </button>
      </form>
    </main>
    <dialog id="sheet"></dialog>
  `;

  const root = host();
  root.querySelector('#back')?.addEventListener('click', () => {
    screen = { name: 'home' };
    draft = '';
    render();
  });
  root.querySelector('#chat-code')?.addEventListener('click', () => {
    void showCode();
  });

  const input = root.querySelector<HTMLInputElement>('#msg');
  input?.addEventListener('input', () => {
    draft = input.value;
  });

  root.querySelector<HTMLFormElement>('#composer')?.addEventListener('submit', (event) => {
    event.preventDefault();
    const current = root.querySelector<HTMLInputElement>('#msg');
    const body = current?.value.trim() ?? '';
    if (!body || !mesh || !contact || sending) return;
    sending = true;
    draft = '';
    if (current) current.value = '';
    void mesh
      .sendText(contact, body)
      .catch((error: unknown) => {
        info = [`Envoi impossible : ${String(error)}`, ...info].slice(0, 3);
      })
      .finally(() => {
        sending = false;
        void fillThread(peerId);
        render();
      });
  });

  void fillThread(peerId);
}

async function fillThread(conv: string): Promise<void> {
  const box = document.querySelector<HTMLDivElement>('#thread');
  if (!box) return;
  const rows = await store.getMessages(conv);
  const bubbles = await Promise.all(
    rows.map(async (message) => {
      const body = (await mesh?.readText(message)) ?? '';
      return `
        <div class="bubble ${message.dir}" data-id="${message.id}">
          <p>${escapeHtml(body || '—')}</p>
          <span class="meta">${formatTime(message.ts)}${
            message.dir === 'out' ? ` · ${stateLabel(message.state)}` : ''
          }</span>
        </div>`;
    }),
  );
  if (!document.body.contains(box)) return;
  box.innerHTML = bubbles.length
    ? bubbles.join('')
    : `<p class="empty">Aucun message.<br /><span class="hint">Écris le premier : il partira en Bluetooth, de téléphone en téléphone.</span></p>`;
  box.scrollTop = box.scrollHeight;
}

async function showCode(): Promise<void> {
  if (!self) return;
  const sheet = document.querySelector<HTMLDialogElement>('#sheet');
  if (!sheet) return;
  const code = inviteCode(self);
  const image = await QRCode.toDataURL(code, {
    margin: 1,
    width: 260,
    errorCorrectionLevel: 'M',
    color: { dark: '#0b1220', light: '#ffffff' },
  });

  sheet.innerHTML = `
    <form method="dialog" class="sheet-close"><button class="ghost">Fermer</button></form>
    <h2>Mon invitation</h2>
    <img class="qr" src="${image}" alt="QR de mon invitation Bluechat" />
    <textarea id="invite-code" rows="3" readonly spellcheck="false">${escapeHtml(code)}</textarea>
    <button id="copy-code">Copier le code</button>
    <p class="hint">Fais scanner ce QR par la personne à ajouter. Rien ne passe par internet.</p>
  `;
  sheet.showModal();

  sheet.querySelector('#copy-code')?.addEventListener('click', () => {
    void navigator.clipboard.writeText(code).then(() => {
      const button = sheet.querySelector<HTMLButtonElement>('#copy-code');
      if (button) button.textContent = 'Copié';
      window.setTimeout(() => {
        if (button) button.textContent = 'Copier le code';
      }, 1600);
    });
  });
}

async function addFromInvite(raw: string): Promise<void> {
  if (!self) return;
  const code = raw.trim();
  if (!code) return;

  try {
    if (!code.startsWith(INVITE_PREFIX)) throw new Error('le code doit commencer par blc1.');
    const payloadJson = textOf(fromB64u(code.slice(INVITE_PREFIX.length)));
    const payload = JSON.parse(payloadJson) as { a?: unknown; x?: unknown; e?: unknown };
    if (typeof payload.x !== 'string' || typeof payload.e !== 'string') {
      throw new Error('invitation incomplète');
    }
    const dhPub = fromB64u(payload.x);
    const signPub = fromB64u(payload.e);
    if (dhPub.length !== 32 || signPub.length !== 32) throw new Error('clés invalides');

    const peerId = await peerIdFromDhPub(dhPub);
    if (peerId === self.peerId) throw new Error("c'est ta propre invitation");
    if (contacts.some((contact) => contact.peerId === peerId)) {
      throw new Error('ce contact est déjà enregistré');
    }

    const alias = String(payload.a ?? '').trim().slice(0, 24) || peerId.slice(0, 6).toUpperCase();
    await store.putContact({ peerId, alias, dhPub, signPub, at: Date.now() });
    contacts = await store.listContacts();
    info = [`${alias} ajouté`, ...info].slice(0, 3);
    render();
  } catch (error) {
    info = [`Invitation refusée : ${(error as Error).message}`, ...info].slice(0, 3);
    render();
  }
}
