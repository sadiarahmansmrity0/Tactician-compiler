"""Tactician web UI server.

Serves the page in frontend/ and runs the three compilers for it.
Standard library only, so `python server/server.py` is all that is needed
after `make`.

  GET  /                          the web page (frontend/index.html)
  GET  /api/examples              example programs, grouped by language
  GET  /api/examples/<lang>/<f>   one example's source text
  POST /api/compile               {language, source, phase, strict}
                                  -> {output, errors, exitCode}

phase is one of tokens, ast, symtab, semantic, tac, run, all. Exit code 3
means the program compiled but failed while running.

Environment variables:
  HOST            interface to listen on (default 127.0.0.1; use 0.0.0.0 in Docker)
  PORT            port (default 8000)
  TACTICIAN_BUILD folder holding the compilers (default <repo>/build)
"""

import json
import os
import subprocess
import sys
import tempfile
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote, urlparse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRONTEND = os.path.join(ROOT, "frontend")
EXAMPLES = os.path.join(ROOT, "examples")
BUILD = os.environ.get("TACTICIAN_BUILD", os.path.join(ROOT, "build"))
EXE = ".exe" if os.name == "nt" else ""

LANGUAGES = {
    "c": {"label": "C", "extension": ".c"},
    "cpp": {"label": "C++", "extension": ".cpp"},
    "java": {"label": "Java", "extension": ".java"},
}
PHASES = {"tokens", "ast", "symtab", "semantic", "tac", "run", "all"}
MAX_SOURCE_BYTES = 100 * 1024
MAX_BODY_BYTES = 2 * MAX_SOURCE_BYTES
TIMEOUT_SECONDS = 5


def compiler_path(language):
    return os.path.join(BUILD, "tactician-%s%s" % (language, EXE))


def list_examples():
    """Returns {lang: [{file, title, kind}]}; kind is 'valid' or 'error'."""
    result = {}
    for language in LANGUAGES:
        folder = os.path.join(EXAMPLES, language)
        entries = []
        if os.path.isdir(folder):
            for name in sorted(os.listdir(folder)):
                if not name.endswith(LANGUAGES[language]["extension"]):
                    continue
                stem = os.path.splitext(name)[0]
                kind = "error" if stem.startswith("error_") else "valid"
                title = stem[len("error_"):] if kind == "error" else stem
                title = title.replace("_", " ")
                if kind == "error":
                    title += " error"
                entries.append({"file": name, "title": title, "kind": kind})
        # Valid programs first, then the error demonstrations.
        entries.sort(key=lambda e: (e["kind"] != "valid", e["file"]))
        result[language] = entries
    return result


def compile_source(language, source, phase, strict):
    executable = compiler_path(language)
    if not os.path.isfile(executable):
        return HTTPStatus.SERVICE_UNAVAILABLE, {
            "output": "",
            "errors": "Compiler not found at %s. Run `make` first." % executable,
            "exitCode": -1,
        }

    extension = LANGUAGES[language]["extension"]
    handle, path = tempfile.mkstemp(prefix="tactician-", suffix=extension)
    try:
        with os.fdopen(handle, "w", encoding="utf-8", newline="\n") as f:
            f.write(source)
        command = [executable, "--" + phase]
        if strict:
            command.append("--strict")
        command.append(path)
        try:
            completed = subprocess.run(
                command,
                capture_output=True,
                timeout=TIMEOUT_SECONDS,
            )
        except subprocess.TimeoutExpired:
            return HTTPStatus.OK, {
                "output": "",
                "errors": "Compilation stopped after %d seconds." % TIMEOUT_SECONDS,
                "exitCode": -1,
            }
        output = completed.stdout.decode("utf-8", "replace").replace("\r\n", "\n")
        errors = completed.stderr.decode("utf-8", "replace").replace("\r\n", "\n")
        return HTTPStatus.OK, {
            "output": output,
            "errors": errors,
            "exitCode": completed.returncode,
        }
    finally:
        try:
            os.remove(path)
        except OSError:
            pass


class Handler(SimpleHTTPRequestHandler):
    server_version = "Tactician/1.0"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=FRONTEND, **kwargs)

    def log_message(self, format, *args):  # noqa: A002 - matches the base signature
        sys.stderr.write("%s %s\n" % (self.address_string(), format % args))

    def send_json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def end_headers(self):
        self.send_header("X-Content-Type-Options", "nosniff")
        if not self.path.startswith("/api/"):
            # Revalidate the page's files on every load, so edits show up at once.
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def do_GET(self):  # noqa: N802 - http.server naming
        path = urlparse(self.path).path
        if path == "/api/examples":
            self.send_json(HTTPStatus.OK, list_examples())
            return
        if path.startswith("/api/examples/"):
            parts = unquote(path[len("/api/examples/"):]).split("/")
            if len(parts) == 2 and parts[0] in LANGUAGES:
                language, name = parts
                known = {e["file"] for e in list_examples()[language]}
                if name in known:
                    with open(os.path.join(EXAMPLES, language, name), encoding="utf-8") as f:
                        self.send_json(HTTPStatus.OK, {"language": language, "file": name, "source": f.read()})
                    return
            self.send_json(HTTPStatus.NOT_FOUND, {"error": "no such example"})
            return
        if path.startswith("/api/"):
            self.send_json(HTTPStatus.NOT_FOUND, {"error": "unknown endpoint"})
            return
        super().do_GET()

    def do_POST(self):  # noqa: N802 - http.server naming
        if urlparse(self.path).path != "/api/compile":
            self.send_json(HTTPStatus.NOT_FOUND, {"error": "unknown endpoint"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = -1
        if length < 0 or length > MAX_BODY_BYTES:
            self.send_json(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {"error": "request too large"})
            return
        try:
            request = json.loads(self.rfile.read(length) or b"{}")
        except (json.JSONDecodeError, UnicodeDecodeError):
            self.send_json(HTTPStatus.BAD_REQUEST, {"error": "body must be JSON"})
            return
        if not isinstance(request, dict):
            self.send_json(HTTPStatus.BAD_REQUEST, {"error": "body must be a JSON object"})
            return

        language = request.get("language")
        source = request.get("source")
        phase = request.get("phase", "all")
        strict = bool(request.get("strict", False))
        if language not in LANGUAGES:
            self.send_json(HTTPStatus.BAD_REQUEST, {"error": "language must be c, cpp or java"})
            return
        if phase not in PHASES:
            self.send_json(HTTPStatus.BAD_REQUEST, {"error": "phase must be one of " + ", ".join(sorted(PHASES))})
            return
        if not isinstance(source, str):
            self.send_json(HTTPStatus.BAD_REQUEST, {"error": "source must be a string"})
            return
        if len(source.encode("utf-8")) > MAX_SOURCE_BYTES:
            self.send_json(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {"error": "source is larger than 100 KB"})
            return

        status, payload = compile_source(language, source, phase, strict)
        self.send_json(status, payload)


def main():
    host = os.environ.get("HOST", "127.0.0.1")
    port = int(os.environ.get("PORT", "8000"))
    missing = [lang for lang in LANGUAGES if not os.path.isfile(compiler_path(lang))]
    if missing:
        sys.stderr.write("warning: compilers missing for %s; run `make` first\n" % ", ".join(missing))
    server = ThreadingHTTPServer((host, port), Handler)
    print("Tactician web UI on http://%s:%d" % ("localhost" if host in ("127.0.0.1", "0.0.0.0") else host, port))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
