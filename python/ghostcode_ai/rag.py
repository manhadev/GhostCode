#!/usr/bin/env python3
"""Tiny pure-stdlib retriever over the repo's Markdown notes.

BM25 over heading-sized chunks. No numpy, no scikit-learn: the skills folder
is about 0.5 MB, so a few hundred chunks and a dictionary of postings is enough.
"""

from __future__ import annotations

import json
import math
import re
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence

from .intent import tokenize

INDEX_VERSION = 1
DEFAULT_CHUNK_CHARS = 1400
_K1 = 1.5
_B = 0.75

_HEADING_RE = re.compile(r"^(#{1,6})\s+(.*)$")

_STOPWORDS = frozenset("""
o a de da do das dos em no na nos nas um uma uns umas e ou mas por para pra com sem
mais menos muito muita bem ruim eh sao sou estou esta estao tem que quem qual quais
como onde quando porque nao voce vc me meu minha te seu sua
the a an and or of to in on for with is are be been being it this that these i you we
they my your his her its our what which who when where why how
""".split())


def rag_tokens(text: str) -> list[str]:
    return [token for token in tokenize(text) if token not in _STOPWORDS and len(token) > 1]


class RagError(RuntimeError):
    """Raised when there is nothing to index or an index is corrupt."""


@dataclass(frozen=True)
class Chunk:
    source: str
    heading: str
    text: str


@dataclass(frozen=True)
class Result:
    chunk: Chunk
    score: float


def _sections(markdown: str) -> list[tuple[str, str]]:
    """Split Markdown into (heading, body) pieces at headings."""
    sections: list[tuple[str, str]] = []
    heading = ""
    buffer: list[str] = []

    for line in markdown.splitlines():
        match = _HEADING_RE.match(line)
        if match:
            if buffer or heading:
                sections.append((heading, "\n".join(buffer).strip()))
            heading = match.group(2).strip()
            buffer = []
        else:
            buffer.append(line)

    if buffer or heading:
        sections.append((heading, "\n".join(buffer).strip()))

    return [(item_heading, body) for item_heading, body in sections if body]


def _split_long(text: str, max_chars: int) -> list[str]:
    if len(text) <= max_chars:
        return [text]

    paragraphs = re.split(r"\n\s*\n", text)
    chunks: list[str] = []
    current = ""

    for paragraph in paragraphs:
        if len(paragraph) > max_chars:
            if current:
                chunks.append(current.strip())
                current = ""
            lines = paragraph.splitlines(keepends=True)
            piece = ""
            for line in lines:
                if piece and len(piece) + len(line) > max_chars:
                    chunks.append(piece.strip())
                    piece = line
                else:
                    piece += line
            if piece.strip():
                chunks.append(piece.strip())
            continue

        if current and len(current) + 2 + len(paragraph) > max_chars:
            chunks.append(current.strip())
            current = paragraph
        else:
            current = f"{current}\n\n{paragraph}".strip() if current else paragraph

    if current.strip():
        chunks.append(current.strip())

    return chunks


