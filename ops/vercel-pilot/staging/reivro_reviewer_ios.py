#!/usr/bin/env python3
"""Single-request Reviewer client for the REIVRO 6.5.1 synthetic fixture."""
import argparse
import hashlib
import hmac
import http.client
import json
import re
import ssl
import sys
from contextlib import contextmanager
from pathlib import Path

HOST = "lbklqqqbmeyseeccdqog.supabase.co"
REVIEWER = "18c4dc88-f51b-462e-a87e-c43a494f2a66"
REPO = 8429016789324529
CONTRACT = "bd94c740-3494-4da9-8d6f-75e3f50db7ac"
BASE = "07fc0b907d3aa9659ea7541f80acf6c18586e645"
LIMIT = 65536


class GateError(Exception):
    pass


def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise GateError("Campo JSON duplicado.")
        obj[key] = value
    return obj


def compact(obj):
    return json.dumps(obj, ensure_ascii=True, sort_keys=True,
                      separators=(",", ":"), allow_nan=False).encode("ascii")


def review_payload(path):
    with path.open("rb") as stream:
        raw = stream.read(LIMIT + 1)
    if not raw or len(raw) > LIMIT:
        raise GateError("Tamanho de solicitação inválido.")
    obj = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=unique_object)
    if not isinstance(obj, dict) or set(obj) != {"action", "request"} or obj["action"] != "approve_contract":
        raise GateError("Esperado approve_contract da fixture 6.5.1.")
    request = obj["request"]
    if not isinstance(request, dict) or set(request) != {"repository_id", "id", "version", "digest", "document"}:
        raise GateError("Estrutura do contrato inválida.")
    if (type(request["repository_id"]) is not int or request["repository_id"] != REPO
            or request["id"] != CONTRACT or type(request["version"]) is not int or request["version"] != 1):
        raise GateError("Projeto, contrato ou versão fora da fixture 6.5.1.")
    document = {"base_sha": BASE, "criteria": [{"kind": "exists", "path": "guide.md"}]}
    if request["document"] != document:
        raise GateError("Documento difere da fixture 6.5.1.")
    # For this fixed document, sorted keys with default separators match jsonb::text.
    expected_digest = hashlib.sha256(json.dumps(document, sort_keys=True).encode("ascii")).hexdigest()
    if request["digest"] != expected_digest:
        raise GateError("Digest do documento inválido.")
    return compact(obj), expected_digest


@contextmanager
def echo_disabled():
    # a-Shell may expose stdin as a pipe. Avoid getpass's /dev/tty path and
    # refuse to read anything unless the current terminal confirms echo is off.
    try:
        import termios
        fd = sys.stdin.fileno()
        if not sys.stdin.isatty():
            raise GateError("Terminal sem TTY seguro; nenhuma credencial solicitada.")
        original = termios.tcgetattr(fd)
    except (ImportError, OSError, ValueError) as exc:
        raise GateError("Controle de eco indisponível neste terminal.") from exc
    no_echo = original[:]
    no_echo[3] &= ~(termios.ECHO | termios.ECHONL)
    try:
        termios.tcsetattr(fd, termios.TCSAFLUSH, no_echo)
        if termios.tcgetattr(fd)[3] & (termios.ECHO | termios.ECHONL):
            raise GateError("O terminal não confirmou eco desativado.")
        yield
    except (termios.error, OSError) as exc:
        raise GateError("Controle de eco indisponível neste terminal.") from exc
    finally:
        termios.tcsetattr(fd, termios.TCSANOW, original)


def hidden(label):
    with echo_disabled():
        print(label, end="", file=sys.stderr, flush=True)
        try:
            line = sys.stdin.readline()
        finally:
            print(file=sys.stderr, flush=True)
    value = line.removesuffix("\n").removesuffix("\r")
    if not value:
        raise GateError("Credencial vazia.")
    return value


