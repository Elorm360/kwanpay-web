// Shown while the app downloads, which can take a while the first time.
const loading = document.getElementById('loading');
const slow = setTimeout(() => {
  loading.querySelector('p').textContent = 'Still opening. A slow connection can take a minute…';
}, 12000);
window.addEventListener('flutter-first-frame', () => {
  clearTimeout(slow);
  loading.remove();
}, { once: true });