def _relative(path: Path, root: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.name


def _signature(path: Path, root: Path) -> list[object]:
    stat = path.stat()
    return [_relative(path, root), stat.st_size, stat.st_mtime_ns]


class RagIndex:
    """BM25 index over chunks."""

    def __init__(
        self,
        chunks: Sequence[Chunk],
        doc_terms: Sequence[dict[str, int]],
        idf: dict[str, float],
        average_length: float,
        signature: Sequence[Sequence[object]] | None = None,
    ) -> None:
        if not chunks:
            raise RagError("cannot create an index with no chunks")
        if len(chunks) != len(doc_terms):
            raise RagError("chunks and document terms differ in length")

        self.chunks = list(chunks)
        self.doc_terms = [dict(counts) for counts in doc_terms]
        self.doc_lengths = [sum(counts.values()) for counts in self.doc_terms]
        self.idf = dict(idf)
        self.average_length = average_length
        self.signature = [list(entry) for entry in (signature or [])]

        self.postings: dict[str, list[tuple[int, int]]] = {}
        for index, counts in enumerate(self.doc_terms):
            for term, frequency in counts.items():
                self.postings.setdefault(term, []).append((index, frequency))

    # ------------------------------------------------------------------ build

    @classmethod
    def build(
        cls,
        root: str | Path,
        files: Sequence[str | Path] | None = None,
        chunk_chars: int = DEFAULT_CHUNK_CHARS,
    ) -> "RagIndex":
        root = Path(root)
        if files is None:
            discovered = sorted((root / "skills").glob("*.md"))
            readme = root / "README.md"
            if readme.is_file():
                discovered.append(readme)
            selected = discovered
        else:
            selected = [Path(item) for item in files]

        chunks: list[Chunk] = []
        used_files: list[Path] = []
        for path in selected:
            if not path.is_file():
                continue
            try:
                markdown = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            used_files.append(path)
            for heading, body in _sections(markdown):
                for piece in _split_long(body, chunk_chars):
                    chunks.append(Chunk(_relative(path, root), heading, piece))

        if not chunks:
            raise RagError(f"No Markdown chunks found under {root}")

        doc_terms = [Counter(rag_tokens(chunk.text)) for chunk in chunks]
        document_frequency: Counter[str] = Counter()
        for counts in doc_terms:
            document_frequency.update(counts.keys())

        total = len(chunks)
        idf = {
            term: math.log((total + 1) / (frequency + 1)) + 1.0
            for term, frequency in document_frequency.items()
        }
        average_length = sum(sum(counts.values()) for counts in doc_terms) / total
        signature = [_signature(path, root) for path in used_files]

        return cls(chunks, doc_terms, idf, average_length, signature)

    # ------------------------------------------------------------------ query

    def search(
        self,
        query: str,
        k: int = 3,
        k1: float = _K1,
        b: float = _B,
    ) -> list[Result]:
        if k <= 0:
            return []

        terms = set(rag_tokens(query))
        if not terms:
            return []

        scores = [0.0] * len(self.chunks)
        for term in terms:
            postings = self.postings.get(term)
            if not postings:
                continue
            idf = self.idf.get(term)
            if not idf:
                continue
            for index, frequency in postings:
                length = self.doc_lengths[index] or 1
                denominator = frequency + k1 * (1 - b + b * length / self.average_length)
                scores[index] += idf * (frequency * (k1 + 1)) / denominator

        ranked = sorted(
            ((score, index) for index, score in enumerate(scores) if score > 0),
            key=lambda item: (-item[0], item[1]),
        )
        return [Result(self.chunks[index], score) for score, index in ranked[:k]]

    def format_context(self, results: Sequence[Result]) -> str:
        parts: list[str] = []
        for result in results:
            heading = f" — {result.chunk.heading}" if result.chunk.heading else ""
            parts.append(f"### {result.chunk.source}{heading}\n{result.chunk.text.strip()}")
        return "\n\n".join(parts)

    # ------------------------------------------------------------------ persist

    def to_dict(self) -> dict[str, object]:
        return {
            "version": INDEX_VERSION,
            "chunks": [
                {"source": chunk.source, "heading": chunk.heading, "text": chunk.text}
                for chunk in self.chunks
            ],
            "doc_terms": [dict(counts) for counts in self.doc_terms],
            "signature": self.signature,
        }

    def save(self, path: str | Path) -> Path:
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        temporary = target.with_suffix(target.suffix + ".tmp")
        temporary.write_text(
            json.dumps(self.to_dict(), ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
        temporary.replace(target)
        return target

    @classmethod
    def load(cls, path: str | Path) -> "RagIndex":
        try:
            data = json.loads(Path(path).read_text(encoding="utf-8"))
        except Exception as exc:
            raise RagError(f"cannot read index {path}: {exc}") from exc

        if not isinstance(data, dict) or data.get("version") != INDEX_VERSION:
            raise RagError("unsupported index version")
        chunks = [
            Chunk(item.get("source", ""), item.get("heading", ""), item.get("text", ""))
            for item in data.get("chunks", [])
        ]
        doc_terms = data.get("doc_terms", [])
        if len(chunks) != len(doc_terms):
            raise RagError("index chunks and doc_terms differ in length")
        if not chunks:
            raise RagError("index is empty")

        parsed_terms = []
        for item in doc_terms:
            if not isinstance(item, dict):
                raise RagError("invalid doc_terms entry")
            parsed_terms.append(
                {str(key): int(value) for key, value in item.items() if isinstance(value, (int, float))}
            )

        document_frequency: Counter[str] = Counter()
        for counts in parsed_terms:
            document_frequency.update(counts.keys())
        total = len(chunks)
        idf = {
            term: math.log((total + 1) / (frequency + 1)) + 1.0
            for term, frequency in document_frequency.items()
        }
        average_length = sum(sum(counts.values()) for counts in parsed_terms) / total

        return cls(chunks, parsed_terms, idf, average_length, data.get("signature", []))

    def signature_matches(self, root: str | Path, sources: Sequence[str | Path]) -> bool:
        root = Path(root)
        unique_sources = list(dict.fromkeys(str(source) for source in sources))
        current = [_signature(Path(root) / source, root) for source in unique_sources]
        return current == self.signature


def load_or_build(
    root: str | Path,
    index_path: str | Path,
    rebuild: bool = False,
) -> RagIndex:
    """Load a cached index, or build/save one when missing or stale."""
    root = Path(root)
    target = Path(index_path)

    if not rebuild and target.exists():
        try:
            index = RagIndex.load(target)
            if index.signature_matches(root, [chunk.source for chunk in index.chunks]):
                return index
        except RagError:
            pass

    index = RagIndex.build(root)
    target.parent.mkdir(parents=True, exist_ok=True)
    index.save(target)
    return index