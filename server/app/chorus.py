"""Split a song's vocals into the main singer (lead) and the chorus / backing singers.

Uses a MelBand-Roformer "karaoke" model through the audio-separator package.  It runs on
the Demucs vocals track (vocals.wav), so the two results are:
    lead.wav     the main singer
    backing.wav  the chorus / backing singers
The model (several hundred MB) is downloaded once into DATA_DIR/models.
"""
from __future__ import annotations

import logging
import os
import shutil
import tempfile
from pathlib import Path

from . import config

log = logging.getLogger("karaoke.chorus")

# fast: MDX-Net karaoke (ONNX, quick on a normal PC) · best: MelBand-Roformer karaoke (cleaner, much slower)
MODELS = {"fast": "UVR_MDXNET_KARA_2.onnx", "best": "mel_band_roformer_karaoke_aufr33_viperx_sdr_10.1956.ckpt"}
MODEL = os.getenv("KARAOKE_CHORUS_MODEL", MODELS["fast"])
OVERLAP = int(os.getenv("KARAOKE_CHORUS_OVERLAP", "2"))  # Roformer passes; the library default (8) is ~4x slower
MODELS_DIR = config.DATA_DIR / "models"


def available() -> bool:
    try:
        import audio_separator.separator  # noqa: F401
        return True
    except Exception:  # not installed in this build
        return False


def _pick(files: list[Path], *words: str) -> Path | None:
    for f in files:
        n = f.stem.lower()
        if any(w in n for w in words):
            return f
    return None


def split(vocals: Path, out_dir: Path, model: str | None = None) -> tuple[Path, Path]:
    """vocals.wav -> (lead.wav, backing.wav) in out_dir."""
    from audio_separator.separator import Separator  # heavy: import only when used

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="chorus-", dir=out_dir))
    try:
        sep = Separator(output_dir=str(work), model_file_dir=str(MODELS_DIR),
                        output_format="WAV", sample_rate=44100,
                        mdxc_params={"segment_size": 256, "override_model_segment_size": False,
                                     "batch_size": 1, "overlap": OVERLAP, "pitch_shift": 0})
        sep.load_model(model_filename=model or MODEL)
        src = work / "input.wav"  # neutral name, so "vocals" in the file name can't confuse the stems
        shutil.copyfile(vocals, src)
        names = sep.separate(str(src))
        files = [p if p.is_absolute() else work / p for p in map(Path, names or [])]
        files = [f for f in files if f.exists() and f != src] or [f for f in work.glob("*.wav") if f != src]
        # the karaoke model calls the main singer "Vocals" and the rest "Instrumental"
        lead = _pick(files, "(vocals)", "lead")
        back = _pick([f for f in files if f != lead], "instrumental", "backing", "other", "no_vocals")
        if lead is None or back is None:
            raise RuntimeError(f"Chorus split gave unexpected files: {[f.name for f in files]}")
        final_l, final_b = out_dir / "lead.wav", out_dir / "backing.wav"
        shutil.move(str(lead), final_l)
        shutil.move(str(back), final_b)
        return final_l, final_b
    finally:
        shutil.rmtree(work, ignore_errors=True)