def request_json(context, path, key, *, payload=None, token=None, rpc=False):
    headers = {"apikey": key, "Accept": "application/json"}
    if payload is not None:
        headers["Content-Type"] = "application/json"
    if token is not None:
        headers["Authorization"] = "Bearer " + token
    if rpc:
        headers["Content-Profile"] = "reivro_checks_api"
    # HTTPSConnection validates host and chain with the default SSL context.
    # It does not follow redirects and never resends this request automatically.
    with_connection = http.client.HTTPSConnection(HOST, timeout=15, context=context)
    try:
        with_connection.request("POST" if payload is not None else "GET", path,
                                body=payload, headers=headers)
        response = with_connection.getresponse()
        if response.status != 200:
            raise GateError(f"HTTP {response.status}.")
        raw = response.read(LIMIT + 1)
        if len(raw) > LIMIT:
            raise GateError("Resposta acima do limite.")
        obj = json.loads(raw, object_pairs_hook=unique_object)
        if not isinstance(obj, dict):
            raise GateError("Resposta JSON inesperada.")
        return obj
    finally:
        with_connection.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("request", type=Path, nargs="?")
    parser.add_argument("--probe-input", action="store_true",
                        help="Teste offline de eco com texto sintético, sem credenciais.")
    parser.add_argument("--expect-sha256", help="Hash guardado privadamente após a revisão.")
    parser.add_argument("--execute", action="store_true", help="Somente após autorização operacional.")
    args = parser.parse_args()
    phase = "revisão offline"
    try:
        if args.probe_input:
            if args.request or args.execute or args.expect_sha256:
                raise GateError("Execute --probe-input sozinho.")
            if hidden("Digite apenas o marcador sintético TESTE-INPUT-651: ") != "TESTE-INPUT-651":
                raise GateError("Marcador de teste divergente.")
            print("REVIEWER_INPUT_PROBE_PASS")
            return 0
        if args.request is None:
            raise GateError("Informe o arquivo da solicitação.")
        payload, digest = review_payload(args.request)
        fingerprint = hashlib.sha256(payload).hexdigest()
        expected = args.expect_sha256
        if args.execute and expected is None:
            raise GateError("--execute exige o hash guardado na revisão offline.")
        if expected is not None and (not re.fullmatch(r"[0-9a-f]{64}", expected)
                                     or not hmac.compare_digest(expected, fingerprint)):
            raise GateError("SHA-256 difere da solicitação revisada.")
        print(payload.decode("ascii"))
        print(f"sha256={fingerprint}")
        if not args.execute:
            print("REVIEWER_OFFLINE_PASS")
            return 0
        if input("Após autorização operacional, digite REVIEW-" + fingerprint + ": ") != "REVIEW-" + fingerprint:
            raise GateError("Confirmação do Reviewer divergente.")

        phase = "Auth"
        context = ssl.create_default_context()
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        key = hidden("Chave publicável staging: ").strip()
        if not re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key):
            raise GateError("Esperada chave publicável do staging.")
        email = hidden("E-mail do Reviewer: ").strip()
        password = hidden("Senha do Reviewer: ")
        try:
            session = request_json(context, "/auth/v1/token?grant_type=password", key,
                                   payload=compact({"email": email, "password": password}))
        finally:
            del email, password
        token = session.get("access_token")
        user = session.get("user")
        del session
        if (not isinstance(user, dict) or user.get("id") != REVIEWER
                or not isinstance(token, str) or not re.fullmatch(r"[\w-]+(?:\.[\w-]+){2}", token, re.ASCII)):
            raise GateError("Sessão não corresponde ao Reviewer A.")
        identity = request_json(context, "/auth/v1/user", key, token=token)
        if identity.get("id") != REVIEWER or identity.get("is_anonymous") is not False:
            raise GateError("Identidade autenticada inesperada.")

        phase = "aprovação; reconcilie somente por leitura antes de qualquer nova tentativa"
        result = request_json(context, "/rest/v1/rpc/task_dispatch", key, payload=payload, token=token, rpc=True)
        if result.get("id") != CONTRACT or result.get("digest") != digest:
            raise GateError("Resposta de aprovação não corresponde ao contrato.")
        print(f"REVIEWER_APPROVAL_REPLY_PASS actor={REVIEWER} subject={CONTRACT} sha256={fingerprint}")
        return 0
    except GateError as exc:
        print(f"FAIL {phase}: {exc}", file=sys.stderr)
    except (OSError, ValueError, http.client.HTTPException, EOFError, RecursionError, KeyboardInterrupt):
        print(f"FAIL {phase}: entrada, transporte ou resposta inválida.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
