"""SoundStudio API: riceve l'audio, esegue l'analisi in coda e restituisce il risultato."""
import json
import logging
import os
import re
import shutil
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from pydantic import BaseModel

from . import pipeline

logging.basicConfig(level=logging.INFO)
log = logging.getLogger("soundstudio")

DATA_DIR = Path(os.environ.get("SOUNDSTUDIO_DATA", "/data/jobs"))
DATA_DIR.mkdir(parents=True, exist_ok=True)
APP_KEY = os.environ.get("APP_KEY", "")
MAX_UPLOAD_MB = int(os.environ.get("MAX_UPLOAD_MB", "120"))
MAX_SECONDS = float(os.environ.get("MAX_SECONDS", "600"))
JOB_TTL_HOURS = float(os.environ.get("JOB_TTL_HOURS", "24"))
ALLOWED_EXT = {".mp3", ".wav", ".flac", ".m4a"}
SUPPORTED_LANGUAGES = {"it", "en"}

executor = ThreadPoolExecutor(max_workers=int(os.environ.get("WORKERS", "1")))
jobs: dict[str, dict] = {}
lock = threading.Lock()


def check_key(x_app_key: str | None = Header(default=None)):
    if APP_KEY and x_app_key != APP_KEY:
        raise HTTPException(status_code=401, detail="Non autorizzato.")


app = FastAPI(title="SoundStudio API", dependencies=[Depends(check_key)])


class ModeBody(BaseModel):
    mode: str = "simple"


# ---------------------------------------------------------------- job store

def _save(job: dict) -> None:
    path = DATA_DIR / job["id"] / "job.json"
    path.write_text(json.dumps(job))


def _register(job: dict) -> None:
    with lock:
        jobs[job["id"]] = job
        _save(job)


def _update(job_id: str, **changes) -> None:
    with lock:
        job = jobs[job_id]
        job.update(changes)
        _save(job)


def _load(job_id: str) -> dict | None:
    if not re.fullmatch(r"[0-9a-f]{32}", job_id):
        return None
    with lock:
        if job_id in jobs:
            return jobs[job_id]
    path = DATA_DIR / job_id / "job.json"
    if not path.exists():
        return None
    job = json.loads(path.read_text())
    if job.get("status") in ("queued", "running"):
        job.update(status="error", error="Analisi interrotta. Puoi riprovare.")
    with lock:
        jobs[job_id] = job
    return job


def _public(job: dict) -> dict:
    return {
        "job_id": job["id"],
        "status": job["status"],
        "stage": job.get("stage"),
        "progress": job.get("progress"),
        "error": job.get("error"),
        "result": job.get("result") if job["status"] == "done" else None,
    }


def _new_job(kind: str, mode: str, **extra) -> dict:
    job_id = uuid.uuid4().hex
    (DATA_DIR / job_id).mkdir(parents=True)
    job = {"id": job_id, "kind": kind, "mode": mode, "status": "queued", "stage": "queued",
           "progress": 0.0, "error": None, "result": None, "created": time.time()}
    job.update(extra)
    return job


# ---------------------------------------------------------------- lavori

def _run_full(job_id: str) -> None:
    job = jobs[job_id]
    job_dir = DATA_DIR / job_id
    try:
        _update(job_id, status="running", stage="converting", progress=0.05, error=None)
        wav = pipeline.convert(Path(job["input"]), job_dir)
        seconds = pipeline.duration(wav)
        if seconds > MAX_SECONDS:
            raise pipeline.UserError("Il brano dura più di 10 minuti. Scegli un file più corto.")

        _update(job_id, stage="separating", progress=0.15)
        vocals, accomp = pipeline.separate(wav, job_dir)

        _update(job_id, stage="chords", progress=0.55)
        bpm, beats, key = pipeline.tempo_and_key(accomp)
        chords = pipeline.quantize(pipeline.detect_chords(accomp, job["mode"]), beats, bpm)

        _update(job_id, stage="lyrics", progress=0.7)
        lyrics = pipeline.transcribe(vocals)

        result = {
            "duration": round(seconds, 2),
            "bpm": bpm,
            "key": key,
            "language": lyrics["language"],
            "lyrics_reliable": (not lyrics["has_vocals"]) or lyrics["language"] in SUPPORTED_LANGUAGES,
            "has_vocals": lyrics["has_vocals"],
            "chord_mode": job["mode"],
            "chords": chords,
            "segments": lyrics["segments"],
        }
        _update(job_id, status="done", stage="done", progress=1.0, result=result,
                accomp=str(accomp), beats=beats)
        wav.unlink(missing_ok=True)
    except pipeline.UserError as exc:
        _update(job_id, status="error", error=str(exc))
    except Exception:
        log.exception("Analisi fallita per %s", job_id)
        _update(job_id, status="error", error="Analisi non riuscita. Puoi riprovare.")


