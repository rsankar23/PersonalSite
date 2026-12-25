from pathlib import Path

from ltx_video_agent.graph import build_production_graph


def test_graph_runs_short_clip_then_assembly_and_review() -> None:
    calls: list[str] = []
    graph = build_production_graph(
        prepare=lambda state: calls.append("prepare") or state,
        render=lambda state: calls.append("render") or state,
        assemble=lambda state: calls.append("assemble") or state,
        review=lambda state: calls.append("review") or state,
    )

    graph.invoke({"format": "short"})

    assert calls == ["prepare", "render", "assemble", "review"]


def test_graph_runs_each_long_scene_before_assembly() -> None:
    calls: list[str] = []
    graph = build_production_graph(
        prepare=lambda state: calls.append("prepare") or state,
        render=lambda state: calls.append(f"scene-{state['scene_index']}") or state,
        assemble=lambda state: calls.append("assemble") or state,
        review=lambda state: calls.append("review") or state,
    )

    graph.invoke({"format": "long", "scene_count": 3})

    assert calls == ["prepare", "scene-0", "scene-1", "scene-2", "assemble", "review"]
