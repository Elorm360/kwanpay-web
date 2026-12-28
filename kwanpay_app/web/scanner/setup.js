// Use our own copy of the QR reader instead of fetching it from a CDN.
ZXingWASM.prepareZXingModule({
  overrides: { locateFile: (file) => new URL('scanner/' + file, document.baseURI).href },
});