def _run_chords(job_id: str) -> None:
    job = jobs[job_id]
    source = _load(job["source"])
    try:
        if not source or not Path(source.get("accomp", "")).exists():
            raise pipeline.UserError("Analisi non più disponibile sul server.")
        _update(job_id, status="running", stage="chords", progress=0.3)
        bpm = source["result"]["bpm"]
        chords = pipeline.quantize(
            pipeline.detect_chords(Path(source["accomp"]), job["mode"]), source.get("beats", []), bpm,
        )
        result = dict(source["result"], chords=chords, chord_mode=job["mode"])
        _update(job_id, status="done", stage="done", progress=1.0, result=result)
    except pipeline.UserError as exc:
        _update(job_id, status="error", error=str(exc))
    except Exception:
        log.exception("Rianalisi accordi fallita per %s", job_id)
        _update(job_id, status="error", error="Rianalisi degli accordi non riuscita.")


# ---------------------------------------------------------------- endpoint

@app.get("/health")
def health():
    return {"ok": True}


@app.post("/analyze")
async def analyze(file: UploadFile = File(...), mode: str = Form("simple")):
    if mode not in ("simple", "advanced"):
        raise HTTPException(400, "Modalità accordi non valida.")
    ext = Path(file.filename or "").suffix.lower()
    if ext not in ALLOWED_EXT:
        raise HTTPException(400, "Formato non supportato. Usa mp3, wav, flac o m4a.")

    job = _new_job("full", mode)
    dest = DATA_DIR / job["id"] / f"input{ext}"
    size = 0
    with dest.open("wb") as out:
        while chunk := await file.read(1024 * 1024):
            size += len(chunk)
            if size > MAX_UPLOAD_MB * 1024 * 1024:
                out.close()
                shutil.rmtree(DATA_DIR / job["id"], ignore_errors=True)
                raise HTTPException(413, f"File troppo grande (massimo {MAX_UPLOAD_MB} MB).")
            out.write(chunk)

    job["input"] = str(dest)
    _register(job)
    executor.submit(_run_full, job["id"])
    return _public(job)


@app.get("/jobs/{job_id}")
def job_status(job_id: str):
    job = _load(job_id)
    if not job:
        raise HTTPException(404, "Analisi non trovata.")
    return _public(job)


@app.post("/jobs/{job_id}/retry")
def retry(job_id: str):
    job = _load(job_id)
    if not job or job.get("kind") != "full" or not Path(job.get("input", "")).exists():
        raise HTTPException(404, "Analisi non trovata.")
    if job["status"] in ("queued", "running", "done"):
        return _public(job)
    _update(job_id, status="queued", stage="queued", progress=0.0, error=None)
    executor.submit(_run_full, job_id)
    return _public(job)


@app.post("/jobs/{job_id}/chords")
def rechord(job_id: str, body: ModeBody):
    if body.mode not in ("simple", "advanced"):
        raise HTTPException(400, "Modalità accordi non valida.")
    source = _load(job_id)
    if not source or source.get("status") != "done" or not Path(source.get("accomp", "")).exists():
        raise HTTPException(404, "Analisi non più disponibile sul server.")
    job = _new_job("chords", body.mode, source=job_id)
    _register(job)
    executor.submit(_run_chords, job["id"])
    return _public(job)


# ---------------------------------------------------------------- pulizia

def _cleanup_loop() -> None:
    while True:
        cutoff = time.time() - JOB_TTL_HOURS * 3600
        for job_dir in DATA_DIR.iterdir():
            try:
                if job_dir.is_dir() and job_dir.stat().st_mtime < cutoff:
                    shutil.rmtree(job_dir, ignore_errors=True)
                    with lock:
                        jobs.pop(job_dir.name, None)
            except OSError:
                pass
        time.sleep(3600)


threading.Thread(target=_cleanup_loop, daemon=True).start()
