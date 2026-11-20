"""Pipeline di analisi: conversione, separazione, accordi, tempo, tonalità, testo."""
import logging
import os
import subprocess
import sys
from pathlib import Path

import numpy as np

log = logging.getLogger("soundstudio.pipeline")


class UserError(Exception):
    """Errore da mostrare all'utente così com'è."""


# ---------------------------------------------------------------- audio

def convert(src: Path, job_dir: Path) -> Path:
    """Converte in WAV stereo 44.1 kHz (Demucs lavora meglio in stereo)."""
    out = job_dir / "audio.wav"
    proc = subprocess.run(
        ["ffmpeg", "-y", "-v", "error", "-i", str(src), "-ac", "2", "-ar", "44100", str(out)],
        capture_output=True, text=True,
    )
    if proc.returncode != 0 or not out.exists() or out.stat().st_size == 0:
        raise UserError("File audio non leggibile o danneggiato.")
    return out


def duration(wav: Path) -> float:
    import librosa
    return float(librosa.get_duration(path=str(wav)))


def separate(wav: Path, job_dir: Path) -> tuple[Path, Path]:
    """Separa voce e accompagnamento con Demucs (modello htdemucs)."""
    out = job_dir / "stems"
    proc = subprocess.run(
        [sys.executable, "-m", "demucs", "--two-stems=vocals", "-n", "htdemucs", "-o", str(out), str(wav)],
        capture_output=True, text=True,
    )
    base = out / "htdemucs" / wav.stem
    vocals, accomp = base / "vocals.wav", base / "no_vocals.wav"
    if proc.returncode != 0 or not vocals.exists() or not accomp.exists():
        raise RuntimeError(f"Demucs fallito: {proc.stderr[-1500:]}")
    return vocals, accomp


# ---------------------------------------------------------------- tempo e tonalità

# Profili di Krumhansl-Kessler
MAJOR_PROFILE = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
MINOR_PROFILE = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])
NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]


def key_from_chroma(chroma_mean: np.ndarray) -> str:
    best_score, best_key = -2.0, "C"
    for tonic in range(12):
        for profile, suffix in ((MAJOR_PROFILE, ""), (MINOR_PROFILE, "m")):
            score = float(np.corrcoef(chroma_mean, np.roll(profile, tonic))[0, 1])
            if score > best_score:
                best_score, best_key = score, NOTE_NAMES[tonic] + suffix
    return best_key


def tempo_and_key(path: Path) -> tuple[float, list[float], str]:
    import librosa
    y, sr = librosa.load(str(path), sr=22050, mono=True)
    tempo, frames = librosa.beat.beat_track(y=y, sr=sr)
    bpm = float(np.atleast_1d(tempo)[0])
    beat_times = librosa.frames_to_time(frames, sr=sr).tolist()
    chroma = librosa.feature.chroma_cqt(y=y, sr=sr).mean(axis=1)
    return round(bpm, 1), beat_times, key_from_chroma(chroma)


# ---------------------------------------------------------------- accordi

QUALITY_MAP = {
    "maj": "", "min": "m", "7": "7", "maj7": "maj7", "min7": "m7", "dim": "dim", "aug": "aug",
    "sus4": "sus4", "sus2": "sus2", "hdim7": "m7b5", "dim7": "dim7", "maj6": "6", "min6": "m6",
    "9": "9", "min9": "m9", "maj9": "maj9", "7sus4": "7sus4", "minmaj7": "mmaj7",
}


def normalize_label(label: str) -> str:
    """Da notazione MIREX (es. 'D:maj', 'A:min7', 'N') a notazione da musicista ('D', 'Am7')."""
    label = (label or "").strip()
    if not label or label.upper() in ("N", "X"):
        return "N"
    label = label.split("/", 1)[0]            # il basso MIREX è un intervallo: si ignora
    root, _, quality = label.partition(":")
    quality = quality.split("(", 1)[0] or "maj"
    suffix = QUALITY_MAP.get(quality)
    if suffix is None:
        suffix = "m" if quality.startswith("min") else ""
    return root + suffix


def _advanced_raw(path: Path):
    try:
        from lv_chordia import chord_recognition  # pacchetto opzionale: lv-chordia
    except ImportError as exc:
        raise UserError("La modalità accordi avanzati non è installata sul server.") from exc
    raw = []
    for item in chord_recognition(str(path), chord_dict_name="full"):
        if isinstance(item, dict):
            start = item.get("start_time", item.get("start"))
            end = item.get("end_time", item.get("end"))
            chord = item.get("chord", item.get("label"))
        else:
            start, end, chord = item[0], item[1], item[2]
        raw.append((start, end, chord))
    return raw


def detect_chords(path: Path, mode: str) -> list[dict]:
    if mode == "advanced":
        raw = _advanced_raw(path)
    else:
        import autochord
        raw = autochord.recognize(str(path))
    return [
        {"start": float(s), "end": float(e), "label": normalize_label(str(l))}
        for s, e, l in raw
    ]


def quantize(events: list[dict], beat_times: list[float], bpm: float) -> list[dict]:
    """Aggancia i cambi di accordo al battito e toglie gli accordi troppo brevi."""
    if not events:
        return []
    beats = np.asarray(beat_times, dtype=float)
    snapped = []
    for ev in events:
        start = ev["start"]
        if beats.size:
            j = int(np.argmin(np.abs(beats - start)))
            if abs(beats[j] - start) <= 0.3:
                start = float(beats[j])
        snapped.append({"start": start, "label": ev["label"]})

    total_end = events[-1]["end"]
    min_len = 0.8 * 60.0 / bpm if bpm > 0 else 0.4
    out: list[dict] = []
    for k, ev in enumerate(snapped):
        end = snapped[k + 1]["start"] if k + 1 < len(snapped) else total_end
        if out and (end - ev["start"] < min_len or out[-1]["label"] == ev["label"]):
            out[-1]["end"] = end
            continue
        out.append({"start": round(ev["start"], 3), "end": end, "label": ev["label"]})
    for ev in out:
        ev["end"] = round(ev["end"], 3)
    return out


# ---------------------------------------------------------------- testo

_whisper_model = None


def _whisper():
    global _whisper_model
    if _whisper_model is None:
        import whisper
        _whisper_model = whisper.load_model(os.environ.get("WHISPER_MODEL", "small"))
    return _whisper_model


def transcribe(vocals: Path) -> dict:
    import librosa
    y, _ = librosa.load(str(vocals), sr=16000, mono=True)
    rms = float(np.sqrt(np.mean(y ** 2))) if y.size else 0.0
    if rms < float(os.environ.get("VOCAL_RMS_THRESHOLD", "0.005")):
        return {"has_vocals": False, "language": "", "segments": []}

    result = _whisper().transcribe(
        y.astype(np.float32), word_timestamps=True, fp16=False, condition_on_previous_text=False,
    )
    segments = []
    for seg in result.get("segments", []):
        words = [
            {"text": w["word"].strip(), "start": round(float(w["start"]), 3), "end": round(float(w["end"]), 3)}
            for w in seg.get("words", []) if w.get("word", "").strip()
        ]
        if words:
            segments.append({"words": words})
    return {"has_vocals": bool(segments), "language": result.get("language", ""), "segments": segments}
