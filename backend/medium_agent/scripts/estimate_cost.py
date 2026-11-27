#!/usr/bin/env python3
"""Offline cost projection. Needs no AWS access and spends nothing.

    python scripts/estimate_cost.py                  # all profiles against DRAFT_BUDGET_USD from .env
    python scripts/estimate_cost.py --budget 0.05
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from _env import load_env  # noqa: E402

load_env()

from medium_agent import pricing  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--budget", type=float, default=float(os.environ.get("DRAFT_BUDGET_USD", "0.08")))
    args = ap.parse_args()
    est = pricing.estimate_all(args.budget)
    print(f"Per-draft budget: ${args.budget:.2f}\n")
    print(f"{'profile':<10} {'expected':>9} {'worst case':>11} {'revision (exp/worst)':>22}  fits budget")
    for name, e in est["profiles"].items():
        print(f"{name:<10} ${e['expected_usd']:>8.4f} ${e['worst_case_usd']:>10.4f} "
              f"${e['revision_expected_usd']:>9.4f} / ${e['revision_worst_case_usd']:<8.4f}  "
              f"{'yes' if e['fits_budget'] else 'NO'}")
        print(f"           {e['description']}")
    print(f"\n{est['note']}")


if __name__ == "__main__":
    main()
