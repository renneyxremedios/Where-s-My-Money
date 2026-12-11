const iosWeb = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
if (iosWeb) {
  // Keep WebKit from rubber-banding the entire Flutter view on a swipe.
  document.addEventListener('touchmove', event => {
    if (!event.cancelable || event.touches.length !== 1) return;
    const path = event.composedPath();
    const editing = path.some(element => element instanceof HTMLElement &&
      (element.isContentEditable || element.matches('input, textarea, select')));
    if (!editing && path.some(element => element.localName === 'flutter-view')) {
      event.preventDefault();
    }
  }, { passive: false });
}

if ('serviceWorker' in navigator && window.isSecureContext) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('offline-worker.js', { updateViaCache: 'none' }).catch(() => {});
  });
}
