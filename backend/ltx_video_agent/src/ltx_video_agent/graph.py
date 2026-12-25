"""Durable LangGraph definition for local video production."""
from __future__ import annotations

from collections.abc import Callable
from typing import Any, TypedDict

from langgraph.checkpoint.sqlite import SqliteSaver
from langgraph.graph import END, START, StateGraph


class ProductionState(TypedDict, total=False):
    format: str
    scene_count: int
    scene_index: int


Node = Callable[[dict[str, Any]], dict[str, Any] | None]


def build_production_graph(*, prepare: Node, render: Node, assemble: Node, review: Node, checkpointer: SqliteSaver | None = None):
    """Build the serial production graph.

    Scene state is checkpointed after every node when a SQLite checkpointer is
    supplied. The worker separately records durable business transitions before
    every external action, so a recovered job can safely resume a scene.
    """
    workflow = StateGraph(ProductionState)

    def render_scene(state: ProductionState) -> dict[str, Any]:
        current = dict(state)
        current.setdefault("scene_index", 0)
        result = render(current) or current
        result = dict(result)
        result["scene_index"] = int(current["scene_index"]) + 1
        return result

    def route_scene(state: ProductionState) -> str:
        return "render" if int(state.get("scene_index", 0)) < int(state.get("scene_count", 1)) else "assemble"

    workflow.add_node("prepare", prepare)
    workflow.add_node("render", render_scene)
    workflow.add_node("assemble", assemble)
    workflow.add_node("review", review)
    workflow.add_edge(START, "prepare")
    workflow.add_edge("prepare", "render")
    workflow.add_conditional_edges("render", route_scene, {"render": "render", "assemble": "assemble"})
    workflow.add_edge("assemble", "review")
    workflow.add_edge("review", END)
    return workflow.compile(checkpointer=checkpointer)
