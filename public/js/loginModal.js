//! UWAGA Funkcja showLoginModal() nie jest w pełni ukończona, jest ona tylkowizualnym wyglądem.

/**
 * showLoginModal()
 * Wyświetla okienko logowania (username + password).
 * Zwraca Promise<{username, password}> po submicie,
 * albo Promise<null> jeśli użytkownik anuluje / zamknie okno.
 */

function showLoginModal() {
  return new Promise((resolve) => {
    const overlay = document.createElement('div');
    overlay.className = 'banana-login-overlay';

    overlay.innerHTML = `
      <div class="banana-login-modal" role="dialog" aria-modal="true" aria-labelledby="banana-login-title">
        <button type="button" class="banana-login-close" aria-label="Zamknij">&times;</button>

        <h2 id="banana-login-title" class="banana-login-title">Logowanie</h2>
        <p class="banana-login-sub">// AUTHENTICATION REQUIRED</p>

        <form class="banana-login-form" novalidate>
          <div class="banana-login-field">
            <label for="banana-login-username">Username</label>
            <input type="text" id="banana-login-username" autocomplete="username" required>
          </div>

          <div class="banana-login-field">
            <label for="banana-login-password">Password</label>
            <input type="password" id="banana-login-password" autocomplete="current-password" required>
          </div>

          <p class="banana-login-error" hidden></p>

          <button type="submit" class="banana-login-submit">Zaloguj</button>
        </form>
      </div>
    `;

    document.body.appendChild(overlay);
    document.body.style.overflow = 'hidden'; // blokada scrolla pod modalem

    const modal = overlay.querySelector('.banana-login-modal');
    const form = overlay.querySelector('.banana-login-form');
    const usernameInput = overlay.querySelector('#banana-login-username');
    const passwordInput = overlay.querySelector('#banana-login-password');
    const errorEl = overlay.querySelector('.banana-login-error');
    const closeBtn = overlay.querySelector('.banana-login-close');

    // autofocus po animacji wejścia
    requestAnimationFrame(() => usernameInput.focus());

    function close(result) {
      overlay.classList.add('banana-login-overlay--closing');
      document.body.style.overflow = '';
      overlay.addEventListener('animationend', () => overlay.remove(), { once: true });
      resolve(result);
    }

    modal.showError = (message) => {
      errorEl.textContent = message;
      errorEl.hidden = false;
      modal.classList.add('banana-login-modal--shake');
      setTimeout(() => modal.classList.remove('banana-login-modal--shake'), 400);
    };

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      errorEl.hidden = true;
      resolve({
        username: usernameInput.value.trim(),
        password: passwordInput.value,
      });
      // uwaga: modal NIE zamyka się sam po submicie —
      // decydujesz kiedy go zamknąć (np. po weryfikacji danych),
      // wywołując closeLoginModal() poniżej.
      overlay.dataset.state = 'submitted';
    });

    closeBtn.addEventListener('click', () => close(null));

    overlay.addEventListener('click', (e) => {
      if (e.target === overlay) close(null);
    });

    document.addEventListener('keydown', function escHandler(e) {
      if (e.key === 'Escape') {
        close(null);
        document.removeEventListener('keydown', escHandler);
      }
    });

    // udostępniamy referencję do ręcznego zamknięcia z zewnątrz
    showLoginModal._activeOverlay = overlay;
    showLoginModal._activeModal = modal;
  });
}

/**
 * closeLoginModal()
 * Zamyka aktualnie otwarte okno logowania (np. po udanej weryfikacji).
 */
function closeLoginModal() {
  const overlay = showLoginModal._activeOverlay;
  if (!overlay) return;
  document.body.style.overflow = '';
  overlay.classList.add('banana-login-overlay--closing');
  overlay.addEventListener('animationend', () => overlay.remove(), { once: true });
}

/**
 * loginModalError(message)
 * Pokazuje komunikat błędu w aktualnie otwartym oknie (np. "Błędne dane").
 */
function loginModalError(message) {
  const modal = showLoginModal._activeModal;
  if (modal && modal.showError) modal.showError(message);
}