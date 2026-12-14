"""Trusted coordinator. Only the offline gVisor container sees the decoder input."""
import argparse
import hashlib
import json
import os
import re
import stat
import subprocess
import tempfile
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import quote
from urllib.request import HTTPRedirectHandler, Request, build_opener

LIMIT = 5 * 1024 * 1024
SIGNATURE = b"\x89PNG\r\n\x1a\n"
KINDS = {"bi", "licence", "vehicle"}
UUID = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
OUTPUT = re.compile(r"preview-0([1-8])\.png")
BUCKET = "driver-document-previews"


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Backend:
    def __init__(self, project, secret):
        if not re.fullmatch("[a-z0-9]{20}", project) or not secret:
            raise ValueError("Projecto ou credencial inválidos.")
        self.origin = "https://" + project + ".supabase.co"
        self.headers = {"apikey": secret, "Authorization":"Bearer " + secret}
        self.http = build_opener(NoRedirect)

    def request(self, path, *, method="GET", body=None, headers=None, limit=LIMIT):
        request = Request(self.origin + path, data=body, method=method,
                          headers={**self.headers, **(headers or {})})
        with self.http.open(request, timeout=20) as response:
            payload = response.read(limit + 1)
            if len(payload) > limit:
                raise ValueError("Tamanho máximo excedido.")
            return payload

    def rpc(self, name, values):
        return json.loads(self.request("/rest/v1/rpc/" + name, method="POST",
                         body=json.dumps(values).encode(), headers={"Content-Type":"application/json"}))

    def get(self, bucket, key):
        return self.request("/storage/v1/object/authenticated/" + bucket + "/" + quote(key,safe="/"))

    def put_page(self, key, data):
        url = "/storage/v1/object/" + BUCKET + "/" + quote(key,safe="/")
        try:
            self.request(url, method="POST", body=data, headers={"Content-Type":"image/png","x-upsert":"false"})
        except HTTPError as e:
            if e.code not in (400,409) or self.get(BUCKET,key) != data:
                raise


def container_render(source, image):
    if not re.fullmatch(r"[a-zA-Z0-9._:/-]+@sha256:[0-9a-f]{64}", image):
        raise ValueError("Use uma imagem instalada, fixada pelo digest.")
    with tempfile.TemporaryDirectory() as d:
        out = Path(d) / "out"
        out.mkdir(mode=0o733)
        out.chmod(0o733)
        name = "maisgas-preview-" + os.urandom(12).hex()
        cmd = ["docker","run","--rm","--name",name,"-i","--runtime=runsc","--pull=never",
               "--network=none","--read-only","--cap-drop=ALL","--security-opt=no-new-privileges",
               "--memory=256m","--memory-swap=256m","--cpus=1","--pids-limit=32",
               "--tmpfs","/tmp:rw,noexec,nosuid,nodev,size=64m","--mount",
               f"type=bind,source={out},destination=/out",image]
        try:
            subprocess.run(cmd,input=source,timeout=30,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            subprocess.run(["docker","rm","-f",name],timeout=5,check=False,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            raise
        pages = []
        actual = sorted(x.name for x in out.iterdir())
        if not 1 <= len(actual) <= 8 or actual != [f"preview-{i:02}.png" for i in range(1,len(actual)+1)]:
            raise ValueError("Saída inesperada do conversor.")
        for key in actual:
            fd = os.open(out / key, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
            with os.fdopen(fd,"rb") as fp:
                if not stat.S_ISREG(os.fstat(fp.fileno()).st_mode):
                    raise ValueError("Saída não regular.")
                page = fp.read(LIMIT+1)
                if len(page) > LIMIT or not page.startswith(SIGNATURE):
                    raise ValueError("Página inválida.")
                pages.append(page)
        return pages


def process(backend, render, job):
    driver, kind, bucket, path = (job[k] for k in ("driver_id","document_kind","bucket_id","original_path"))
    origin = job["original_object_id"]
    stamp = job["original_updated_at"]
    parts = path.split("/")
    if (not re.fullmatch(UUID, driver) or not re.fullmatch(UUID, origin) or kind not in KINDS or
        any(p in ("",".","..") for p in parts) or len(parts) < 2 or not re.fullmatch(UUID, parts[0]) or
        bucket not in ("driver-docs","private-delivery-files") or
        (bucket == "private-delivery-files" and parts[1] != "driver-docs")):
        raise ValueError("Identificação do documento inválida.")
    source = backend.get(bucket,path)
    pages = render(source)
    if not 1 <= len(pages) <= 8 or any(not p.startswith(SIGNATURE) or len(p)>LIMIT for p in pages):
        raise ValueError("Resultado inválido; nenhuma pré-visualização publicada.")
    batch = hashlib.sha256(origin.encode()+b"\0"+stamp.encode()+b"\0"+b"".join(hashlib.sha256(p).digest() for p in pages)).hexdigest()
    keys = []
    for i,page in enumerate(pages,1):
        key = f"{driver}/{kind}/{batch}/{i:02}.png"
        backend.put_page(key,page)
        keys.append(key)
    return backend.rpc("worker_register_driver_preview", {
        "p_driver_id":driver,"p_kind":kind,"p_original_id":origin,"p_original_updated_at":stamp,"p_page_paths":keys})


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--project", required=True)
    parser.add_argument("--limit", type=int, choices=range(1,6), default=2)
    cfg=parser.parse_args()
    backend = Backend(cfg.project, os.environ.get("MAISGAS_SERVER_KEY"))
    image = os.environ["MAISGAS_RENDERER_IMAGE"]
    runtimes = json.loads(subprocess.check_output(["docker","info","--format","{{json .Runtimes}}"],timeout=8))
    if "runsc" not in runtimes:
        raise SystemExit("Isolamento runsc não disponível. Nenhum original foi lido.")
    jobs=backend.rpc("worker_driver_preview_jobs", {"p_limit":cfg.limit})
    totals={"prontos":0,"falhas":0,"substituidos":0}
    for job in jobs:
        try:
            saved=process(backend,lambda data:container_render(data,image),job)
            totals["prontos" if saved else "substituidos"] += 1
        except (OSError,KeyError,ValueError,subprocess.SubprocessError):
            totals["falhas"] += 1
    print(json.dumps(totals))


if __name__ == "__main__":
    main()
