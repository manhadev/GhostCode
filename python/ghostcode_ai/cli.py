#!/usr/bin/env python3
"""Command line interface for the GhostCode local AI gateway."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Sequence

from .art import print_banner
from .assistant import LocalAssistant
from .client import OllamaClient, OllamaError
from .autonomy import AutonomousAgent
from .intent import IntentRouter
from .models import choose_model, load_catalog
from .paths import (
    DEFAULT_HOST,
    DEFAULT_MODEL,
    DEFAULT_OLLAMA_URL,
    DEFAULT_PORT,
    INDEX_PATH,
    PARAMETER_DIR,
    REPO_ROOT,
)
from .rag import RagIndex, load_or_build
from .server import GhostServer
from .skills import SkillRegistry
from .tools import ReadOnlyTools
from .watch import build_manifest, watch


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="run_ai.py",
        description=(
            "GhostCode local AI: Ollama generation, intent routing and RAG over skills/."
        ),
    )
    parser.add_argument("message", nargs="*", help="message to answer (omit for interactive chat)")
    parser.add_argument("--model", default=None, help=f"Ollama model (default: {DEFAULT_MODEL})")
    parser.add_argument(
        "--ollama-url",
        "--base-url",
        dest="ollama_url",
        default=DEFAULT_OLLAMA_URL,
        help=f"Ollama base URL (default: {DEFAULT_OLLAMA_URL})",
    )
    parser.add_argument("--root", default=None, help="repo root (default: parent of python/)")
    parser.add_argument("--parameter-dir", default=None, help="folder with the intent MLP weights")
    parser.add_argument("--index-path", default=None, help="RAG index JSON path")
    parser.add_argument("--k", type=int, default=3, help="RAG chunks to retrieve (default: 3)")
    parser.add_argument("--no-rag", action="store_true", help="disable project-note retrieval")
    parser.add_argument("--no-intent", action="store_true", help="disable intent routing")
    parser.add_argument("--history-limit", type=int, default=12, help="history messages to keep")
    parser.add_argument("--temperature", type=float, default=0.3)
    parser.add_argument("--max-tokens", type=int, default=512)
    parser.add_argument("--timeout", type=float, default=120.0, help="Ollama timeout in seconds")
    parser.add_argument("--json", action="store_true", help="print one-shot output as JSON")
    parser.add_argument("--verbose", action="store_true", help="print intent/RAG diagnostics to stderr")
    parser.add_argument("--chat", action="store_true", help="interactive chat (default when no message)")
    parser.add_argument("--banner", action="store_true", help="show the ASCII banner (serve/chat show it by default)")
    parser.add_argument("--no-banner", action="store_true", help="hide the ASCII banner")
    parser.add_argument("--build-index", action="store_true", help="build/save the RAG index and exit")
    parser.add_argument("--intent", default=None, help="classify a message and exit")
    parser.add_argument("--rag", default=None, help="print top RAG chunks and exit")
    parser.add_argument("--models", action="store_true", help="list Ollama models and exit")
    parser.add_argument("--helper", action="store_true", help="print the Helper Center guide and exit")
    parser.add_argument("--skills", action="store_true", help="list all skills and exit")
    parser.add_argument("--skill", default=None, help="print one skill by id and exit")
    parser.add_argument("--manifest", action="store_true", help="build the scoped context manifest and exit")
    parser.add_argument("--watch", action="store_true", help="watch the scoped manifest until Ctrl+C")
    parser.add_argument("--interval", type=float, default=2.0, help="watch polling interval in seconds")
    parser.add_argument("--autonomous", action="store_true", help="run a bounded read-only autonomous task")
    parser.add_argument("--goal", default=None, help="goal for --autonomous")
    parser.add_argument("--model-tier", choices=["cheap", "balanced", "power"], default=None, help="choose a model tier")
    parser.add_argument("--model-chain", default=None, help="comma-separated models to try in order")
    parser.add_argument("--max-steps", type=int, default=6, help="autonomous max steps")
    parser.add_argument("--max-calls", type=int, default=8, help="autonomous max model calls")
    parser.add_argument("--max-seconds", type=float, default=120.0, help="autonomous max runtime")
    parser.add_argument("--max-retries", type=int, default=2, help="autonomous max verification retries")
    parser.add_argument(
        "--serve",
        "--gateway",
        dest="serve",
        action="store_true",
        help="run the HTTP gateway for Luau",
    )
    parser.add_argument("--host", default=DEFAULT_HOST, help="server bind host (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help=f"server port (default: {DEFAULT_PORT})")
    parser.add_argument("--token", default="", help="require this token on the HTTP server")
    parser.add_argument("--version", action="version", version="ghostcode-ai 0.1.0")
    return parser


def _index_path(args: argparse.Namespace, root: Path) -> Path:
    if args.index_path:
        return Path(args.index_path)
    if root == REPO_ROOT:
        return INDEX_PATH
    return root / "rag" / "index" / "index.json"


def _make_assistant(
    args: argparse.Namespace,
    root: Path,
    use_rag: bool | None = None,
    goal: str | None = None,
) -> LocalAssistant:
    model = args.model or DEFAULT_MODEL
    if args.model_tier and not args.model:
        catalog = load_catalog()
        model = choose_model(goal or " ".join(args.message) or "goal", tier=args.model_tier, catalog=catalog)
    model_chain = [item.strip() for item in args.model_chain.split(",") if item.strip()] if args.model_chain else None
    return LocalAssistant(
        model=model,
        model_chain=model_chain,
        ollama_url=args.ollama_url,
        root=root,
        parameter_dir=Path(args.parameter_dir) if args.parameter_dir else None,
        index_path=_index_path(args, root),
        k=args.k,
        use_rag=not args.no_rag if use_rag is None else use_rag,
        use_intent=not args.no_intent,
        history_limit=args.history_limit,
        temperature=args.temperature,
        max_tokens=args.max_tokens,
        timeout=args.timeout,
    )


def _print_rag(results, as_json: bool) -> int:
    if as_json:
        print(json.dumps({
            "results": [
                {
                    "source": result.chunk.source,
                    "heading": result.chunk.heading,
                    "text": result.chunk.text,
                    "score": round(result.score, 6),
                }
                for result in results
            ]
        }, ensure_ascii=False, indent=2))
        return 0

    if not results:
        print("no matching notes")
        return 0
    for position, result in enumerate(results, start=1):
        heading = f" — {result.chunk.heading}" if result.chunk.heading else ""
        print(f"{position}. [{result.score:.4f}] {result.chunk.source}{heading}")
        print(result.chunk.text.strip())
        print()
    return 0


def _interactive(assistant: LocalAssistant, args: argparse.Namespace) -> int:
    client = OllamaClient(args.ollama_url, args.timeout)
    print("GhostCode Local AI Gateway — /exit, /reset, /models, /help")
    history: list[dict[str, str]] = []

    while True:
        try:
            line = input("you> ").strip()
        except EOFError:
            print()
            break
        except KeyboardInterrupt:
            print()
            break
        if not line:
            continue
        if line in ("/exit", "/quit"):
            break
        if line == "/reset":
            history.clear()
            print("history cleared")
            continue
        if line == "/models":
            try:
                models = client.list_models()
                print("\n".join(models) if models else "no models installed")
            except OllamaError as exc:
                print(f"error: {exc}", file=sys.stderr)
            continue
        if line == "/help":
            print("commands: /exit, /reset, /models, /help")
            continue

        answer = assistant.ask_ex(line, history)
        history.append({"role": "user", "content": line})
        history.append({"role": "assistant", "content": answer.reply})
        print(answer.reply)
        if args.verbose:
            print(
                f"[{answer.intent} ({answer.intent_source}) | rag={answer.rag_used} "
                f"sources={', '.join(answer.sources) or 'none'}]",
                file=sys.stderr,
            )
    return 0


def _print_skills(registry: SkillRegistry, as_json: bool) -> int:
    skills = registry.all()
    if as_json:
        print(json.dumps({"skills": [skill.to_dict() for skill in skills]}, ensure_ascii=False, indent=2))
        return 0
    print(f"Skills ({len(skills)}):")
    for skill in skills:
        print(f"- {skill.id} — {skill.name}")
        print(f"  file: {skill.file}")
        print(f"  {skill.summary}")
    return 0


def _print_skill(registry: SkillRegistry, skill_id: str, as_json: bool) -> int:
    skill = registry.get(skill_id)
    if skill is None:
        print(f"error: unknown skill: {skill_id}", file=sys.stderr)
        return 1
    content = registry.content(skill)
    if as_json:
        print(json.dumps({"id": skill.id, "file": skill.file, "content": content}, ensure_ascii=False, indent=2))
    else:
        print(content)
    return 0


def _print_helper(registry: SkillRegistry, as_json: bool) -> int:
    skill = registry.helper()
    content = registry.content(skill)
    if as_json:
        print(json.dumps({"id": skill.id, "file": skill.file, "content": content}, ensure_ascii=False, indent=2))
    else:
        print(content)
    return 0


def _print_manifest(root: Path, as_json: bool) -> int:
    manifest = build_manifest(root)
    if as_json:
        print(json.dumps({
            "path": "daemons/watch/context_manifest.json",
            "totals": manifest.get("totals"),
            "files": [item.get("path") for item in manifest.get("files", [])],
        }, ensure_ascii=False, indent=2))
    else:
        totals = manifest.get("totals", {})
        print("manifest: daemons/watch/context_manifest.json")
        print(f"  files: {totals.get('files')}")
        print(f"  bytes: {totals.get('bytes')}")
        print(f"  truncated: {totals.get('truncated')}")
    return 0


def _run_autonomous(args: argparse.Namespace, root: Path) -> int:
    goal = args.goal or " ".join(args.message).strip()
    if not goal:
        print("error: --autonomous needs a message or --goal", file=sys.stderr)
        return 2
    assistant = _make_assistant(args, root, goal=goal)
    agent = AutonomousAgent(
        assistant,
        ReadOnlyTools(root).registry(),
        max_steps=args.max_steps,
        max_calls=args.max_calls,
        max_seconds=args.max_seconds,
        max_retries=args.max_retries,
    )
    report = agent.run(goal)
    if args.json:
        print(json.dumps(report.to_dict(), ensure_ascii=False, indent=2))
    else:
        print("GhostCode autonomous run")
        print(f"  ok:         {report.ok}")
        print(f"  reason:     {report.stop_reason}")
        print(f"  model:      {report.model}")
        print(f"  steps:      {len(report.steps)}")
        print(f"  llm calls:  {report.llm_calls}")
        print(f"  tool calls: {report.tool_calls}")
        print(f"  seconds:    {report.seconds:.2f}")
        print(f"  verification: {report.verification}")
        for step in report.steps:
            status = "ok" if step.get("ok") else "ERROR"
            print(f"  - [{status}] {step.get('action')}: {step.get('purpose')}")
        if report.error:
            print(f"  error: {report.error}")
    return 0 if report.ok else 1


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    root = Path(args.root).resolve() if args.root else REPO_ROOT
    show_banner = not args.no_banner and (args.serve or args.chat or args.banner)

    if args.build_index:
        try:
            index = RagIndex.build(root)
            index.save(_index_path(args, root))
        except Exception as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 1
        print(f"index: {_index_path(args, root)}")
        print(f"chunks: {len(index.chunks)}")
        print(f"sources: {len({chunk.source for chunk in index.chunks})}")
        return 0

    if args.intent is not None:
        router = IntentRouter.load(Path(args.parameter_dir) if args.parameter_dir else PARAMETER_DIR)
        intent, confidence, source = router.predict(args.intent)
        if args.json:
            print(json.dumps({
                "intent": intent,
                "confidence": confidence,
                "source": source,
                "status": router.status(),
            }, ensure_ascii=False, indent=2))
        else:
            print(f"{intent}  confidence={confidence:.2f}  source={source}")
            status = router.status()
            if not status.get("ready"):
                print("classifier: unavailable (using keyword fallback)", file=sys.stderr)
                if args.verbose:
                    for problem in status.get("problems", [])[:10]:
                        print(f"  - {problem}", file=sys.stderr)
        return 0

    if args.rag is not None:
        try:
            index = load_or_build(root, _index_path(args, root))
            results = index.search(args.rag, k=args.k)
        except Exception as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 1
        return _print_rag(results, args.json)

    if args.models:
        try:
            models = OllamaClient(args.ollama_url, args.timeout).list_models()
        except OllamaError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 1
        if args.json:
            print(json.dumps({"models": models}, ensure_ascii=False, indent=2))
        else:
            print("\n".join(models) if models else f"no models; try: ollama pull {args.model or DEFAULT_MODEL}")
        return 0

    if args.helper:
        return _print_helper(SkillRegistry(root), args.json)
    if args.skills:
        return _print_skills(SkillRegistry(root), args.json)
    if args.skill is not None:
        return _print_skill(SkillRegistry(root), args.skill, args.json)
    if args.manifest:
        return _print_manifest(root, args.json)
    if args.watch:
        print(f"Watching scoped files every {args.interval:.1f}s. Press Ctrl+C to stop.")
        try:
            watch(root, None, args.interval, None, lambda manifest: print(
                f"manifest updated: {manifest.get('totals', {}).get('files')} files"
            ))
        except KeyboardInterrupt:
            print("\nStopped.")
        return 0
    if args.autonomous:
        return _run_autonomous(args, root)

    if args.serve:
        assistant = _make_assistant(args, root)
        try:
            server = GhostServer(
                assistant,
                host=args.host,
                port=args.port,
                token=args.token,
            )
        except OSError as exc:
            print(f"error: cannot bind {args.host}:{args.port}: {exc}", file=sys.stderr)
            return 1
        if show_banner:
            print_banner()
        print("GhostCode Local AI Gateway")
        print(f"  URL:      http://{args.host}:{server.port_number}/")
        print(f"  model:    {args.model or DEFAULT_MODEL}")
        print(f"  Ollama:   {args.ollama_url}")
        print(f"  RAG:      {'on' if not args.no_rag else 'off'} ({args.k} chunks)")
        print(f"  intent:   {'on' if not args.no_intent else 'off'}")
        if args.token:
            print(f"  token:    required (X-GhostCode-Token or Authorization: Bearer ...)")
        print("  stop:     Ctrl+C")
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            print("\nShutting down.")
        finally:
            server.httpd.server_close()
        return 0

    message = args.goal if args.goal is not None else ("" if args.chat else " ".join(args.message).strip())
    assistant = _make_assistant(args, root)

    if args.banner and not args.no_banner and message:
        print_banner(sys.stderr)

    if not message:
        if show_banner:
            print_banner()
        return _interactive(assistant, args)

    try:
        answer = assistant.ask_ex(message)
    except OllamaError as exc:
        print(f"error: {exc}", file=sys.stderr)
        print(
            f"hint: start Ollama (ollama serve) and pull the model (ollama pull {args.model})",
            file=sys.stderr,
        )
        return 1

    if args.json:
        print(json.dumps({
            "reply": answer.reply,
            "intent": answer.intent,
            "intent_confidence": answer.intent_confidence,
            "intent_source": answer.intent_source,
            "rag_used": answer.rag_used,
            "sources": answer.sources,
            "model": answer.model,
        }, ensure_ascii=False, indent=2))
    else:
        print(answer.reply)
        if args.verbose:
            print(
                f"[{answer.intent} ({answer.intent_source}) | rag={answer.rag_used} "
                f"sources={', '.join(answer.sources) or 'none'}]",
                file=sys.stderr,
            )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())