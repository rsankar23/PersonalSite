library;
// Résumé PDF download. The file lives in `web/` and is served next to the site.
//
// On the web the browser is asked to save the file (same-origin `download` attribute); other
// platforms open the public URL instead.
export 'resume_download_stub.dart'
    if (dart.library.js_interop) 'resume_download_web.dart';
