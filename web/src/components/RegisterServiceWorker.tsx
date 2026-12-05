'use client';

import { useEffect, useState } from 'react';

/** Registers /sw.js once the page has loaded. Production builds only, so dev hot reload is not cached. */
export function RegisterServiceWorker() {
  const [updateReady, setUpdateReady] = useState(false);
  const [registration, setRegistration] = useState<ServiceWorkerRegistration | null>(null);

  useEffect(() => {
    if (process.env.NODE_ENV !== 'production' || !('serviceWorker' in navigator)) return;
    let activeRegistration: ServiceWorkerRegistration | null = null;
    let updateListener: (() => void) | null = null;
    const register = () => {
      void navigator.serviceWorker
        .register('/sw.js', { scope: '/' })
        .then((current) => {
          activeRegistration = current;
          setRegistration(current);
          if (current.waiting && navigator.serviceWorker.controller) setUpdateReady(true);
          updateListener = () => {
            current.installing?.addEventListener('statechange', () => {
              if (current.waiting && navigator.serviceWorker.controller) setUpdateReady(true);
            });
          };
          current.addEventListener('updatefound', updateListener);
        })
        .catch(() => {
          // Not fatal: the app works without offline support.
        });
    };
    const checkForUpdates = window.setInterval(
      () => void activeRegistration?.update(),
      60 * 60 * 1000,
    );
    if (document.readyState === 'complete') register();
    else window.addEventListener('load', register, { once: true });
    return () => {
      window.clearInterval(checkForUpdates);
      window.removeEventListener('load', register);
      if (activeRegistration && updateListener)
        activeRegistration.removeEventListener('updatefound', updateListener);
    };
  }, []);

  if (!updateReady) return null;
  return (
    <div className="app-update-banner" role="status">
      <span>A new version is ready</span>
      <button
        type="button"
        className="btn btn-secondary"
        onClick={() => {
          const waiting = registration?.waiting;
          if (!waiting) return;
          navigator.serviceWorker.addEventListener(
            'controllerchange',
            () => window.location.reload(),
            {
              once: true,
            },
          );
          waiting.postMessage({ type: 'SKIP_WAITING' });
        }}
      >
        Reload
      </button>
    </div>
  );
}
