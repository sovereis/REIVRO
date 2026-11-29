#!/usr/bin/env python3
"""Offline Safari probe. Only synthetic input is permitted."""
import hmac
import secrets
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs

HOST = "127.0.0.1"
PORT = 8765
AUTHORITY = f"{HOST}:{PORT}"
ORIGIN = f"http://{AUTHORITY}"


class Server(HTTPServer):
    def get_request(self):
        sock, address = super().get_request()
        sock.settimeout(3)
        return sock, address

    def handle_error(self, request, client_address):
        pass


class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def page(self, status, html):
        body = html.encode("utf-8")
        self.send_response_only(status)
        for name, value in (
            ("Content-Type", "text/html; charset=utf-8"),
            ("Content-Length", str(len(body))),
            ("Cache-Control", "no-store, max-age=0"),
            ("Pragma", "no-cache"),
            ("Referrer-Policy", "no-referrer"),
            ("X-Content-Type-Options", "nosniff"),
            ("X-Frame-Options", "DENY"),
            ("Content-Security-Policy",
             "default-src 'none'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'"),
            ("Connection", "close"),
        ):
            self.send_header(name, value)
        self.end_headers()
        self.close_connection = True
        self.wfile.write(body)

    def send_error(self, code, message=None, explain=None):
        self.page(code, "<p>Requisicao rejeitada.</p>")

    def valid_host(self):
        return self.headers.get_all("Host") == [AUTHORITY]

    def active(self):
        return self.server.nonce is not None and time.monotonic() < self.server.deadline

    def do_GET(self):
        if not self.valid_host() or self.path != "/" or not self.active():
            self.send_error(403)
            return
        self.page(200, f"""<!doctype html>
<meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>REIVRO 6.5.1 — teste offline</title>
<h1>Teste offline de entrada protegida</h1>
<p>Digite apenas <strong>TESTE-SAFARI-651</strong>. Nunca use credenciais reais.</p>
<form method="post" action="/probe" autocomplete="off">
<input type="hidden" name="nonce" value="{self.server.nonce}">
<label>Marcador <input type="password" name="marker" autocomplete="off"
 autocapitalize="off" spellcheck="false" maxlength="40" required></label>
<button type="submit">Verificar</button>
</form>""")

    def do_POST(self):
        if (not self.valid_host() or self.headers.get_all("Origin") != [ORIGIN]
                or self.path != "/probe" or not self.active()):
            self.send_error(403)
            return
        try:
            if (self.headers.get_all("Content-Type") != ["application/x-www-form-urlencoded"]
                    or self.headers.get("Transfer-Encoding") is not None):
                raise ValueError
            lengths = self.headers.get_all("Content-Length") or []
            if len(lengths) != 1 or not lengths[0].isascii() or not lengths[0].isdigit():
                raise ValueError
            length = int(lengths[0])
            if not 1 <= length <= 512:
                raise ValueError
            raw = self.rfile.read(length)
            if len(raw) != length:
                raise ValueError
            fields = parse_qs(raw.decode("ascii"), keep_blank_values=True,
                              strict_parsing=True, max_num_fields=2)
            if set(fields) != {"nonce", "marker"} or any(len(v) != 1 for v in fields.values()):
                raise ValueError
            nonce = fields["nonce"][0].encode("ascii")
        except (ValueError, OSError):
            self.send_error(400)
            return
        if not self.active() or not hmac.compare_digest(nonce, self.server.nonce.encode("ascii")):
            self.send_error(403)
            return
        self.server.nonce = None
        self.server.passed = hmac.compare_digest(fields["marker"][0].encode("utf-8"), b"TESTE-SAFARI-651")
        self.server.done = True
        if self.server.passed:
            self.page(200, "<p>SAFARI_LOOPBACK_PROBE_PASS</p>")
        else:
            self.page(400, "<p>FAIL marcador divergente. Servidor encerrado.</p>")


def main():
    try:
        with Server((HOST, PORT), Handler) as server:
            server.nonce = secrets.token_urlsafe(24)
            server.done = server.passed = False
            server.timeout = 0.25
            server.deadline = time.monotonic() + 90
            print(f"Abra {ORIGIN}/ no Safari em ate 90s. Use apenas o marcador sintetico.", flush=True)
            while not server.done and time.monotonic() < server.deadline:
                server.handle_request()
            passed = server.passed
    except OSError:
        print("FAIL servidor loopback indisponivel.", flush=True)
        return 1
    print("SAFARI_LOOPBACK_PROBE_PASS" if passed else "FAIL envio invalido ou prazo expirado.", flush=True)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
