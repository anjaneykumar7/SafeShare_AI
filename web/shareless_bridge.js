// ShareLess browser bridge.
//
// * OCR: Tesseract.js (WebAssembly) runs inside this page. The document image
//   is never uploaded; only the OCR engine files are fetched once (from
//   ./ocr/ when self-hosted via tool/setup_web_ocr.sh, otherwise from the
//   jsDelivr CDN).
// * On-device AI: Chrome's built-in Prompt API (Gemini Nano) when available.
(function () {
  'use strict';

  var TESSERACT_VERSION = '5.1.1';
  var CDN = 'https://cdn.jsdelivr.net/npm/tesseract.js@' + TESSERACT_VERSION + '/dist/';
  var workerPromise = null;
  var ocrSource = '';

  function loadScript(src) {
    return new Promise(function (resolve, reject) {
      var s = document.createElement('script');
      s.src = src;
      s.async = true;
      s.onload = resolve;
      s.onerror = function () { reject(new Error('Could not load ' + src)); };
      document.head.appendChild(s);
    });
  }

  async function localOcrAvailable() {
    try {
      var r = await fetch('ocr/tesseract.min.js', { method: 'HEAD', cache: 'no-store' });
      return r.ok;
    } catch (e) {
      return false;
    }
  }

  async function getWorker() {
    if (workerPromise) return workerPromise;
    workerPromise = (async function () {
      var cfg = window.SHARELESS_OCR || {};
      var local = cfg.forceCdn ? false : await localOcrAvailable();
      var options = { logger: function () {} };
      if (local) {
        var base = new URL('ocr/', document.baseURI).href;
        await loadScript(base + 'tesseract.min.js');
        options.workerPath = base + 'worker.min.js';
        options.corePath = base + 'core';
        options.langPath = base + 'lang';
        options.workerBlobURL = false;
        ocrSource = 'self-hosted engine';
      } else {
        await loadScript(cfg.script || CDN + 'tesseract.min.js');
        if (cfg.workerPath) options.workerPath = cfg.workerPath;
        if (cfg.corePath) options.corePath = cfg.corePath;
        if (cfg.langPath) options.langPath = cfg.langPath;
        ocrSource = 'engine files from CDN';
      }
      if (!window.Tesseract) throw new Error('Tesseract.js failed to load');
      // OEM 1 = LSTM only.
      return window.Tesseract.createWorker('eng', 1, options);
    })();
    workerPromise.catch(function () { workerPromise = null; });
    return workerPromise;
  }

  function collectWords(data) {
    var out = [];
    var lineIndex = 0;
    function pushLine(line) {
      (line.words || []).forEach(function (w) {
        if (!w || !w.bbox) return;
        out.push({ t: w.text, c: w.confidence, l: lineIndex,
          x0: w.bbox.x0, y0: w.bbox.y0, x1: w.bbox.x1, y1: w.bbox.y1 });
      });
      lineIndex++;
    }
    if (data.lines && data.lines.length) {
      data.lines.forEach(pushLine);
    } else if (data.blocks) {
      data.blocks.forEach(function (b) {
        (b.paragraphs || []).forEach(function (p) { (p.lines || []).forEach(pushLine); });
      });
    }
    return out;
  }

  // True when word b mostly lies on a word already in the list.
  function covered(list, b) {
    var area = Math.max(1, (b.x1 - b.x0) * (b.y1 - b.y0));
    return list.some(function (a) {
      var w = Math.min(a.x1, b.x1) - Math.max(a.x0, b.x0);
      var h = Math.min(a.y1, b.y1) - Math.max(a.y0, b.y0);
      return w > 0 && h > 0 && w * h > 0.3 * area;
    });
  }

  // Adds words from a second pass that the first pass did not find, as new
  // lines (keeping the second pass's line grouping).
  function mergeMissing(base, extra) {
    var next = base.reduce(function (m, w) { return Math.max(m, w.l); }, -1) + 1;
    var lineMap = {};
    var added = [];
    extra.forEach(function (w) {
      if (!w.t || !/[A-Za-z0-9]/.test(w.t) || w.c < 60 || covered(base, w)) return;
      if (!(w.l in lineMap)) lineMap[w.l] = next++;
      added.push({ t: w.t, c: w.c, l: lineMap[w.l], x0: w.x0, y0: w.y0, x1: w.x1, y1: w.y1 });
    });
    return base.concat(added);
  }

  async function ocr(pngBytes) {
    try {
      var worker = await getWorker();
      var blob = new Blob([pngBytes], { type: 'image/png' });
      await worker.setParameters({ tessedit_pageseg_mode: '6' });
      var res = await worker.recognize(blob, {}, { blocks: true, text: true });
      var words = collectWords(res.data || {});
      // Automatic page layout skips some large or isolated text, such as the
      // big Aadhaar number on an e-Aadhaar letter. A sparse-text pass finds
      // it; only words the first pass missed are added.
      try {
        await worker.setParameters({ tessedit_pageseg_mode: '11' });
        var sparse = await worker.recognize(blob, {}, { blocks: true, text: true });
        words = mergeMissing(words, collectWords(sparse.data || {}));
      } catch (e) {
        /* keep the first pass */
      } finally {
        try { await worker.setParameters({ tessedit_pageseg_mode: '6' }); } catch (e) { /* ignore */ }
      }
      return JSON.stringify({ words: words });
    } catch (e) {
      return JSON.stringify({ error: String(e && e.message ? e.message : e) });
    }
  }

  function languageModel() {
    if (typeof self.LanguageModel !== 'undefined') return self.LanguageModel;
    return null;
  }

  async function aiAvailability() {
    var LM = languageModel();
    if (!LM) return JSON.stringify({ status: 'unsupported' });
    try {
      var a = await LM.availability();
      if (a === 'readily') a = 'available';
      return JSON.stringify({ status: String(a) });
    } catch (e) {
      return JSON.stringify({ status: 'error', reason: String(e) });
    }
  }

  // All inference goes through Firebase AI Logic. The Firebase JS SDK's
  // hybrid mode runs the request on Chrome's Gemini Nano; ONLY_ON_DEVICE
  // means the original document never leaves the browser. The SDK version
  // matches the one FlutterFire loads, so getApp() returns the app that
  // Firebase.initializeApp created in Dart.
  var FIREBASE_JS = 'https://www.gstatic.com/firebasejs/13.3.0/';
  var onDeviceModel = null;

  async function firebaseOnDeviceModel() {
    if (onDeviceModel) return onDeviceModel;
    var appMod = await import(FIREBASE_JS + 'firebase-app.js');
    var aiMod = await import(FIREBASE_JS + 'firebase-ai.js');
    var ai = aiMod.getAI(appMod.getApp(), { backend: new aiMod.GoogleAIBackend() });
    onDeviceModel = aiMod.getGenerativeModel(ai, {
      mode: aiMod.InferenceMode.ONLY_ON_DEVICE,
      inCloudParams: { model: 'gemini-3.5-flash-lite' },
    });
    return onDeviceModel;
  }

  async function aiPrompt(instructions, prompt) {
    var model = await firebaseOnDeviceModel();
    var result = await model.generateContent((instructions ? instructions + '\n\n' : '') + prompt);
    return String(result.response.text());
  }

  // Model download only (no inference): creating a session asks Chrome to
  // fetch its built-in model when the status is "downloadable". Must be
  // called from a user gesture.
  function aiDownload() {
    var LM = languageModel();
    if (!LM) return 'unsupported';
    try {
      LM.create().then(function (s) { try { s.destroy(); } catch (e) { /* ignore */ } }, function () {});
      return 'started';
    } catch (e) {
      return 'error';
    }
  }

  // Shape Detection API: faces (ID photos) and QR codes / barcodes.
  function visualSupport() {
    var s = [];
    if (typeof window.FaceDetector !== 'undefined') s.push('face');
    if (typeof window.BarcodeDetector !== 'undefined') s.push('code');
    return s.join(',');
  }

  async function visualDetect(pngBytes) {
    var out = { faces: [], codes: [] };
    try {
      var bitmap = await createImageBitmap(new Blob([pngBytes], { type: 'image/png' }));
      if (typeof window.FaceDetector !== 'undefined') {
        try {
          var faces = await new window.FaceDetector({ fastMode: false, maxDetectedFaces: 10 }).detect(bitmap);
          faces.forEach(function (f) { var b = f.boundingBox; out.faces.push({ x: b.x, y: b.y, w: b.width, h: b.height }); });
        } catch (e) { /* unsupported in this browser */ }
      }
      if (typeof window.BarcodeDetector !== 'undefined') {
        try {
          var codes = await new window.BarcodeDetector().detect(bitmap);
          codes.forEach(function (c) { var b = c.boundingBox; out.codes.push({ x: b.x, y: b.y, w: b.width, h: b.height }); });
        } catch (e) { /* unsupported in this browser */ }
      }
    } catch (e) { /* ignore */ }
    return JSON.stringify(out);
  }

  window.sharelessBridge = {
    ocr: ocr,
    ocrSource: function () { return ocrSource; },
    aiAvailability: aiAvailability,
    aiPrompt: aiPrompt,
    aiDownload: aiDownload,
    visualSupport: visualSupport,
    visualDetect: visualDetect,
  };
})();
