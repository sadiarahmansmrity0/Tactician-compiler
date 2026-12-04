/* Tactician web UI: talks to server/server.py (POST /api/compile). */
(function () {
  "use strict";

  const LANGUAGES = {
    c: { label: "C", ext: "c", exe: "tactician-c", hint: "C style · printf · #include <stdio.h>" },
    cpp: { label: "C++", ext: "cpp", exe: "tactician-cpp", hint: "C++ style · cout << x << endl · <iostream>" },
    java: { label: "Java", ext: "java", exe: "tactician-java", hint: "Java style · class Main · System.out.println" },
  };
  const SECTION_KEYS = {
    "Tokens": "tokens",
    "AST": "ast",
    "Symbol Table": "symtab",
    "Semantic Analysis": "semantic",
    "TAC": "tac",
    "Output": "output",
  };
  const TAB_TITLES = {
    tokens: "Tokens", ast: "AST", symtab: "Symbol Table", semantic: "Semantic", tac: "TAC",
    output: "Output", errors: "Errors",
  };
  const RUNTIME_ERROR_EXIT = 3;

  const $ = (id) => document.getElementById(id);
  const source = $("source");
  const gutter = $("gutter");
  const output = $("output");
  const examplesSelect = $("examples");
  const compileButton = $("compile-button");
  const statusPill = $("status-pill");
  const statusText = $("status-text");
  const errorCount = $("error-count");
  const fileName = $("file-name");

  const state = {
    language: "c",
    examples: {},
    loadedText: null,     // text of the last example loaded, to detect edits
    baseName: "main",
    result: null,         // { sections, errors, exitCode, diagnostics }
    activeTab: "output",
    errorLines: new Set(),
  };

  // ---- small helpers --------------------------------------------------------

  function escapeHtml(text) {
    return text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }

  function storageGet(key) {
    try { return window.localStorage.getItem(key); } catch (e) { return null; }
  }

  function storageSet(key, value) {
    try { window.localStorage.setItem(key, value); } catch (e) { /* private mode etc. */ }
  }

  function setStatus(stateName, label, detail) {
    statusPill.dataset.state = stateName;
    statusPill.textContent = label;
    if (detail !== undefined) statusText.textContent = detail;
  }

  // ---- editor ---------------------------------------------------------------

  function renderGutter() {
    const lines = source.value.split("\n").length;
    let html = "";
    for (let i = 1; i <= lines; i++) {
      html += state.errorLines.has(i) ? `<div class="has-error">${i}</div>` : `<div>${i}</div>`;
    }
    gutter.innerHTML = html;
    gutter.scrollTop = source.scrollTop;
  }

  function updateCursor() {
    const before = source.value.slice(0, source.selectionStart);
    const line = before.split("\n").length;
    const col = before.length - before.lastIndexOf("\n");
    $("cursor-pos").textContent = `Ln ${line}, Col ${col}`;
  }

  function goToLine(line, column) {
    const lines = source.value.split("\n");
    let offset = 0;
    for (let i = 0; i < line - 1 && i < lines.length; i++) offset += lines[i].length + 1;
    const lineText = lines[line - 1] || "";
    const start = offset + Math.max(0, Math.min((column || 1) - 1, lineText.length));
    source.focus();
    source.setSelectionRange(start, offset + lineText.length);
    const lineHeight = parseFloat(getComputedStyle(source).lineHeight) || 20;
    source.scrollTop = Math.max(0, (line - 4) * lineHeight);
    updateCursor();
  }

  function setSource(text, baseName) {
    source.value = text;
    state.loadedText = text;
    if (baseName) state.baseName = baseName;
    state.errorLines = new Set();
    updateFileName();
    renderGutter();
    updateCursor();
  }

  function updateFileName() {
    fileName.textContent = `${state.baseName}.${LANGUAGES[state.language].ext}`;
  }

  source.addEventListener("input", () => {
    if (state.errorLines.size) state.errorLines = new Set();
    renderGutter();
    updateCursor();
  });
  source.addEventListener("scroll", () => { gutter.scrollTop = source.scrollTop; });
  source.addEventListener("click", updateCursor);
  source.addEventListener("keyup", updateCursor);
  source.addEventListener("keydown", (event) => {
    if (event.key === "Tab" && !event.ctrlKey && !event.metaKey && !event.altKey) {
      event.preventDefault();
      const { selectionStart: start, selectionEnd: end } = source;
      source.setRangeText("    ", start, end, "end");
      source.dispatchEvent(new Event("input"));
    }
  });
  document.addEventListener("keydown", (event) => {
    if ((event.ctrlKey || event.metaKey) && event.key === "Enter") {
      event.preventDefault();
      compile();
    }
  });

  // ---- language and examples ------------------------------------------------

  function setLanguage(language, options) {
    const opts = options || {};
    const untouched = state.loadedText !== null && source.value === state.loadedText;
    state.language = language;
    for (const button of document.querySelectorAll("#language-switch button")) {
      button.setAttribute("aria-checked", String(button.dataset.lang === language));
    }
    $("language-hint").textContent = LANGUAGES[language].hint;
    statusText.textContent = LANGUAGES[language].exe;
    updateFileName();
    populateExamples();
    storageSet("tactician.language", language);
    if (!opts.keepSource && (untouched || !source.value.trim())) {
      loadFirstExample();
    }
  }

  function populateExamples() {
    const list = state.examples[state.language] || [];
    const valid = list.filter((e) => e.kind === "valid");
    const errors = list.filter((e) => e.kind === "error");
    let html = `<option value="">Examples…</option>`;
    if (valid.length) {
      html += `<optgroup label="Valid ${escapeHtml(LANGUAGES[state.language].label)} programs">`;
      html += valid.map((e) => `<option value="${escapeHtml(e.file)}">${escapeHtml(e.title)}</option>`).join("");
      html += `</optgroup>`;
    }
    if (errors.length) {
      html += `<optgroup label="Error demonstrations">`;
      html += errors.map((e) => `<option value="${escapeHtml(e.file)}">${escapeHtml(e.title)}</option>`).join("");
      html += `</optgroup>`;
    }
    examplesSelect.innerHTML = html;
  }

  async function loadExample(file) {
    const response = await fetch(`/api/examples/${state.language}/${encodeURIComponent(file)}`);
    if (!response.ok) throw new Error(`could not load ${file}`);
    const data = await response.json();
    setSource(data.source, file.replace(/\.[^.]+$/, ""));
    showEmpty();
  }

  function loadFirstExample() {
    const list = state.examples[state.language] || [];
    const first = list.find((e) => e.file.startsWith("hello")) || list[0];
    if (first) loadExample(first.file).catch(() => {});
  }

  document.querySelectorAll("#language-switch button").forEach((button) => {
    button.addEventListener("click", () => setLanguage(button.dataset.lang));
  });

  examplesSelect.addEventListener("change", () => {
    const file = examplesSelect.value;
    if (!file) return;
    loadExample(file)
      .then(() => compile())
      .catch((error) => setStatus("fail", "Error", error.message));
    examplesSelect.value = "";
  });

  // ---- open / save ----------------------------------------------------------

  $("open-button").addEventListener("click", () => $("open-input").click());
  $("open-input").addEventListener("change", (event) => {
    const file = event.target.files && event.target.files[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      const ext = (file.name.split(".").pop() || "").toLowerCase();
      const language = ext === "java" ? "java" : (ext === "cpp" || ext === "cc") ? "cpp" : ext === "c" ? "c" : null;
      if (language) setLanguage(language, { keepSource: true });
      setSource(String(reader.result), file.name.replace(/\.[^.]+$/, ""));
      showEmpty();
    };
    reader.readAsText(file);
    event.target.value = "";
  });

  $("save-button").addEventListener("click", () => {
    const blob = new Blob([source.value], { type: "text/plain" });
    const link = document.createElement("a");
    link.href = URL.createObjectURL(blob);
    link.download = fileName.textContent;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
  });

  // ---- theme ----------------------------------------------------------------

  function applyTheme(theme) {
    if (theme === "light" || theme === "dark") {
      document.documentElement.dataset.theme = theme;
    } else {
      delete document.documentElement.dataset.theme;
    }
  }
  applyTheme(storageGet("tactician.theme"));
  $("theme-button").addEventListener("click", () => {
    const current = document.documentElement.dataset.theme ||
      (window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light");
    const next = current === "dark" ? "light" : "dark";
    applyTheme(next);
    storageSet("tactician.theme", next);
  });

  // ---- compiling ------------------------------------------------------------

  function splitSections(text) {
    const sections = {};
    let current = null;
    for (const line of text.split("\n")) {
      const match = /^=== (.+) ===$/.exec(line);
      if (match && SECTION_KEYS[match[1]]) {
        current = SECTION_KEYS[match[1]];
        sections[current] = [];
      } else if (current) {
        sections[current].push(line);
      }
    }
    for (const key of Object.keys(sections)) {
      sections[key] = sections[key].join("\n").replace(/\n+$/, "");
    }
    return sections;
  }

  function parseDiagnostics(errors) {
    return errors.split("\n").filter((l) => l.trim()).map((line) => {
      let m = /^(\d+):(\d+)(?::\s*| near '(.*?)': | at end of file: )(.*)$/.exec(line);
      if (m) return { line: +m[1], column: +m[2], text: m[4] || line, raw: line };
      m = /^(Semantic|Runtime) error at line (\d+): (.*)$/.exec(line);
      if (m) {
        const prefix = m[1] === "Runtime" ? "runtime error: " : "";
        return { line: +m[2], column: 1, text: prefix + m[3], raw: line, runtime: m[1] === "Runtime" };
      }
      return { line: null, column: null, text: line, raw: line };
    });
  }

  async function compile() {
    if (compileButton.disabled) return;
    compileButton.disabled = true;
    setStatus("busy", "Compiling…");
    const started = performance.now();
    try {
      const response = await fetch("/api/compile", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          language: state.language,
          source: source.value,
          phase: "all",
          strict: $("strict").checked,
        }),
      });
      const data = await response.json();
      if (!response.ok && data.error) throw new Error(data.error);
      const elapsed = Math.round(performance.now() - started);
      const diagnostics = parseDiagnostics(data.errors || "");
      state.result = {
        sections: splitSections(data.output || ""),
        errors: data.errors || "",
        exitCode: data.exitCode,
        diagnostics,
      };
      state.errorLines = new Set(diagnostics.filter((d) => d.line).map((d) => d.line));
      renderGutter();
      errorCount.hidden = diagnostics.length === 0;
      errorCount.textContent = String(diagnostics.length);
      const exe = LANGUAGES[state.language].exe;
      if (data.exitCode === 0) {
        setStatus("ok", "Compiled & ran", `${exe} · exit 0 · ${elapsed} ms`);
        selectTab("output");
      } else if (data.exitCode === RUNTIME_ERROR_EXIT) {
        // Compiled fine (TAC is available) but failed while running.
        setStatus("fail", "Runtime error", `${exe} · exit ${data.exitCode} · ${elapsed} ms`);
        selectTab("output");
      } else {
        const n = diagnostics.length;
        setStatus("fail", n === 1 ? "1 error" : `${n} errors`, `${exe} · exit ${data.exitCode} · ${elapsed} ms`);
        selectTab("errors");
      }
    } catch (error) {
      state.result = null;
      setStatus("fail", "Server error", error.message || String(error));
      output.innerHTML = `<div class="note">Could not reach the compiler server: ${escapeHtml(error.message || String(error))}.<br>Start it with <code>python server/server.py</code> after running <code>make</code>.</div>`;
    } finally {
      compileButton.disabled = false;
    }
  }

  compileButton.addEventListener("click", compile);

  // ---- rendering ------------------------------------------------------------

  function showEmpty() {
    state.result = null;
    errorCount.hidden = true;
    setStatus("idle", "Ready", LANGUAGES[state.language].exe);
    output.innerHTML = `<div class="empty-state"><p>Press <strong>Compile</strong> to run all phases.</p>
      <p class="muted">The output tabs show each phase of the shared pipeline.</p></div>`;
  }

  function selectTab(tab) {
    state.activeTab = tab;
    for (const button of document.querySelectorAll("#tabs button")) {
      button.setAttribute("aria-selected", String(button.dataset.tab === tab));
    }
    renderOutput();
  }

  document.querySelectorAll("#tabs button").forEach((button) => {
    button.addEventListener("click", () => selectTab(button.dataset.tab));
  });

  function highlightTokens(text) {
    return text.split("\n").map((line) => {
      if (line.startsWith("error ")) return `<span class="tok-error">${escapeHtml(line)}</span>`;
      const m = /^(\d+:\d+)(\s+)(\S+)(.*)$/.exec(line);
      if (!m) return escapeHtml(line);
      return `<span class="tok-pos">${m[1]}</span>${m[2]}<span class="tok-kind">${escapeHtml(m[3])}</span>${escapeHtml(m[4])}`;
    }).join("\n");
  }

  function highlightAst(text) {
    return text.split("\n").map((line) => {
      const m = /^(\s*)([A-Za-z]+)(.*)$/.exec(line);
      if (!m) return escapeHtml(line);
      return `${m[1]}<span class="ast-node">${m[2]}</span><span class="ast-detail">${escapeHtml(m[3])}</span>`;
    }).join("\n");
  }

  function highlightTac(text) {
    return text.split("\n").map((line) => {
      if (/^L\d+:$/.test(line)) return `<span class="tac-label">${line}</span>`;
      return escapeHtml(line)
        .replace(/\b(if|goto|print)\b/g, '<span class="tac-keyword">$1</span>')
        .replace(/\b(L\d+)\b/g, '<span class="tac-label">$1</span>')
        .replace(/\b(t\d+)\b/g, '<span class="tac-temp">$1</span>')
        .replace(/(^|[\s=(])(-?\d+(?:\.\d+)?)\b/g, '$1<span class="tac-number">$2</span>');
    }).join("\n");
  }

  function highlightSemantic(text) {
    return text.split("\n").map((line) => {
      if (/passed/.test(line)) return `<span class="ok-line">${escapeHtml(line)}</span>`;
      if (/failed/.test(line)) return `<span class="fail-line">${escapeHtml(line)}</span>`;
      return escapeHtml(line);
    }).join("\n");
  }

  function renderProgramOutput(text) {
    const runtime = state.result.diagnostics.filter((d) => d.runtime);
    let html = "";
    if (text.trim()) {
      html += `<pre class="program-output">${escapeHtml(text)}</pre>`;
    } else if (!runtime.length) {
      html += `<div class="note">The program ran to the end without printing anything.</div>`;
    }
    for (const d of runtime) {
      html += `<button type="button" class="runtime-error" data-line="${d.line}">` +
        `<span class="where">line ${d.line}</span><span class="what">${escapeHtml(d.text)}</span></button>`;
    }
    if (!runtime.length) {
      html += `<p class="run-footer">Program finished · exit 0</p>`;
    }
    return html;
  }

  function renderErrors() {
    const diagnostics = state.result.diagnostics;
    if (!diagnostics.length) {
      return `<div class="success-box">No errors. All phases passed, three-address code was generated and the program ran.</div>`;
    }
    const items = diagnostics.map((d, i) => {
      const where = d.line ? `${d.line}:${d.column}` : "—";
      return `<li><button type="button" data-index="${i}"><span class="where">${where}</span><span class="what">${escapeHtml(d.text)}</span></button></li>`;
    }).join("");
    return `<p class="note">Click an error to jump to its line.</p><ul class="error-list">${items}</ul>`;
  }

  function renderOutput() {
    if (!state.result) return;
    const tab = state.activeTab;
    if (tab === "errors") {
      output.innerHTML = renderErrors();
      output.querySelectorAll(".error-list button").forEach((button) => {
        button.addEventListener("click", () => {
          const d = state.result.diagnostics[+button.dataset.index];
          if (d && d.line) goToLine(d.line, d.column);
        });
      });
      return;
    }
    const text = state.result.sections[tab];
    if (text === undefined) {
      output.innerHTML = `<div class="note">${TAB_TITLES[tab]} was not produced: compilation stopped at an earlier phase. See the Errors tab.</div>`;
      return;
    }
    if (tab === "output") {
      if (/^\(not run/.test(text)) {
        output.innerHTML = `<div class="note">The program was not run because it did not compile. See the Errors tab.</div>`;
        return;
      }
      output.innerHTML = renderProgramOutput(text);
      output.querySelectorAll(".runtime-error").forEach((button) => {
        button.addEventListener("click", () => goToLine(+button.dataset.line, 1));
      });
      return;
    }
    if (!text.trim()) {
      output.innerHTML = `<div class="note">${TAB_TITLES[tab]} is empty for this program.</div>`;
      return;
    }
    const render = { tokens: highlightTokens, ast: highlightAst, tac: highlightTac, semantic: highlightSemantic }[tab];
    output.innerHTML = `<pre>${render ? render(text) : escapeHtml(text)}</pre>`;
  }

  // ---- click ripple ---------------------------------------------------------

  // A short ripple from the pointer position gives every button tactile
  // feedback. Skipped for keyboard presses and when reduced motion is asked for.
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
  document.addEventListener("pointerdown", (event) => {
    const button = event.target.closest("button");
    if (!button || button.disabled || reduceMotion.matches || event.button !== 0) return;
    const rect = button.getBoundingClientRect();
    const size = Math.max(rect.width, rect.height);
    const ripple = document.createElement("span");
    ripple.className = "ripple";
    ripple.style.width = ripple.style.height = `${size}px`;
    ripple.style.left = `${event.clientX - rect.left - size / 2}px`;
    ripple.style.top = `${event.clientY - rect.top - size / 2}px`;
    button.appendChild(ripple);
    ripple.addEventListener("animationend", () => ripple.remove(), { once: true });
  });

  // ---- start-up -------------------------------------------------------------

  async function init() {
    const saved = storageGet("tactician.language");
    const language = LANGUAGES[saved] ? saved : "c";
    try {
      const response = await fetch("/api/examples");
      state.examples = await response.json();
    } catch (error) {
      state.examples = {};
      setStatus("fail", "Offline", "Start the server: python server/server.py");
    }
    setLanguage(language, { keepSource: true });
    loadFirstExample();
    renderGutter();
  }

  init();
})();
