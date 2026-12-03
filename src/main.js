const { app, components, BrowserWindow, Menu, shell, session } = require('electron');
const fs = require('fs');
const path = require('path');

const HOME_URL = 'https://www.netflix.com/browse';
const CDM_WAIT_MS = 15000;
// DRM and the player's fullscreen button are the only permissions playback needs.
const ALLOWED_PERMISSIONS = new Set(['mediaKeySystem', 'fullscreen']);

app.setName('Netflix');

let win = null;

function isNetflix(raw) {
  try {
    const { protocol, hostname } = new URL(raw);
    return protocol === 'https:' && (hostname === 'netflix.com' || hostname.endsWith('.netflix.com'));
  } catch {
    return false;
  }
}

// Only web links leave the app; file:, smb: and custom schemes are dropped.
function openOutside(url) {
  if (/^https?:\/\//i.test(url)) shell.openExternal(url);
}

function cleanUserAgent() {
  return app.userAgentFallback
    .replace(/\s*\b(?:netflix-desktop|Netflix|Electron)\/[\w.+-]+/gi, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

// A one-line page in the window itself: the app has no address bar or reload button.
function showMessage(text, retry) {
  const link = retry ? `<p><a href="${HOME_URL}" style="color:#e50914">Retry</a></p>` : '';
  const html = `<body style="background:#000;color:#ddd;font:16px sans-serif;display:grid;place-content:center;height:90vh;text-align:center"><p>${text}</p>${link}</body>`;
  win.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(html)}`).catch(() => {});
}

function createWindow() {
  win = new BrowserWindow({
    width: 1440,
    height: 900,
    minWidth: 800,
    minHeight: 500,
    backgroundColor: '#000000',
    autoHideMenuBar: true,
    title: 'Netflix',
    icon: fs.existsSync(path.join(__dirname, 'icon.png'))
      ? path.join(__dirname, 'icon.png')
      : undefined,
  });

  const ua = cleanUserAgent();
  win.webContents.setUserAgent(ua);
  session.defaultSession.setUserAgent(ua);

  win.webContents.setWindowOpenHandler(({ url }) => {
    if (isNetflix(url)) return { action: 'allow' };
    openOutside(url);
    return { action: 'deny' };
  });

  // Keep the main frame on Netflix; anything else goes to the system browser.
  win.webContents.on('will-navigate', (event, url) => {
    if (isNetflix(url)) return;
    event.preventDefault();
    openOutside(url);
  });

  win.webContents.on('did-fail-load', (_event, code, description, _url, isMainFrame) => {
    if (!isMainFrame || code === -3) return; // -3 is ERR_ABORTED: a redirect or a newer navigation
    showMessage(`Netflix could not be loaded (${description || code}).`, true);
  });

  win.on('closed', () => { win = null; });
}

if (!app.requestSingleInstanceLock()) {
  // quit() is asynchronous: nothing below may run in the losing process.
  app.quit();
} else {
  app.on('second-instance', () => {
    if (win) {
      if (win.isMinimized()) win.restore();
      win.show();
      win.focus();
    }
  });

  app.whenReady().then(async () => {
    Menu.setApplicationMenu(null);

    session.defaultSession.setPermissionRequestHandler((wc, permission, callback, details) => {
      const origin = (details && details.requestingUrl) || wc.getURL();
      callback(ALLOWED_PERMISSIONS.has(permission) && isNetflix(origin));
    });

    createWindow();
    showMessage('Getting the Widevine DRM module ready...');

    // wvcus builds install the Widevine CDM through the component updater. Wait for it
    // before the player loads, but never longer than CDM_WAIT_MS.
    await Promise.race([
      components
        .whenReady()
        .then((comps) => console.error('widevine ready', JSON.stringify(comps)))
        .catch((e) => console.error('widevine error', e && e.message)),
      new Promise((resolve) => setTimeout(resolve, CDM_WAIT_MS)),
    ]);

    // Load failures are shown by did-fail-load; the catch only avoids an unhandled rejection.
    if (win) win.loadURL(HOME_URL).catch(() => {});
  });

  app.on('window-all-closed', () => app.quit());
}

module.exports = { isNetflix }; // for test/main.test.js
