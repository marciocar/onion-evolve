"""Apoio comum dos testes: põe o diretório do Pódio no sys.path."""
import sys
from pathlib import Path

PODIUM_DIR = Path(__file__).resolve().parent.parent
if str(PODIUM_DIR) not in sys.path:
    sys.path.insert(0, str(PODIUM_DIR))
