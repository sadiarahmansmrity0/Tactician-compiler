"""End-to-end checks for the local web server and shared compiler drivers."""

import json
import threading
import unittest
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer

from server import server as web_server


class WebApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = ThreadingHTTPServer(("127.0.0.1", 0), web_server.Handler)
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()
        cls.address = cls.httpd.server_address

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.thread.join(timeout=2)
        cls.httpd.server_close()

    def request(self, method, path, payload=None):
        connection = HTTPConnection(*self.address, timeout=10)
        body = None if payload is None else json.dumps(payload)
        headers = {"Content-Type": "application/json"} if body is not None else {}
        connection.request(method, path, body=body, headers=headers)
        response = connection.getresponse()
        result = response.read()
        status, content_type = response.status, response.getheader("Content-Type", "")
        connection.close()
        if "application/json" in content_type:
            result = json.loads(result)
        return status, content_type, result

    def test_frontend_and_static_assets_are_served(self):
        status, content_type, page = self.request("GET", "/")
        self.assertEqual(status, 200)
        self.assertIn("text/html", content_type)
        self.assertIn(b"Tactician", page)
        status, content_type, script = self.request("GET", "/app.js")
        self.assertEqual(status, 200)
        self.assertIn("javascript", content_type)
        self.assertIn(b"/api/compile", script)

    def test_examples_list_and_source_endpoint(self):
        status, _, examples = self.request("GET", "/api/examples")
        self.assertEqual(status, 200)
        self.assertEqual(set(examples), {"c", "cpp", "java"})
        for language in ("c", "cpp", "java"):
            self.assertTrue(examples[language])
            entry = examples[language][0]
            self.assertIn("file", entry)
            self.assertIn("title", entry)
            self.assertIn("kind", entry)
        status, _, example = self.request("GET", "/api/examples/java/hello.java")
        self.assertEqual(status, 200)
        self.assertIn("public class Main", example["source"])
        status, _, missing = self.request("GET", "/api/examples/java/../../README.md")
        self.assertEqual(status, 404)
        self.assertIn("error", missing)

    def test_compile_examples_for_each_language_through_shared_driver(self):
        for language in ("c", "cpp", "java"):
            with self.subTest(language=language):
                _, _, example = self.request("GET", f"/api/examples/{language}/hello.{language}")
                status, _, result = self.request("POST", "/api/compile", {
                    "language": language,
                    "source": example["source"],
                    "phase": "all",
                    "strict": False,
                })
                self.assertEqual(status, 200)
                self.assertEqual(result["exitCode"], 0, result["errors"])
                for section in ("Tokens", "AST", "Symbol Table", "Semantic Analysis", "TAC", "Output"):
                    self.assertIn(f"=== {section} ===", result["output"])
                self.assertIn("42", result["output"])

    def test_compile_returns_lexical_syntax_and_semantic_diagnostics(self):
        examples = {
            "lexical": "error_lexical.c",
            "syntax": "error_syntax.c",
            "semantic": "error_semantic.c",
        }
        for expected, filename in examples.items():
            with self.subTest(category=expected):
                _, _, source = self.request("GET", f"/api/examples/c/{filename}")
                status, _, result = self.request("POST", "/api/compile", {
                    "language": "c", "source": source["source"], "phase": "all",
                })
                self.assertEqual(status, 200)
                self.assertEqual(result["exitCode"], 1)
                self.assertTrue(result["errors"] or "error " in result["output"])

    def test_compile_request_validation_and_unknown_routes(self):
        for payload in (
            {"language": "rust", "source": "", "phase": "all"},
            {"language": "c", "source": "", "phase": "unknown"},
            {"language": "c", "source": 12, "phase": "all"},
        ):
            status, _, result = self.request("POST", "/api/compile", payload)
            self.assertEqual(status, 400)
            self.assertIn("error", result)
        status, _, result = self.request("GET", "/api/not-a-route")
        self.assertEqual(status, 404)
        self.assertIn("error", result)


if __name__ == "__main__":
    unittest.main()
