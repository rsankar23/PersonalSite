"""Long-running jobs (15 min budget): daily topics, draft generation, revisions. Invoked async or by schedule."""
import traceback

from .. import drafting, topics


def handler(event, context):
    action = event.get("action")
    try:
        if action == "daily_topics":
            doc = topics.suggest()
            return {"topics": len(doc["topics"])}
        if action == "generate_draft":
            drafting.generate(event["draft_id"])
        elif action == "revise_draft":
            drafting.revise(event["draft_id"], event["feedback"])
        else:
            raise ValueError(f"Unknown action: {action}")
    except Exception:
        traceback.print_exc()
        raise
